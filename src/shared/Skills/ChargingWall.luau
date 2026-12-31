--!strict

----------------------------------------------------------------------
-- ChargingWall
----------------------------------------------------------------------
-- The life of one Charging Wall, Stone Wall's duel version: it rises where
-- its caster put it (`ctx.target`), or facing the rival when that is no spot, stands as cover, locks a direction and shakes, then travels that
-- line until it hits a rival, meets cover, is broken or runs out of reach.
-- See wiki/design/pvp-spells.md § The Charging Wall.
--
-- Server only; SkillDelivery's `charging_wall` handler is the caller and
-- lends it the target list and the effect dispatch. This is the one writer
-- of the slab's CFrame once its rise is over.
--
-- What it looks like is not drawn here. A part moved by the server steps
-- visibly on a client, so each client hides the real slab while it travels
-- and draws its own from the attributes published at the lock.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BreakableWallConstants = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants)
local C = require(ReplicatedStorage.Shared.Skills.ChargingWallConstants)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local SkillTypes = require(ReplicatedStorage.Shared.Skills.SkillTypes)
local SkillVisuals = require(ReplicatedStorage.Shared.Skills.SkillVisuals)

local log = Logger.new("ChargingWall")

local worldImpactEvent = ReplicatedStorage.Shared.Skills.SkillEvents.WorldImpact :: BindableEvent

type Hittable = Hittables.Hittable

export type Hooks = {
	-- Everyone the caster could hit, themselves included.
	hittables: () -> { Hittable },
	-- The spell's onImpact, on one rig.
	applyImpact: (humanoid: Humanoid) -> (),
	-- A foot position dropped onto the floor below it.
	settle: (foot: CFrame) -> CFrame,
}

-- A locked wall, as someone in its way sees it.
export type Threat = {
	wall: BasePart,
	-- Level unit vector across the lane.
	right: Vector3,
	-- Signed studs from the lane's centre line, along `right`.
	across: number,
	-- Studs from the centre line at which a body is clear.
	clearAt: number,
}

type Live = {
	slab: BasePart,
	source: Instance?,
	start: Vector3,
	direction: Vector3,
	right: Vector3,
	reach: number,
}

local ChargingWall = {}

local live: { [BasePart]: Live } = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function nearestRival(hittables: { Hittable }, source: Instance?, from: Vector3, range: number): Hittable?
	local nearest: Hittable? = nil
	local nearestDistance = range
	for _, h in hittables do
		if h.isPlant or h.hum.Parent == source or h.hum.Health <= 0 then
			continue
		end
		local distance = (h.hrp.Position - from).Magnitude
		if distance <= nearestDistance then
			nearest, nearestDistance = h, distance
		end
	end
	return nearest
end

-- What counts as cover to the wall: solid things that are neither a body nor
-- a letter block.
local function coverParams(slab: BasePart, hittables: { Hittable }): RaycastParams
	local ignore: { Instance } = { slab }
	for _, h in hittables do
		if h.hum.Parent then
			table.insert(ignore, h.hum.Parent)
		end
	end
	for _, block in CollectionService:GetTagged(LetterBlocks.TAG) do
		table.insert(ignore, block)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	params.RespectCanCollide = true
	return params
end

-- Bodies stop colliding with a wall that has started to move: a hit is
-- decided here, and an anchored part driven into a character throws it.
local function letBodiesThrough(slab: BasePart, hittables: { Hittable })
	for _, h in hittables do
		local rig = h.hum.Parent
		if not rig then
			continue
		end
		for _, part in rig:GetDescendants() do
			if part:IsA("BasePart") then
				local pass = Instance.new("NoCollisionConstraint")
				pass.Part0 = slab
				pass.Part1 = part
				pass.Parent = slab
			end
		end
	end
end

-- The wall that will run over `position`, if one is locked onto that line and
-- was not cast by `rig` itself. For the duel bot, which cannot see a lane.
function ChargingWall.threatTo(rig: Instance, position: Vector3): Threat?
	for slab, wall in live do
		if wall.source == rig then
			continue
		end
		local offset = flat(position - wall.start)
		local along = offset:Dot(wall.direction)
		local across = offset:Dot(wall.right)
		local clearAt = slab.Size.X / 2 + C.BODY_RADIUS_STUDS
		if along > 0 and along <= wall.reach + C.BODY_RADIUS_STUDS and math.abs(across) <= clearAt then
			return { wall = slab, right = wall.right, across = across, clearAt = clearAt }
		end
	end
	return nil
