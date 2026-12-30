--!strict

----------------------------------------------------------------------
-- Storm
----------------------------------------------------------------------
-- The life of one storm, Blizzard's delivery: it lands where the target
-- stands, shows its ring, then acts on whoever is inside until it ends.
-- See wiki/design/pvp-spells.md § Blizzard.
--
-- Two ways to act, by which of these the skill gives:
--   tickSec   onImpact lands on entry and again every `tickSec` while inside
--             (a duel: damage and a slow)
--   dwellSec  onImpact lands once per storm, after that long inside without a
--             break, counted from the landing (a boss: the freeze)
--
-- Server only; SkillDelivery's `storm` handler is the caller and lends it the
-- target list and the effect dispatch. Nothing is drawn here: each client
-- draws the storm from a tagged marker part, and stops when that part goes.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local C = require(ReplicatedStorage.Shared.Skills.StormConstants)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)
local SkillEffects = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local SkillTypes = require(ReplicatedStorage.Shared.Skills.SkillTypes)
local SkillVisuals = require(ReplicatedStorage.Shared.Skills.SkillVisuals)
local TargetRules = require(ReplicatedStorage.Shared.Skills.TargetRules)
local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)

local log = Logger.new("Storm")

type Hittable = Hittables.Hittable

export type Hooks = {
	-- Every rig in the caster's arena, themselves included.
	hittables: () -> { Hittable },
	-- The spell's onImpact, on one rig. `withheld`: its shield held the tick
	-- and stopped the slow.
	applyImpact: (humanoid: Humanoid) -> { ok: boolean, withheld: boolean? },
}

-- A storm as someone standing in it sees it.
export type Threat = {
	storm: BasePart,
	centre: Vector3,
	radius: number,
}

-- What a storm remembers of one rig.
type Visit = {
	inside: boolean,
	-- Since when it has been inside without a break.
	since: number,
	nextTickAt: number,
	-- The last tick's slow landed, so leaving starts its last stretch.
	slowed: boolean,
	-- The dwell effect has landed; once per storm.
	spent: boolean,
}

type Live = {
	arenaId: string?,
	source: Instance?,
	centre: Vector3,
	radius: number,
	finish: (why: string) -> (),
}

local Storm = {}

local live: { [BasePart]: Live } = {}

-- Until when a storm's own freeze holds a rig. A second storm leaves that
-- freeze alone; one from another spell it takes over.
local frozenByStorm: { [Humanoid]: number } = setmetatable({}, { __mode = "k" }) :: any

local function contains(centre: Vector3, radius: number, position: Vector3): boolean
	local offset = position - centre
	return Vector3.new(offset.X, 0, offset.Z).Magnitude <= radius
		and offset.Y >= -C.BELOW_STUDS
		and offset.Y <= C.ABOVE_STUDS
end

-- The floor under `position`: not a body and not a letter block.
local function floorBelow(position: Vector3, hittables: { Hittable }): Vector3
	local ignore: { Instance } = CollectionService:GetTagged(LetterBlocks.TAG)
	for _, h in hittables do
		table.insert(ignore, h.model)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	-- Trigger volumes float above the floor.
	params.RespectCanCollide = true
	local hit = workspace:Raycast(position, -Vector3.yAxis * C.GROUND_PROBE_STUDS, params)
	return if hit then hit.Position else position
end

local function effectOf(skill: SkillTypes.SkillSpec, kind: string): SkillTypes.EffectSpec?
	for _, effect in skill.onImpact do
		if effect.kind == kind then
			return effect
		end
	end
	return nil
end

-- The storm `position` stands in, unless `rig` cast it. For the duel bot,
-- which cannot see a ring.
function Storm.threatTo(rig: Instance, position: Vector3): Threat?
	for marker, storm in live do
		if storm.source ~= rig and contains(storm.centre, storm.radius, position) then
			return { storm = marker, centre = storm.centre, radius = storm.radius }
		end
	end
	return nil
end

-- Ends every storm in an arena whose round or arena is over.
function Storm.endArena(arenaId: string)
	local ending: { Live } = {}
	for _, storm in live do
		if storm.arenaId == arenaId then
			table.insert(ending, storm)
		end
	end
	for _, storm in ending do
		storm.finish("its round is over")
	end
end

