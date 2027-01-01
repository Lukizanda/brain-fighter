--!strict

----------------------------------------------------------------------
-- Pootunia
----------------------------------------------------------------------
-- The life of one Pootunia, green's tier 3: a plant rooted where its caster
-- put it (`ctx.target`, a floor PlaceSpot has passed), or where they stood. It lobs bombs at the caster's opponent (Skills/PootuniaBomb) and heals
-- the caster and their teammates beside it, until its time is up, it is destroyed, or its
-- caster falls or leaves. See wiki/design/pvp-spells.md § Pootunia.
--
-- Server only; SkillDelivery's `plant` handler is the caller and lends it the
-- target list and the effect dispatch. Who may hit it is
-- Skills/Plants. Nothing is drawn here: each client draws a plant from its
-- marker part (the contract is at the top of client/Vfx/PootuniaVfx).
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local DamageBasis = require(ReplicatedStorage.Shared.Health.DamageBasis)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)
local Plants = require(ReplicatedStorage.Shared.Skills.Plants)
local PootuniaBomb = require(ReplicatedStorage.Shared.Skills.PootuniaBomb)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillTypes = require(ReplicatedStorage.Shared.Skills.SkillTypes)
local TargetRules = require(ReplicatedStorage.Shared.Skills.TargetRules)
local groundUnder = require(ReplicatedStorage.Shared.Skills.groundUnder)
local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)

local log = Logger.new("Pootunia")

local MODEL_NAME = "PootuniaPlant"
local ROOT_NAME = "HumanoidRootPart"
-- From a caster's root, about where their right hand throws.
local HAND_OFFSET = Vector3.new(1.5, 1, -1)
-- The floor is looked for below the caster, from their root down.
local GROUND_PROBE_STUDS = 60
-- A body counts as beside the plant from this far below its foot to this far
-- above it, so a jump does not stop the heal and a balcony is out of it.
local HEAL_BELOW_STUDS = 6
local HEAL_ABOVE_STUDS = 14
-- A wind-up this late for its beat, because nobody was there to shoot at, moves
-- the shot back instead of being cut short.
local WINDUP_LATE_SEC = 0.1
-- The healing sign outlives a late tick by this.
local HEAL_SIGN_SLACK_SEC = 0.25

type Hittable = Hittables.Hittable

export type Hooks = {
	-- Every rig in the caster's arena, themselves included, and the plants
	-- they could hit.
	hittables: () -> { Hittable },
	-- The spell's onImpact, on one rig.
	applyImpact: (humanoid: Humanoid) -> (),
	-- One bomb's damage, on one rig, and one beat of its cloud's.
	applyBlast: (humanoid: Humanoid) -> (),
	applyCloud: (humanoid: Humanoid) -> (),
}

type Live = {
	model: Model,
	source: Instance?,
	arenaId: string?,
	finish: (why: string) -> (),
}

local Pootunia = {}

local live: { [Model]: Live } = {}

-- When each rig may next be healed, whichever plant does it: beside two
-- plants the heal is still one plant's.
local nextHealAt: { [Humanoid]: number } = setmetatable({}, { __mode = "k" }) :: any

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- The plant `source` has standing, if any.
function Pootunia.plantOf(source: Instance): Model?
	for model, plant in live do
		if plant.source == source then
			return model
		end
	end
	return nil
end

-- Ends every plant in an arena whose round or arena is over, and every bomb.
function Pootunia.endArena(arenaId: string)
	local ending: { Live } = {}
	for _, plant in live do
		if plant.arenaId == arenaId then
			table.insert(ending, plant)
		end
	end
	for _, plant in ending do
		plant.finish("its round is over")
	end
	PootuniaBomb.endArena(arenaId)
end

