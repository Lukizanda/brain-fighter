--!strict

----------------------------------------------------------------------
-- FlameCloak
----------------------------------------------------------------------
-- The life of one Flame Cloak (wiki/design/flame-cloak.md): its caster burns,
-- runs faster and jumps higher, and hurts whoever they run into.
--
-- A pass is one entry into a body. It hurts once however long they stay, and
-- they must come out before the next counts. `maxPasses` is the most one cast
-- hurts one rig; `endsOnHit` (a duel's ram) ends the cloak with the first hit
-- on a fighter, a plant not being one.
--
-- The boss's body is solid in the middle, so the runner passes through it for
-- as long as the cloak lasts. If it ends while they are inside, they are put
-- out the way they were running.
--
-- Server only; SkillDelivery's `cloak` handler is the caller and lends it the
-- target list and the effect dispatch. Walk speed and jump belong to
-- SkillEffects. Nothing is drawn here: clients draw a rig that carries
-- CLOAKED_ATTRIBUTE.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local C = require(ReplicatedStorage.Shared.Skills.FlameCloakConstants)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)
local Shove = require(ReplicatedStorage.Shared.Skills.Shove)
local SkillBuffs = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillEffects = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local SkillTypes = require(ReplicatedStorage.Shared.Skills.SkillTypes)
local SkillVisuals = require(ReplicatedStorage.Shared.Skills.SkillVisuals)
local TargetRules = require(ReplicatedStorage.Shared.Skills.TargetRules)

local log = Logger.new("FlameCloak")

type Hittable = Hittables.Hittable

export type Hooks = {
	-- Every rig in the caster's arena, themselves included.
	hittables: () -> { Hittable },
	-- The spell's onImpact, on one rig.
	applyImpact: (humanoid: Humanoid) -> (),
}

-- What a cloak remembers of one rig.
type Visit = {
	inside: boolean,
	passes: number,
	-- Where the runner was, seen from that body's centre.
	offset: Vector3?,
}

type Live = {
	arenaId: string?,
	visits: { [Humanoid]: Visit },
	finish: (why: string) -> (),
}

local FlameCloak = {}

local live: { [Model]: Live } = {}

local function isBoss(model: Model): boolean
	return CollectionService:HasTag(model, SkillConstants.BOSS_TAG)
end

-- The drum a runner's centre is in while they touch `h`.
local function drumOf(h: Hittable): (Vector3, Vector3)
	local own = Vector3.new(C.RUNNER_HALF_WIDTH_STUDS, C.RUNNER_HALF_HEIGHT_STUDS, C.RUNNER_HALF_WIDTH_STUDS)
	local centre = h.hrp.Position
	local half: Vector3
	if h.isPlant then
		half = h.hrp.Size / 2
	elseif isBoss(h.model) then
		centre += C.BOSS_RISE
		half = Vector3.new(C.BOSS_HALF_WIDTH_STUDS, C.BOSS_HALF_HEIGHT_STUDS, C.BOSS_HALF_WIDTH_STUDS)
	else
		half = Vector3.new(C.RIG_HALF_WIDTH_STUDS, C.RIG_HALF_HEIGHT_STUDS, C.RIG_HALF_WIDTH_STUDS)
	end
	return centre, (half + own) * 2
end

local function contains(size: Vector3, offset: Vector3, margin: number): boolean
	return Vector3.new(offset.X, 0, offset.Z).Magnitude <= size.X / 2 + margin
		and math.abs(offset.Y) <= size.Y / 2 + margin
end

-- How far along `heading` (flat, unit) the edge of the drum is, from inside.
local function toEdge(size: Vector3, offset: Vector3, heading: Vector3): number
	local radius = size.X / 2 + C.EXIT_MARGIN_STUDS
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local along = flat:Dot(heading)
	return -along + math.sqrt(math.max(0, along * along - flat:Dot(flat) + radius * radius))
end