end

function ChargingWall.launch(skill: SkillTypes.SkillSpec, ctx: SkillTypes.DeliveryCtx, hooks: Hooks): BasePart
	local params = skill.deliveryParams
	local size: Vector3 = params.size
	local standSec: number = params.standSec
	local shakeSec: number = params.shakeSec
	local speed: number = params.speed
	local maxTravel: number = params.maxTravelStuds
	local maxHealth: number = params.health
	local range: number = params.rivalRangeStuds
	local source = ctx.source

	-- Toward the rival, or ahead of the caster when there is none.
	local root = CharacterRefs.rootOf(source)
	local from = if root then root.CFrame else ctx.origin
	local rival = nearestRival(hooks.hittables(), source, from.Position, range)
	local toRival = if rival then flat(rival.hrp.Position - from.Position) else flat(from.LookVector)
	local heading = if toRival.Magnitude > 0 then toRival.Unit else -Vector3.zAxis
	local distance: number = params.placeDistanceStuds
	if rival then
		distance = math.min(distance, toRival.Magnitude * C.PLACE_MAX_SHARE)
	end
	local footPosition = from.Position + heading * distance
	local foot: CFrame
	local spot = ctx.target
	if typeof(spot) == "Vector3" then
		-- Across the line from its caster, as their marker showed it. It turns to
		-- the rival at the lock.
		local ahead = flat(spot - from.Position)
		heading = if ahead.Magnitude > 0 then ahead.Unit else heading
		foot = CFrame.lookAlong(spot, heading)
	else
		foot = hooks.settle(CFrame.lookAt(footPosition, footPosition + heading))
	end

	local slab = SkillVisuals.spawnBarrier(foot, {
		size = size,
		color = params.color,
		lifetimeSec = standSec + shakeSec + maxTravel / speed + C.LIFETIME_SLACK_SEC,
		cosmeticEffectId = params.cosmeticEffectId,
	})
	-- Where it stands once risen; `slab` itself is still in the ground.
	local standing = foot * CFrame.new(0, size.Y / 2, 0)

	local connections: { RBXScriptConnection } = {}
	local ended = false
	local function finish(why: string)
		if ended then
			return
		end
		ended = true
		live[slab] = nil
		for _, connection in connections do
			connection:Disconnect()
		end
		-- Its removal is what every client crumbles it on.
		slab:Destroy()
		log:info(string.format("%s ended: %s", skill.name, why))
		if ctx.onComplete then
			ctx.onComplete()
		end
	end

	local health = maxHealth
	table.insert(connections, worldImpactEvent.Event:Connect(function(hit: any, _position: any, shot: any, shooter: any)
		if hit ~= slab or shooter == source then
			return
		end
		health -= BreakableWallConstants.SPELL_WALL_DAMAGE[shot] or 0
		slab:SetAttribute(C.Attribute.DAMAGE, math.clamp(1 - health / maxHealth, 0, 1))
		if health <= 0 then
			finish("broken by " .. tostring(shot))
		end
	end))

	local bornAt = os.clock()
	local travelled = 0
	local direction = heading
	local right = foot.RightVector
	local turned = standing

	-- How far the wall's middle can go from `at` before cover, up to `studs`.
	local function castCore(at: number, studs: number, cover: RaycastParams): RaycastResult?
		local core = CFrame.lookAlong(foot.Position + Vector3.yAxis * C.CORE_HEIGHT_STUDS + direction * at, direction)
		return workspace:Blockcast(core, C.CORE_SIZE, direction * studs, cover)
	end

	local function lock()
		local hittables = hooks.hittables()
		local mark = nearestRival(hittables, source, foot.Position, range)
		local toMark = if mark then flat(mark.hrp.Position - foot.Position) else Vector3.zero
		if toMark.Magnitude > 0 then
			direction = toMark.Unit
		end
		-- Both faces are alike, so it turns whichever way is shorter.
		local facing = if direction:Dot(standing.LookVector) < 0 then -direction else direction
		turned = CFrame.lookAlong(standing.Position, facing)
		right = direction:Cross(Vector3.yAxis)

		local block = castCore(0, maxTravel, coverParams(slab, hittables))
		local reach = if block then block.Distance else maxTravel
		live[slab] = {
			slab = slab, source = source, start = standing.Position,
			direction = direction, right = right, reach = reach,
		}
		letBodiesThrough(slab, hittables)
		slab:SetAttribute(C.Attribute.DIRECTION, direction)
		slab:SetAttribute(C.Attribute.SPEED, speed)
		slab:SetAttribute(C.Attribute.REACH, reach)
		slab:SetAttribute(C.Attribute.SHAKE_SEC, shakeSec)
		slab:SetAttribute(C.Attribute.LAUNCH_AT, workspace:GetServerTimeNow() + shakeSec)
		SkillVisuals.spawnEffectAtPoint(foot.Position, C.Vfx.WARN)
	end

	local flattened: { [Humanoid]: true } = {}

	-- The rival the wall runs into between `before` and `after`, unless cover
	-- stands between them and where the wall started. A plant in its way is hit
	-- once and rolled over.
	local function victimIn(before: number, after: number, hittables: { Hittable }, cover: RaycastParams): Hittable?
		local victim: Hittable? = nil
		for _, h in hittables do
			if h.hum.Parent == source or h.hum.Health <= 0 then
				continue
			end
			local girth = if h.isPlant then h.hrp.Size.X / 2 else C.BODY_RADIUS_STUDS
			local halfDepth = size.Z / 2 + girth
			local offset = h.hrp.Position - standing.Position
			local along = offset:Dot(direction)
			if along < before - halfDepth or along > after + halfDepth then
				continue
			end
			if math.abs(offset:Dot(right)) > size.X / 2 + girth
				or math.abs(offset.Y) > size.Y / 2 + girth then
				continue
			end
			local origin = h.hrp.Position - direction * along
			if along > 0 and workspace:Raycast(origin, direction * along, cover) then
				continue
			end
			if not h.isPlant then
				victim = victim or h
			elseif not flattened[h.hum] then
				flattened[h.hum] = true
				hooks.applyImpact(h.hum)
				SkillVisuals.spawnEffectAtPoint(h.hrp.Position, C.Vfx.HIT)
			end
		end
		return victim
	end

	local function travel(sinceLaunch: number)
		local before = travelled
		travelled = math.min(speed * sinceLaunch, maxTravel)
		slab.CFrame = turned + direction * travelled

		local hittables = hooks.hittables()
		local cover = coverParams(slab, hittables)
		local victim = victimIn(before, travelled, hittables, cover)
		if victim then
			hooks.applyImpact(victim.hum)
			SkillVisuals.spawnEffectAtPoint(victim.hrp.Position, C.Vfx.HIT)
			finish("hit " .. (if victim.hum.Parent then victim.hum.Parent.Name else "?"))
			return
		end
		local block = castCore(before, travelled - before, cover)
		if block then
			worldImpactEvent:Fire(block.Instance, block.Position, skill.name, source)
			finish("stopped by " .. block.Instance.Name)
		elseif travelled >= maxTravel then
			finish("out of reach")
		end
	end

	local locked = false
	table.insert(connections, RunService.Heartbeat:Connect(function()
		if not slab.Parent then
			finish("removed")
			return
		end
		if not CharacterRefs.isAlive(source) then
			finish("its caster is gone")
			return
		end
		local elapsed = os.clock() - bornAt
		if elapsed < standSec then
			return
		end
		if not locked then
			locked = true
			lock()
		end
		local shaking = elapsed - standSec
		if shaking < shakeSec then
			slab.CFrame = standing:Lerp(turned, shaking / shakeSec)
			return
		end
		travel(shaking - shakeSec)
	end))

	log:info(string.format("%s raised at %s", skill.name, tostring(foot.Position)))
	return slab
end

return ChargingWall