-- `target` is where the target stands now; the storm never moves after.
function Storm.launch(skill: SkillTypes.SkillSpec, ctx: SkillTypes.DeliveryCtx, target: Vector3, hooks: Hooks): BasePart
	local params = skill.deliveryParams
	local radius: number = params.radiusStuds
	local warnSec: number = params.warnSec
	local durationSec: number = params.durationSec
	local tickSec: number? = params.tickSec
	local dwellSec: number? = params.dwellSec
	local source = ctx.source
	local arenaId = Hittables.arenaOfSource(source)
	local byPlayer = source ~= nil and Players:GetPlayerFromCharacter(source) ~= nil
	local pvp = arenaId ~= nil and Modes.allowsPvP(arenaId)
	local slow = effectOf(skill, "chill")
	local freeze = effectOf(skill, "freeze")

	local centre = floorBelow(target, hooks.hittables())
	local landedAt = os.clock()
	local serverNow = workspace:GetServerTimeNow()

	local marker = Instance.new("Part")
	marker.Name = C.MARKER_NAME
	marker.Size = Vector3.one
	marker.Transparency = 1
	marker.Position = centre
	makeInert(marker, true)
	marker:SetAttribute(C.Attribute.RADIUS, radius)
	marker:SetAttribute(C.Attribute.LANDED_AT, serverNow)
	marker:SetAttribute(C.Attribute.ARMS_AT, serverNow + warnSec)
	marker:SetAttribute(C.Attribute.ENDS_AT, serverNow + warnSec + durationSec)
	CollectionService:AddTag(marker, C.TAG)
	marker.Parent = workspace

	local visits: { [Humanoid]: Visit } = {}
	local connection: RBXScriptConnection? = nil

	-- The slow runs on for its full length from the moment of leaving, unless
	-- a shield stopped it or red has melted it since.
	local function leave(humanoid: Humanoid, visit: Visit)
		visit.inside = false
		if slow and visit.slowed and SkillEffects.isChilled(humanoid) then
			SkillEffects.apply(slow, humanoid, source, skill.name)
		end
		visit.slowed = false
	end

	local ended = false
	local function finish(why: string)
		if ended then
			return
		end
		ended = true
		live[marker] = nil
		if connection then
			connection:Disconnect()
		end
		for humanoid, visit in visits do
			if visit.inside then
				leave(humanoid, visit)
			end
		end
		marker:Destroy()
		log:info(string.format("%s ended: %s", skill.name, why))
		if ctx.onComplete then
			ctx.onComplete()
		end
	end

	local function tick(h: Hittable, visit: Visit, isEntry: boolean)
		local result = hooks.applyImpact(h.hum)
		visit.slowed = result.ok and not result.withheld
		if result.withheld then
			SkillVisuals.spawnEffectAtPoint(h.hrp.Position + Vector3.yAxis * C.BLOCK_SPARK_STUDS, C.Vfx.BLOCKED)
		elseif isEntry and result.ok then
			SkillVisuals.spawnImpactCues(skill.onImpact, h.hrp, ctx.tier, ctx.color)
		end
	end

	-- The dwell effect, unless its freeze would be wasted or doubled: under
	-- refreeze protection, or on a rig another storm still holds. The storm
	-- then keeps waiting, for as long as they stay inside.
	local function tryDwell(h: Hittable, visit: Visit)
		if freeze then
			local now = os.clock()
			local heldUntil = frozenByStorm[h.hum]
			local held = heldUntil ~= nil and now < heldUntil and SkillEffects.isFrozen(h.hum)
			if held or SkillEffects.refusesFreeze(h.hum) then
				return
			end
			frozenByStorm[h.hum] = now + (freeze.durationSec or 0) + C.THAW_SLACK_SEC
		end
		visit.spent = true
		if hooks.applyImpact(h.hum).ok then
			SkillVisuals.spawnImpactCues(skill.onImpact, h.hrp, ctx.tier, ctx.color)
		end
	end

	local function mayAffect(h: Hittable): boolean
		-- The list is the caster's arena already.
		return h.model ~= source
			and TargetRules.mayTarget(arenaId, arenaId, byPlayer and h.player ~= nil, pvp)
	end

	local armed = false
	local function step()
		local now = os.clock()
		local age = now - landedAt
		if not marker.Parent then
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
		if age >= warnSec + durationSec then
			finish("over")
			return
		end
		if not armed and age >= warnSec then
			armed = true
			SkillVisuals.spawnEffectAtPoint(centre, C.Vfx.ARM)
		end

		local present: { [Humanoid]: true } = {}
		for _, h in hooks.hittables() do
			-- A tick can end the round, and with it this storm.
			if ended then
				return
			end
			if h.hum.Health <= 0 or not mayAffect(h) or not contains(centre, radius, h.hrp.Position) then
				continue
			end
			present[h.hum] = true
			local visit = visits[h.hum]
			if not visit then
				visit = { inside = false, since = now, nextTickAt = 0, slowed = false, spent = false }
				visits[h.hum] = visit
			end
			if not visit.inside then
				visit.inside = true
				visit.since = now
				-- Stepping out and back in never adds a tick.
				visit.nextTickAt = math.max(visit.nextTickAt, landedAt + warnSec)
			end
			if not armed then
				continue
			end
			if tickSec and now >= visit.nextTickAt then
				-- On the beat while inside, so the ticks do not drift.
				local late = now - visit.nextTickAt
				local isEntry = not visit.slowed
				visit.nextTickAt = (if late < tickSec then visit.nextTickAt else now) + tickSec
				tick(h, visit, isEntry)
			end
			if dwellSec and not visit.spent and now - visit.since >= dwellSec then
				tryDwell(h, visit)
			end
		end
		for humanoid, visit in visits do
			if visit.inside and not present[humanoid] then
				leave(humanoid, visit)
			end
		end
	end

	live[marker] = { arenaId = arenaId, source = source, centre = centre, radius = radius, finish = finish }
	SkillVisuals.spawnEffectAtPoint(centre, C.Vfx.LAND)
	log:info(string.format("%s landed at %s", skill.name, tostring(centre)))
	connection = RunService.Heartbeat:Connect(step)
	-- Whoever stands here now has been inside since the landing.
	step()
	return marker
end

return Storm
