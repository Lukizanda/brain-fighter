--!strict

----------------------------------------------------------------------
-- DashPath
----------------------------------------------------------------------
-- Which way a dash may push this frame. The dash's force has no limit, so
-- pushing into something solid tips the body over and the physics engine
-- throws it out, up to 64 studs high when measured (2027-01-01). So the push
-- never points into a wall: it slides along it, or stops.
----------------------------------------------------------------------

local DashPath = {}

-- What the cast sweeps, and how far above the root part its middle is. Its
-- bottom is 1.25 studs off the floor: a lower step passes under and is rolled
-- up, a higher one trips the roll, whose chest comes down that far.
local BODY_SIZE = Vector3.new(2, 3.75, 1)
local BODY_RISE_STUDS = 0.125
-- The cast starts this far behind: it cannot see what it already touches.
local BACK_STUDS = 1
-- The push turns with the swept body this far short of the wall, so the root
-- 2.25 short. The chest leans ahead of the root, and the engine throws the body
-- out if it enters a wall: 1.5 studs in the dash animation, 2.03 in the roll.
-- Measure again if either animation changes.
local WALL_GAP_STUDS = 1.75
-- A surface whose normal points up more than this is a ramp, not a wall.
local RAMP_NORMAL_Y = 0.5
-- Slower than this is stopped.
local MIN_SPEED = 0.1
-- Two walls make a corner: turn for the first, then for the second.
local MAX_TURNS = 2

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Sees what the character's root collides with. Something it has been let
-- through (a Flame Cloak's boss) is no wall.
function DashPath.paramsFor(character: Model, root: BasePart): RaycastParams
	local ignore: { Instance } = { character }
	for _, child in root:GetChildren() do
		if child:IsA("NoCollisionConstraint") and child.Part1 then
			table.insert(ignore, child.Part1)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.CollisionGroup = root.CollisionGroup
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

-- The flat direction out of the wall in the way, or nil.
local function wallAhead(position: Vector3, velocity: Vector3, dt: number, params: RaycastParams): Vector3?
	local direction = velocity.Unit
	local from = position + Vector3.yAxis * BODY_RISE_STUDS - direction * BACK_STUDS
	local reach = velocity.Magnitude * dt + WALL_GAP_STUDS + BACK_STUDS
	local hit = workspace:Blockcast(CFrame.lookAlong(from, direction), BODY_SIZE, direction * reach, params)
	if not hit or hit.Normal.Y > RAMP_NORMAL_Y then
		return nil
	end
	local out = flat(hit.Normal)
	return if out.Magnitude > 0 then out.Unit else nil
end

-- `velocity` is flat. What is left of it for the next `dt` seconds.
function DashPath.clear(position: Vector3, velocity: Vector3, dt: number, params: RaycastParams): Vector3
	local left = velocity
	for _ = 1, MAX_TURNS do
		if left.Magnitude < MIN_SPEED then
			return Vector3.zero
		end
		local out = wallAhead(position, left, dt, params)
		if not out then
			return left
		end
		left -= out * math.min(0, left:Dot(out))
	end
	if left.Magnitude < MIN_SPEED or wallAhead(position, left, dt, params) then
		return Vector3.zero
	end
	return left
end

return DashPath
