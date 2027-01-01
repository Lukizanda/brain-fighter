--!strict

----------------------------------------------------------------------
-- CameraBoom
----------------------------------------------------------------------
-- How far behind the player the camera may sit.
--
-- Roblox's own occlusion only stops at parts that are visible AND collide.
-- Our levels are invisible colliders plus art that does not collide, so it
-- stopped at neither. This one asks only whether a part collides.
--
-- Three answers for what stands between the focus and the camera:
--   floor       never crossed, applied at once.
--   arena edge  (nothing to stand on under the camera) pulls the camera in,
--               down to COMFORT_DISTANCE; past that the camera stays and
--               looks through the wall.
--   cover       (the camera is still over ground) does not move the camera;
--               it is looked through. A block so big that the camera would
--               end inside it counts as an edge.
-- Characters and loose parts (debris) never count.
-- SeeThrough does the fading; `crossed` tells it which colliders are in the
-- way.
----------------------------------------------------------------------

local C = require(script.Parent.CameraConstants)

local CameraBoom = {}
CameraBoom.__index = CameraBoom

type Crossing = { part: BasePart, distance: number }

export type Sweep = {
	-- Where the camera should end up, given what is in the way.
	distance: number,
	-- Never go past this, not even while easing.
	floorLimit: number,
	-- Colliders between focus and the wanted position, nearest first.
	crossings: { Crossing },
}

export type CameraBoom = typeof(setmetatable(
	{} :: {
		_zoom: number?,
		_pull: number,
		_lastFocus: Vector3?,
		crossed: { BasePart },
		lookDepth: number,
	},
	CameraBoom
))

local function newParams(ignore: { Instance }): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	params.IgnoreWater = true
	return params
end

local function isFloor(normal: Vector3): boolean
	return normal.Y >= C.FLOOR_NORMAL_Y
end

-- What to look past, whole: a character (players, bots and NPCs walk through
-- the view all the time) or a loose part such as debris. Nil for the level.
local function passerBy(part: BasePart): Instance?
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if model:FindFirstChildOfClass("Humanoid") then
			return model
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return if part.Anchored then nil else part
end

local function hasGroundBelow(position: Vector3, ignore: { Instance }): boolean
	local params = newParams(ignore)
	for _ = 1, C.MAX_PIERCED do
		local hit = workspace:Raycast(position, Vector3.new(0, -C.GROUND_PROBE_DEPTH, 0), params)
		if not hit then
			return false
		end
		local passer = passerBy(hit.Instance :: BasePart)
		if not passer then
			return true
		end
		params:AddToFilter(passer)
	end
	return false
end

local function isInside(position: Vector3, part: BasePart): boolean
	local offset = part.CFrame:PointToObjectSpace(position):Abs()
	local half = part.Size / 2
	return offset.X < half.X and offset.Y < half.Y and offset.Z < half.Z
end

local function endsInside(position: Vector3, crossings: { Crossing }): boolean
	for _, crossing in crossings do
		if isInside(position, crossing.part) then
			return true
		end
	end
	return false
end

