--!strict

----------------------------------------------------------------------
-- BossEyeLaser
----------------------------------------------------------------------
-- The boss's eye laser: one beam from between the eyes through an aim point
-- that chases the target's feet (numbers in the BossConfig `EyeLaser` skill, maths in
-- shared/Boss/EyeLaserRules). One small object per boss like BossBombs, not a
-- state: BossStates starts the charge (`beginCharge`) and fires it (`fire`),
-- BossController ticks it with the real dt and destroys it. It is not a
-- SkillDelivery delivery.
--
--   CHARGE  the aim sits on the target until `lockSec` before firing, then
--           freezes.
-- The target is the one `getTarget` gave at the charge, held until it dies,
-- leaves the world or leaves the boss's arena.
--   BURN    the aim chases; every `tickSec` is one hit pass over the living
--           players of the boss's arena. A shield's shell stops the beam and
--           shelters whoever is behind; so does a Pootunia, which it wears
--           (Skills/Plants); world geometry stops it and is told
--           of it as a volley shot would be (WorldImpact, so walls wear).
--           The beam is spent at the aim point: nothing past it is worn.
--
-- A freeze (SkillInterrupt), the boss dying or leaving the world, or
-- destroy() ends it at once. The server draws nothing: clients draw the beam
-- from the Laser* attributes, and the impact cues go through
-- SkillVisuals.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local BossTypes = require(ReplicatedStorage.Shared.Boss.BossTypes)
local BrainBody = require(ReplicatedStorage.Shared.Boss.BrainBody)
local EyeLaserRules = require(ReplicatedStorage.Shared.Boss.EyeLaserRules)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BroadcastAudience = require(ReplicatedStorage.Shared.GameMode.BroadcastAudience)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local Plants = require(ReplicatedStorage.Shared.Skills.Plants)
local SkillBuffs = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SkillEffects = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local SkillInterrupt = require(ReplicatedStorage.Shared.Skills.SkillInterrupt)
local SkillTypes = require(ReplicatedStorage.Shared.Skills.SkillTypes)
local SkillVisuals = require(ReplicatedStorage.Shared.Skills.SkillVisuals)

local worldImpactEvent = ReplicatedStorage.Shared.Skills.SkillEvents.WorldImpact :: BindableEvent

-- The longest step the aim takes at once, so a slow frame chases like a fast one.
local MAX_AIM_STEP_SEC = 1 / 30
-- Slack for float sums of dt against the tick, burn and publish times.
local TIME_EPSILON_SEC = 1e-6
-- Where the aim starts, ahead of the boss, when there is nobody to aim at.
local NO_TARGET_AIM_AHEAD_STUDS = 20
-- World geometry this far past the aim still takes the beam (a surface the
-- aim point sits just short of).
local BEAM_SPENT_SLACK_STUDS = 1
local SHIELD_BLOCK_EFFECT_ID = "shield_block"

local log = Logger.new("BossEyeLaser")

local BossEyeLaser = {}
BossEyeLaser.__index = BossEyeLaser

type State = "idle" | "charging" | "firing"

export type BossEyeLaserInstance = typeof(setmetatable(
	{} :: {
		_boss: Model,
		_humanoid: Humanoid,
		_root: BasePart,
		_skill: SkillTypes.SkillSpec,
		_params: EyeLaserRules.Params,
		_getTarget: () -> BasePart?,
		_held: BasePart?,
		_state: State,
		_token: SkillInterrupt.CastToken?,
		_onDone: (() -> ())?,
		_aim: Vector3,
		_velocity: Vector3,
		_prepSec: number,
		_chargeElapsed: number,
		_burnElapsed: number,
		_passes: number,
		_sincePublish: number,
		_destroyed: boolean,
	},
	BossEyeLaser
))