-- The body a spell meets and the marker it is drawn from, not yet in the
-- world. The body never blocks, and no ray finds it: shots are tested against
-- its root, as they are against a player's.
local function build(foot: CFrame, health: number, arenaId: string?): (Model, Humanoid, BasePart)
	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	if arenaId then
		model:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
	end
	DamageBasis.set(model, HealthConstants.DEFAULT_MAX_HEALTH)

	local root = Instance.new("Part")
	root.Name = ROOT_NAME
	root.Size = C.BODY_SIZE
	root.Transparency = 1
	root.CFrame = foot * CFrame.new(0, C.BODY_SIZE.Y / 2, 0)
	makeInert(root, true)
	root.Parent = model
	model.PrimaryPart = root

	local humanoid = Instance.new("Humanoid")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.EvaluateStateMachine = false
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = health
	humanoid.Health = health
	humanoid.Parent = model

	local marker = Instance.new("Part")
	marker.Name = C.MARKER_NAME
	marker.Size = Vector3.one
	marker.Transparency = 1
	marker.CFrame = foot
	makeInert(marker, true)
	marker.Parent = model
	return model, humanoid, marker
end

function Pootunia.launch(skill: SkillTypes.SkillSpec, ctx: SkillTypes.DeliveryCtx, hooks: Hooks): Model
	local params = skill.deliveryParams
	local durationSec: number = params.durationSec
	local healRadius: number = params.healRadiusStuds
	local healTickSec: number = params.healTickSec
	local bombEverySec: number = params.bombEverySec
	local source = ctx.source
	local arenaId = Hittables.arenaOfSource(source)
	local byPlayer = source ~= nil and Players:GetPlayerFromCharacter(source) ~= nil
	local pvp = arenaId ~= nil and Modes.allowsPvP(arenaId)
	local inDuel = arenaId ~= nil and Modes.isDuelArena(arenaId)

	-- One per caster.
	local previous = source and Pootunia.plantOf(source)
	if previous then
		live[previous].finish("replaced")
	end

	local root = CharacterRefs.rootOf(source)
	local from = if root then root.CFrame else ctx.origin
	local floor = if typeof(ctx.target) == "Vector3"
		then ctx.target
		else groundUnder(from.Position, hooks.hittables(), GROUND_PROBE_STUDS)
	local look = flat(from.LookVector)
	local foot = if look.Magnitude > 0 then CFrame.lookAlong(floor, look.Unit) else CFrame.new(floor)

	local plantedAt = os.clock()
	local serverNow = workspace:GetServerTimeNow()
	local ownerId = if source then Plants.ownerIdOf(source) else Plants.NO_PLAYER_ID
	local model, humanoid, marker = build(foot, params.health, arenaId)
	marker:SetAttribute(C.Attribute.OWNER_ID, ownerId)
	marker:SetAttribute(C.Attribute.HEAL_RADIUS, healRadius)
	marker:SetAttribute(C.Attribute.PLANTED_AT, serverNow)
	marker:SetAttribute(C.Attribute.ENDS_AT, serverNow + durationSec)
	marker:SetAttribute(C.Attribute.HEALTH, 1)
	marker:SetAttribute(C.Attribute.THROWN_FROM, from:PointToWorldSpace(HAND_OFFSET))
	local aimedAt = Instance.new("ObjectValue")
	aimedAt.Name = C.TARGET_VALUE_NAME
	aimedAt.Parent = marker
	CollectionService:AddTag(marker, C.TAG)

	local connections: { RBXScriptConnection } = {}
	local ended = false
	local function finish(why: string)
		if ended then
			return
		end
		ended = true
		live[model] = nil
		for _, connection in connections do
			connection:Disconnect()
		end
		if humanoid.Health > 0 then
			model:Destroy()
		else
			-- So that every client has its last health and draws a kill.
			task.delay(C.KILL_LINGER_SEC, model.Destroy, model)
		end
		log:info(string.format("%s ended: %s", skill.name, why))
		if ctx.onComplete then
			ctx.onComplete()
		end
	end

	table.insert(connections, humanoid.HealthChanged:Connect(function(health: number)
		marker:SetAttribute(C.Attribute.HEALTH, math.clamp(health / humanoid.MaxHealth, 0, 1))
		if health <= 0 then
			finish("destroyed")
		end
	end))

	-- Whom its caster may fight, and so whom its bombs hurt.
	local function isFoe(h: Hittable): boolean
		return h.model ~= source and TargetRules.mayTarget(arenaId, arenaId, byPlayer and h.player ~= nil, pvp)
	end

	-- Whom it shoots at: the boss where there is one, else the nearest rig its
	-- caster may fight.
	local function pickTarget(rigs: { Hittable }): Model?
		local nearest: Model? = nil
		local nearestDistance = math.huge
		for _, h in rigs do
			if h.isPlant or h.hum.Health <= 0 or not isFoe(h) then
				continue
			end
			if CollectionService:HasTag(h.model, SkillConstants.BOSS_TAG) then
				return h.model
			end
			local distance = (h.hrp.Position - floor).Magnitude
			if distance < nearestDistance then
				nearest, nearestDistance = h.model, distance
			end
		end
		return nearest
	end

	local function isFriend(h: Hittable): boolean
		return h.model == source or (h.player ~= nil and not pvp and not inDuel)
	end

	local function healBeside(rigs: { Hittable }, now: number)
		for _, h in rigs do
			local offset = h.hrp.Position - floor
			if not isFriend(h) or h.hum.Health <= 0 or h.hum.Health >= h.hum.MaxHealth
				or flat(offset).Magnitude > healRadius
				or offset.Y < -HEAL_BELOW_STUDS or offset.Y > HEAL_ABOVE_STUDS then
				continue
			end
			local dueAt = nextHealAt[h.hum] or now
			if now < dueAt then
				continue
			end
			-- On the beat while it is being healed, so the ticks do not drift.
			nextHealAt[h.hum] = (if now - dueAt < healTickSec then dueAt else now) + healTickSec
			hooks.applyImpact(h.hum)
			h.model:SetAttribute(
				C.HEALING_UNTIL_ATTRIBUTE,
				workspace:GetServerTimeNow() + healTickSec + HEAL_SIGN_SLACK_SEC
			)
		end
	end

	local nextShotAt = plantedAt + params.firstBombSec
	-- The stamp of the shot being wound up for. A plant that ends first never
	-- fires it.
	local shotAt: number? = nil
	local function windUp(now: number)
		if nextShotAt - now < C.WINDUP_SEC - WINDUP_LATE_SEC then
			nextShotAt = now + C.WINDUP_SEC
		end
		local stamp = workspace:GetServerTimeNow() + nextShotAt - now
		shotAt = stamp
		marker:SetAttribute(C.Attribute.SHOT_AT, stamp)
	end

	local function lob(targetRoot: BasePart, firedAt: number)
		PootuniaBomb.launch({
			source = source,
			arenaId = arenaId,
			ownerId = ownerId,
			from = floor + Vector3.yAxis * C.TIP_HEIGHT_STUDS,
			target = targetRoot.Position,
			firedAt = firedAt,
			radius = params.bombRadiusStuds,
			flightSec = params.bombFlightSec,
			cloudSec = params.cloudSec,
			cloudTickSec = params.cloudTickSec,
			hittables = hooks.hittables,
			mayHit = isFoe,
			applyBlast = hooks.applyBlast,
			applyCloud = hooks.applyCloud,
		})
	end

	local function step()
		local now = os.clock()
		if not model.Parent then
			finish("removed")
			return
		end
		if not CharacterRefs.isAlive(source) then
			finish("its caster is gone")
			return
		end
		if Hittables.arenaOfSource(source) ~= arenaId then
			finish("its caster left the arena")
			return
		end
		if now - plantedAt >= durationSec then
			finish("over")
			return
		end

		local rigs = hooks.hittables()
		healBeside(rigs, now)

		local target = pickTarget(rigs)
		if aimedAt.Value ~= target then
			aimedAt.Value = target
		end
		if target and not shotAt and now >= nextShotAt - C.WINDUP_SEC then
			windUp(now)
		end
		if shotAt and now >= nextShotAt then
			local targetRoot = CharacterRefs.rootOf(target)
			if targetRoot then
				lob(targetRoot, shotAt)
			end
			nextShotAt += bombEverySec
			shotAt = nil
		end
	end

	live[model] = { model = model, source = source, arenaId = arenaId, finish = finish }
	model.Parent = workspace
	log:info(string.format("%s planted at %s", skill.name, tostring(floor)))
	table.insert(connections, RunService.Heartbeat:Connect(step))
	step()
	return model
end

return Pootunia