-- Put the runner out of a body: the way they run, or, where a wall or a ledge
-- is in the way, whichever way has the most room for what it takes. Far enough
-- from both where the server sees them and `ahead`, where they may be by now.
local function eject(runner: Model, size: Vector3, offset: Vector3, ahead: Vector3, heading: Vector3)
	local side = heading:Cross(Vector3.yAxis)
	local best: Vector3? = nil
	local bestStuds, bestShare = 0, 0
	for _, way in { heading, side, -side, -heading } do
		local needed = math.max(0, toEdge(size, offset, way), toEdge(size, ahead, way))
		local share = if needed > 0 then math.min(1, Shove.clearDistance(runner, way, needed) / needed) else 1
		if share > bestShare then
			best, bestStuds, bestShare = way, needed, share
		end
	end
	if not best then
		log:warn(runner.Name .. " ended inside a body with no way out")
		return
	end
	log:info(string.format("%s put out of a body, %.1f studs", runner.Name, bestStuds))
	Shove.deliver(runner, best, bestStuds)
end

-- Ends every cloak in an arena whose round or arena is over.
function FlameCloak.endArena(arenaId: string)
	local ending: { Live } = {}
	for _, cloak in live do
		if cloak.arenaId == arenaId then
			table.insert(ending, cloak)
		end
	end
	for _, cloak in ending do
		cloak.finish("its round is over")
	end
end