-- Nil when the type has no EyeLaser skill, so the controller holds nothing for it.
function BossEyeLaser.new(
	boss: Model,
	humanoid: Humanoid,
	root: BasePart,
	typeSpec: BossTypes.BossTypeSpec,
	getTarget: () -> BasePart?
): BossEyeLaserInstance?
	local skill: SkillTypes.SkillSpec? = typeSpec.skills[BossConstants.EYE_LASER_ATTACK]
	if not skill then
		return nil
	end
	return setmetatable({
		_boss = boss,
		_humanoid = humanoid,
		_root = root,
		_skill = skill,
		_params = (skill.deliveryParams :: any) :: EyeLaserRules.Params,
		_getTarget = getTarget,
		_held = nil,
		_state = "idle" :: State,
		_token = nil,
		_onDone = nil,
		_aim = Vector3.zero,
		_velocity = Vector3.zero,
		_prepSec = 0,
		_chargeElapsed = 0,
		_burnElapsed = 0,
		_passes = 0,
		_sincePublish = 0,
		_destroyed = false,
	}, BossEyeLaser)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

function BossEyeLaser._canRun(self: BossEyeLaserInstance): boolean
	local token = self._token
	return token ~= nil
		and not token.cancelled
		and self._humanoid.Health > 0
		and self._root.Parent ~= nil
		and self._boss:IsDescendantOf(workspace)
end

-- Ends whatever is running, takes down the attributes and completes the attack.
function BossEyeLaser._end(self: BossEyeLaserInstance)
	local token = self._token
	if token then
		self._token = nil
		SkillInterrupt.finish(self._boss, token)
	end
	if self._state ~= "idle" then
		self._state = "idle"
		self._boss:SetAttribute(BossConstants.LASER_AIM_ATTRIBUTE, nil)
		self._boss:SetAttribute(BossConstants.LASER_TARGET_ATTRIBUTE, nil)
		self._boss:SetAttribute(BossConstants.LASER_GAP_ATTRIBUTE, nil)
		self._boss:SetAttribute(BossConstants.LASER_FIRES_AT_ATTRIBUTE, nil)
		self._boss:SetAttribute(BossConstants.LASER_ENDS_AT_ATTRIBUTE, nil)
	end
	local onDone = self._onDone
	if onDone then
		self._onDone = nil
		onDone()
	end
end

function BossEyeLaser.beginCharge(self: BossEyeLaserInstance, prepSec: number)
	if self._destroyed then
		return
	end
	self:_end()
	-- Born cancelled while the boss is frozen.
	self._token = SkillInterrupt.begin(self._boss)
	if not self:_canRun() then
		self:_end()
		return
	end

	self._held = nil
	local target = self:_target()
	self._aim = if target
		then EyeLaserRules.aimPointFor(target.Position)
		else self._root.Position + self._root.CFrame.LookVector * NO_TARGET_AIM_AHEAD_STUDS
	self._velocity = Vector3.zero
	self._prepSec = prepSec
	self._chargeElapsed = 0
	self._state = "charging"

	local firesAt = workspace:GetServerTimeNow() + prepSec
	self:_publishAim()
	self._boss:SetAttribute(BossConstants.LASER_FIRES_AT_ATTRIBUTE, firesAt)
	self._boss:SetAttribute(BossConstants.LASER_ENDS_AT_ATTRIBUTE, firesAt + self._params.durationSec)
end

-- Ignites. `onDone` runs once, when the beam ends for any reason; at once when
-- there is no charge left to fire.
function BossEyeLaser.fire(self: BossEyeLaserInstance, onDone: () -> ())
	if self._state ~= "charging" or not self:_canRun() then
		self:_end()
		onDone()
		return
	end
	self._state = "firing"
	self._onDone = onDone
	self._velocity = Vector3.zero
	self._burnElapsed = 0
	self._passes = 0
	log:info(string.format("%s fires its eye laser", self._boss.Name))
end

