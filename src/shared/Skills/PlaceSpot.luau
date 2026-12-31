--!strict

----------------------------------------------------------------------
-- PlaceSpot
----------------------------------------------------------------------
-- May a plant or a wall be put at this spot? The one rule for the marker its caster
-- sees and for the server's check of the spot they send, so the two cannot
-- disagree on anything but where the caster has got to since.
--
-- A spot is good when it is near enough, on a floor about level with the
-- caster's own or below it, with room for its middle, and could be reached by
-- hand over the top of cover: behind a cabinet is fine, in one or through a
-- room's wall is not. Rigs and letter blocks are never in the way. The ends of
-- a Stone Wall may run into cover: it is wide, and closing a gap is its use.
--
-- Pure: reads the world, writes nothing. Rays only, because an overlap test
-- by bounds would call the inside of a hollow arena shell full.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local groundUnder = require(ReplicatedStorage.Shared.Skills.groundUnder)

-- The floor is looked for this far down. A caster's root at the top of a jump
-- is 10 over it.
local PROBE_STUDS = 16
-- So that a spot already on the floor finds that floor.
local PROBE_LIFT_STUDS = 1
-- Above the caster's floor by no more than a step, or the top of a cabinet
-- would do for someone in mid-jump.
local MAX_STEP_UP_STUDS = 4
local MAX_DROP_STUDS = 12
-- Over the plant's tip and over an 8 stud cabinet, under a room's walls.
local OVERHEAD_STUDS = 9.5
-- Something this low on the spot is floor.
local CLUTTER_STUDS = 0.5
-- Round the middle: the plant's bulb, or the core a Charging Wall travels by.
local CLEAR_RADIUS_STUDS = 2.5
local CLEAR_HEIGHT_STUDS = 3
local CLEAR_RAYS = 8

local PlaceSpot = {}

-- The floor to stand on at `point`, or nil and why not. `reachStuds` is how
-- far along the floor the spot may be from the caster.
function PlaceSpot.find(source: Model, point: Vector3, reachStuds: number): (Vector3?, string?)
	local root = CharacterRefs.rootOf(source)
	if not root then
		return nil, SkillConstants.DEAD_CASTER_REFUSAL_REASON
	end
	local offset = point - root.Position
	if Vector3.new(offset.X, 0, offset.Z).Magnitude > reachStuds then
		return nil, SkillConstants.OUT_OF_RANGE_REFUSAL_REASON
	end

	local rigs = Hittables.collect(Players:GetPlayers(), Hittables.arenaOfSource(source))
	local start = point + Vector3.yAxis * PROBE_LIFT_STUDS
	local floor = groundUnder(start, rigs, PROBE_STUDS)
	local ownFloor = groundUnder(root.Position, rigs, PROBE_STUDS)
	local climb = floor.Y - ownFloor.Y
	-- groundUnder answers with `start` itself when there is no floor.
	if floor == start or climb > MAX_STEP_UP_STUDS or climb < -MAX_DROP_STUDS then
		return nil, SkillConstants.NO_ROOM_REFUSAL_REASON
	end

	local ignore: { Instance } = CollectionService:GetTagged(LetterBlocks.TAG)
	table.insert(ignore, source)
	for _, h in rigs do
		table.insert(ignore, h.model)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	params.RespectCanCollide = true
	local function clear(from: Vector3, to: Vector3): boolean
		return workspace:Raycast(from, to - from, params) == nil
	end

	-- Up from the caster, across over the cover, and down.
	local overheadY = math.max(floor.Y, ownFloor.Y) + OVERHEAD_STUDS
	local overCaster = Vector3.new(root.Position.X, overheadY, root.Position.Z)
	local overSpot = Vector3.new(floor.X, overheadY, floor.Z)
	local middle = floor + Vector3.yAxis * CLEAR_HEIGHT_STUDS
	local hasRoom = clear(root.Position, overCaster)
		and clear(overCaster, overSpot)
		and clear(overSpot, floor + Vector3.yAxis * CLUTTER_STUDS)
	for index = 1, CLEAR_RAYS do
		if not hasRoom then
			break
		end
		local angle = 2 * math.pi * index / CLEAR_RAYS
		hasRoom = clear(middle, middle + Vector3.new(math.cos(angle), 0, math.sin(angle)) * CLEAR_RADIUS_STUDS)
	end
	if not hasRoom then
		return nil, SkillConstants.NO_ROOM_REFUSAL_REASON
	end
	return floor, nil
end

return PlaceSpot