-- `back` is the unit vector from the focus towards the camera.
function CameraBoom.sweep(focus: Vector3, back: Vector3, wanted: number, ignore: { Instance }): Sweep
	local crossings: { Crossing } = {}
	local floorLimit = math.huge
	local reach = back * wanted

	-- A sphere cast does not report what the ball already touches where it
	-- starts: a wall at the player's back, the floor under a fallen player. A
	-- plain ray at each of those does.
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = ignore
	overlap.RespectCanCollide = true
	for _, part in workspace:GetPartBoundsInRadius(focus, C.PROBE_RADIUS, overlap) do
		if passerBy(part) then
			continue
		end
		local only = RaycastParams.new()
		only.FilterType = Enum.RaycastFilterType.Include
		only.FilterDescendantsInstances = { part }
		local hit = workspace:Raycast(focus, reach, only)
		if hit then
			local distance = math.max(hit.Distance - C.PROBE_RADIUS, 0)
			if isFloor(hit.Normal) then
				floorLimit = math.min(floorLimit, distance)
			else
				table.insert(crossings, { part = part, distance = distance })
			end
		end
	end

	local params = newParams(ignore)
	for _ = 1, C.MAX_PIERCED do
		local hit = workspace:Spherecast(focus, C.PROBE_RADIUS, reach, params)
		if not hit then
			break
		end
		local part = hit.Instance :: BasePart
		local passer = passerBy(part)
		if not passer then
			if isFloor(hit.Normal) then
				floorLimit = math.min(floorLimit, hit.Distance)
				break
			end
			table.insert(crossings, { part = part, distance = hit.Distance })
		end
		params:AddToFilter(passer or part)
	end

	local distance = math.min(wanted, floorLimit)
	local nearest = crossings[1]
	if nearest and nearest.distance < distance then
		local spot = focus + back * distance
		if endsInside(spot, crossings) or not hasGroundBelow(spot, ignore) then
			if back.Y < 0 then
				floorLimit = math.min(floorLimit, math.max(nearest.distance, C.EDGE_MAX_DROP / -back.Y))
			end
			distance = math.max(nearest.distance, math.min(distance, C.COMFORT_DISTANCE))
		end
	end
	floorLimit = math.max(floorLimit, C.MIN_DISTANCE)
	distance = math.min(math.max(distance, C.MIN_DISTANCE), floorLimit)

	return { distance = distance, floorLimit = floorLimit, crossings = crossings }
end

function CameraBoom.new(): CameraBoom
	return setmetatable({
		_zoom = nil,
		_pull = 0,
		_lastFocus = nil,
		crossed = {},
		lookDepth = 0,
	}, CameraBoom)
end

-- Next frame cuts to the right distance instead of easing to it.
function CameraBoom.reset(self: CameraBoom)
	self._zoom = nil
	self._pull = 0
	self._lastFocus = nil
	self.lookDepth = 0
	table.clear(self.crossed)
end

local function blend(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end

-- The distance for this frame. Afterwards `crossed` holds the colliders the
-- camera is looking through, and `lookDepth` how far from the camera the last
-- of them starts (0 when there are none).
function CameraBoom.update(
	self: CameraBoom,
	dt: number,
	focus: Vector3,
	back: Vector3,
	wanted: number,
	ignore: { Instance }
): number
	table.clear(self.crossed)
	self.lookDepth = 0

	local lastFocus = self._lastFocus
	local cut = lastFocus == nil or (focus - lastFocus).Magnitude > C.TELEPORT_DISTANCE
	self._lastFocus = focus

	local previousZoom = self._zoom
	local zoom = wanted
	if previousZoom and not cut then
		zoom = previousZoom + (wanted - previousZoom) * blend(C.ZOOM_RATE, dt)
	end
	self._zoom = zoom

	-- The eased zoom, not the wanted one: the way in from a wide shot still has
	-- to stay above the floor.
	if zoom <= C.FIRST_PERSON_DISTANCE then
		self._pull = 0
		return zoom
	end

	local sweep = CameraBoom.sweep(focus, back, zoom, ignore)

	-- What is eased is how much the level takes off the zoom, so the wheel
	-- keeps its own feel beside a wall.
	local pull = zoom - sweep.distance
	if not cut then
		local rate = if pull > self._pull then C.PULL_IN_RATE else C.EASE_OUT_RATE
		pull = self._pull + (pull - self._pull) * blend(rate, dt)
	end
	pull = math.max(pull, zoom - sweep.floorLimit)
	self._pull = pull

	local distance = math.max(zoom - pull, C.MIN_DISTANCE)
	for _, crossing in sweep.crossings do
		if crossing.distance < distance then
			table.insert(self.crossed, crossing.part)
			self.lookDepth = math.max(self.lookDepth, distance - crossing.distance)
		end
	end
	return distance
end

return CameraBoom