function BossEyeLaser.tick(self: BossEyeLaserInstance, dt: number)
	if self._state == "idle" then
		return
	end
	if not self:_canRun() then
		self:_end()
		return
	end
	if self._state == "charging" then
		self._chargeElapsed += dt
		local target = self:_target()
		if target and self._chargeElapsed < self._prepSec - self._params.lockSec then
			self._aim = EyeLaserRules.aimPointFor(target.Position)
		end
		self:_publish(dt)
		return
	end

	self:_burn(dt)
	if self._state ~= "firing" then
		return
	end
	self:_publish(dt)
	if self._burnElapsed >= self._params.durationSec - TIME_EPSILON_SEC then
		self:_end()
	end
end

function BossEyeLaser.destroy(self: BossEyeLaserInstance)
	if self._destroyed then
		return
	end
	self._destroyed = true
	self:_end()
end

----------------------------------------------------------------------
-- Aim
----------------------------------------------------------------------

-- A living player's root, in the world and in the boss's arena.
function BossEyeLaser._canHold(self: BossEyeLaserInstance, root: BasePart): boolean
	local character = root.Parent
	if not character or not root:IsDescendantOf(workspace) then
		return false
	end
	local player = Players:GetPlayerFromCharacter(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return player ~= nil
		and humanoid ~= nil
		and humanoid.Health > 0
		and Arena.idOf(player) == Arena.idOf(self._boss)
end

-- The held target while it can be held, else whatever `getTarget` gives now.
function BossEyeLaser._target(self: BossEyeLaserInstance): BasePart?
	local held = self._held
	if held and self:_canHold(held) then
		return held
	end
	local target = self._getTarget()
	self._held = if target and target.Parent then target else nil
	return self._held
end

-- Where the laser points while charging or firing, nil when idle.
function BossEyeLaser.aimPoint(self: BossEyeLaserInstance): Vector3?
	return if self._state == "idle" then nil else self._aim
end

function BossEyeLaser._publishAim(self: BossEyeLaserInstance)
	self._sincePublish = 0
	self._boss:SetAttribute(BossConstants.LASER_AIM_ATTRIBUTE, self._aim)
	local target = self:_target()
	local player = target and Players:GetPlayerFromCharacter(target.Parent :: any)
	self._boss:SetAttribute(BossConstants.LASER_TARGET_ATTRIBUTE, if player then player.UserId else nil)
	self._boss:SetAttribute(BossConstants.LASER_GAP_ATTRIBUTE,
		if player and target then self._aim - EyeLaserRules.aimPointFor(target.Position) else nil)
end

function BossEyeLaser._publish(self: BossEyeLaserInstance, dt: number)
	self._sincePublish += dt
	if self._sincePublish >= BossConstants.LASER_AIM_PUBLISH_SEC - TIME_EPSILON_SEC then
		self:_publishAim()
	end
end

-- Advances the burn by `dt`: the aim in small steps, with a hit pass at every
-- `tickSec` mark on the way, so a full burn has exactly `tickCount` passes at
-- any frame rate.
function BossEyeLaser._burn(self: BossEyeLaserInstance, dt: number)
	local params = self._params
	local count = EyeLaserRules.tickCount(params)
	local remaining = math.min(dt, params.durationSec - self._burnElapsed)
	while remaining > TIME_EPSILON_SEC and self._state == "firing" do
		local step = math.min(remaining, MAX_AIM_STEP_SEC)
		if self._passes < count then
			step = math.min(step, math.max((self._passes + 1) * params.tickSec - self._burnElapsed, TIME_EPSILON_SEC))
		end
		local target = self:_target()
		if target then
			local topSpeed = EyeLaserRules.trackSpeed(params, self._burnElapsed)
			self._aim, self._velocity = EyeLaserRules.stepAim(
				self._aim,
				self._velocity,
				EyeLaserRules.aimPointFor(target.Position),
				topSpeed,
				params.trackAccel,
				step
			)
		else
			self._velocity = Vector3.zero
		end
		self._burnElapsed += step
		remaining -= step
		if self._passes < count and self._burnElapsed >= (self._passes + 1) * params.tickSec - TIME_EPSILON_SEC then
			self._passes += 1
			self:_pass()
		end
	end
	-- The last mark can fall a rounding error past the end of the burn.
	if self._burnElapsed >= params.durationSec - TIME_EPSILON_SEC then
		while self._passes < count and self._state == "firing" do
			self._passes += 1
			self:_pass()
		end
	end
end

----------------------------------------------------------------------
-- The beam
----------------------------------------------------------------------

function BossEyeLaser._origin(self: BossEyeLaserInstance): Vector3
	local left = BrainBody.find(self._boss, BrainBody.Name.LeftEye)
	local right = BrainBody.find(self._boss, BrainBody.Name.RightEye)
	if left and left:IsA("BasePart") and right and right:IsA("BasePart") then
		return (left.Position + right.Position) / 2
	end
	return self._root.Position + Vector3.new(0, BossConstants.ATTACK_ORIGIN_HEIGHT, 0)
end

-- The first world geometry on the way; no rig, living or dead, is geometry.
function BossEyeLaser._raycast(self: BossEyeLaserInstance, from: Vector3, delta: Vector3): RaycastResult?
	local players = Players:GetPlayers()
	local exclude: { Instance } = { self._boss }
	for _, hittable in Hittables.collect(players, nil) do
		table.insert(exclude, hittable.model)
	end
	for _, player in players do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return workspace:Raycast(from, delta, params)
end

-- One hit pass along the beam as it stands.
function BossEyeLaser._pass(self: BossEyeLaserInstance)
	local from = self:_origin()
	local offset = self._aim - from
	local reach = offset.Magnitude
	if reach <= 0 then
		return
	end
	local direction = offset / reach
	local worldHit = self:_raycast(from, direction * self._params.maxRangeStuds)
	local stopDistance: number? = if worldHit then worldHit.Distance else nil

	local arenaId = Hittables.arenaOfSource(self._boss) or Arena.DEFAULT_ID
	local rigs = Hittables.collect(BroadcastAudience.forArena(arenaId), arenaId)

	-- The nearest shield shell short of the aim and of any wall takes the beam.
	local holder: Hittables.Hittable? = nil
	local shellReach = math.min(reach, stopDistance or reach)
	for _, h in rigs do
		if h.player and h.hum.Health > 0 and SkillBuffs.getShield(h.hum) > 0 then
			local entry = SkillBuffs.shellEntry(from, direction * shellReach, h.hrp.Position, 0)
			if entry then
				holder = h
				shellReach = entry
				stopDistance = entry
			end
		end
	end

	-- A plant nearer than all of those takes it instead.
	local plant, plantEntry = Plants.inTheWay(self._boss, from, direction * shellReach)
	if plant then
		holder = nil
		stopDistance = plantEntry
	end

	for _, h in rigs do
		if not h.player or h == holder or h.hum.Health <= 0 then
			continue
		end
		if EyeLaserRules.hits(from, self._aim, stopDistance, h.hrp.Position, self._params.hitRadius) then
			for _, effect in self._skill.onImpact do
				SkillEffects.apply(effect, h.hum, self._boss, self._skill.name)
			end
			SkillVisuals.spawnImpactCues(self._skill.onImpact, h.hrp)
		end
	end

	if plant then
		SkillEffects.apply(Plants.BOSS_HIT, plant.hum, self._boss, self._skill.name)
	elseif holder then
		SkillBuffs.consumeShield(holder.hum, SkillBuffs.SHELL_BLOCK_COST)
		SkillVisuals.spawnEffectAtPoint(from + direction * shellReach, SHIELD_BLOCK_EFFECT_ID)
	elseif worldHit and worldHit.Distance <= reach + BEAM_SPENT_SLACK_STUDS then
		worldImpactEvent:Fire(worldHit.Instance, worldHit.Position, self._skill.name, self._boss)
	end
end

return BossEyeLaser