function FlameCloak.launch(
	skill: SkillTypes.SkillSpec,
	ctx: SkillTypes.DeliveryCtx,
	runner: Model,
	humanoid: Humanoid,
	hooks: Hooks
)
	local params = skill.deliveryParams
	local durationSec: number = params.durationSec
	local maxPasses: number = params.maxPasses
	local endsOnHit: boolean = params.endsOnHit == true
	local arenaId = Hittables.arenaOfSource(runner)
	local byPlayer = Players:GetPlayerFromCharacter(runner) ~= nil
	local pvp = arenaId ~= nil and Modes.allowsPvP(arenaId)

	-- Cast again: a new cloak, but a body they are in now they have already
	-- passed into.
	local visits: { [Humanoid]: Visit } = {}
	local previous = live[runner]
	if previous then
		for other, visit in previous.visits do
			visits[other] = { inside = visit.inside, passes = 0, offset = visit.offset }
		end
		-- So that `finish` finds nobody to put out.
		table.clear(previous.visits)
		previous.finish("cast again")
	end

	local endsAt = os.clock() + durationSec
	local startRoot = CharacterRefs.rootOf(runner)
	local facing = if startRoot then startRoot.CFrame.LookVector else -Vector3.zAxis
	local running = Vector3.new(facing.X, 0, facing.Z)
	running = if running.Magnitude > 0 then running.Unit else -Vector3.zAxis
	local lastPosition: Vector3? = nil
	local connection: RBXScriptConnection? = nil
	local passThrough: { [Model]: { NoCollisionConstraint } } = {}

	local function openBody(body: Model)
		if passThrough[body] then
			return
		end
		local made: { NoCollisionConstraint } = {}
		for _, mine in C.SOLID_PARTS do
			local own = runner:FindFirstChild(mine)
			if not own or not own:IsA("BasePart") then
				continue
			end
			for _, theirs in C.SOLID_PARTS do
				local other = body:FindFirstChild(theirs)
				if other and other:IsA("BasePart") then
					local constraint = Instance.new("NoCollisionConstraint")
					constraint.Name = C.PASS_THROUGH_NAME
					constraint.Part0 = own
					constraint.Part1 = other
					constraint.Parent = own
					table.insert(made, constraint)
				end
			end
		end
		passThrough[body] = made
	end

	local function closeBodies()
		for _, made in passThrough do
			for _, constraint in made do
				constraint:Destroy()
			end
		end
		table.clear(passThrough)
	end

	local ended = false
	local function finish(why: string)
		if ended then
			return
		end
		ended = true
		if connection then
			connection:Disconnect()
		end
		live[runner] = nil
		SkillEffects.endBoost(humanoid)
		runner:SetAttribute(SkillConstants.CLOAKED_ATTRIBUTE, nil)

		local root = CharacterRefs.rootOf(runner)
		local ejected = false
		if root and CharacterRefs.isAlive(runner) then
			local lead = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1) * C.EJECT_LEAD_SEC
			for _, h in hooks.hittables() do
				-- Nobody is in `visits` when a new cloak takes over.
				if visits[h.hum] and isBoss(h.model) then
					local centre, size = drumOf(h)
					local offset = root.Position - centre
					if contains(size, offset, 0) or contains(size, offset + lead, 0) then
						ejected = true
						eject(runner, size, offset, offset + lead, running)
					end
				end
			end
		end
		if ejected then
			task.delay(C.EJECT_GRACE_SEC, closeBodies)
		else
			closeBodies()
		end
		log:info(string.format("%s on %s ended: %s", skill.name, runner.Name, why))
		if ctx.onComplete then
			ctx.onComplete()
		end
	end

	-- One pass. True when it landed: not on a rig that could not be hurt now,
	-- whose pass is not used up either.
	local function hit(h: Hittable): boolean
		local health, shield = h.hum.Health, SkillBuffs.getShield(h.hum)
		hooks.applyImpact(h.hum)
		if h.hum.Health >= health and SkillBuffs.getShield(h.hum) >= shield then
			return false
		end
		SkillVisuals.spawnImpactCues(skill.onImpact, h.hrp, ctx.tier, ctx.color)
		log:info(string.format("%s ran through %s", runner.Name, h.model.Name))
		return true
	end

	local function mayAffect(h: Hittable): boolean
		-- The list is the caster's arena already.
		return h.model ~= runner
			and TargetRules.mayTarget(arenaId, arenaId, byPlayer and h.player ~= nil, pvp)
	end

	local function step()
		if not CharacterRefs.isAlive(runner) then
			finish("its caster is gone")
			return
		end
		if Hittables.arenaOfSource(runner) ~= arenaId then
			finish("its caster left the arena")
			return
		end
		local root = CharacterRefs.rootOf(runner)
		if not root then
			finish("its caster has no root")
			return
		end
		local position = root.Position
		if lastPosition then
			local moved = (position - lastPosition) * Vector3.new(1, 0, 1)
			if moved.Magnitude >= C.MIN_HEADING_STEP_STUDS then
				running = moved.Unit
			end
		end
		lastPosition = position

		for _, h in hooks.hittables() do
			-- A hit can end the round, and with it this cloak.
			if ended then
				return
			end
			if h.hum.Health <= 0 or not mayAffect(h) then
				continue
			end
			local visit = visits[h.hum]
			if not visit then
				visit = { inside = false, passes = 0 }
				visits[h.hum] = visit
			end
			if isBoss(h.model) then
				openBody(h.model)
			end

			-- Both may have moved, so the step is the runner's as that body sees it.
			local centre, size = drumOf(h)
			local offset = position - centre
			local before = visit.offset or offset
			visit.offset = offset
			if visit.inside then
				visit.inside = contains(size, offset, C.EXIT_MARGIN_STUDS)
				continue
			end
			local stepped = offset - before
			local crossed = stepped.Magnitude <= C.MAX_STEP_STUDS
				and Hittables.drumEntry(Vector3.zero, size, before, stepped) ~= nil
			if not crossed and not contains(size, offset, 0) then
				continue
			end
			visit.inside = contains(size, offset, C.EXIT_MARGIN_STUDS)
			if visit.passes >= maxPasses or not hit(h) then
				continue
			end
			visit.passes += 1
			if endsOnHit and not h.isPlant then
				finish("it rammed " .. h.model.Name)
				return
			end
		end
		if not ended and os.clock() >= endsAt then
			finish("over")
		end
	end

	live[runner] = { arenaId = arenaId, visits = visits, finish = finish }
	SkillEffects.boost(humanoid, params.speedFactor, params.jumpHeightStuds)
	runner:SetAttribute(SkillConstants.CLOAKED_ATTRIBUTE, true)
	log:info(string.format("%s on %s for %.1f s", skill.name, runner.Name, durationSec))
	connection = RunService.Heartbeat:Connect(step)
end

return FlameCloak
