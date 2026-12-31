--!strict

----------------------------------------------------------------------
-- BotMovement
----------------------------------------------------------------------
-- Where the duel bot walks: a distance band from the human with strafe arcs,
-- goals kept inside its half of the arena and clear of cover, and a waypoint
-- detour when it makes no progress. Plain `Humanoid:MoveTo`; the sole caller
-- of it for the rig. Positions are offsets from the arena's frame.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local C = require(script.Parent.BotDuelConstants)

local log = Logger.new("BotMovement")

export type Mover = { humanoid: Humanoid, root: BasePart }
-- Ground it does not walk onto of its own accord.
export type Circle = { centre: Vector3, radius: number }

local BotMovement = {}
BotMovement.__index = BotMovement

export type BotMovement = typeof(setmetatable(
	{} :: {
		_frame: CFrame,
		_rng: Random,
		_side: number,
		_flipAt: number,
		_nextGoalAt: number,
		_movedTo: Vector3?,
		_movedAt: number,
		_progressFrom: Vector3?,
		_progressAt: number,
		_detour: Vector3?,
		_detourUntil: number,
		_avoid: { Circle },
	},
	BotMovement
))

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function BotMovement.new(frame: CFrame, rng: Random): BotMovement
	return setmetatable({
		_frame = frame,
		_rng = rng,
		_side = 1,
		_flipAt = 0,
		_nextGoalAt = 0,
		_movedTo = nil :: Vector3?,
		_movedAt = 0,
		_progressFrom = nil :: Vector3?,
		_progressAt = 0,
		_detour = nil :: Vector3?,
		_detourUntil = 0,
		_avoid = {},
	}, BotMovement)
end

-- The circles to walk round from now on. Leaving one it stands in is
-- `sidestep`'s, which looks only at the others.
function BotMovement.avoid(self: BotMovement, circles: { Circle })
	self._avoid = circles
end

-- Does the straight walk pass through a circle to avoid? `leaving` leaves out
-- those it already stands in.
function BotMovement._crosses(self: BotMovement, from: Vector3, to: Vector3, leaving: boolean?): boolean
	local walk = flat(to - from)
	for _, circle in self._avoid do
		local toCentre = flat(circle.centre - from)
		if leaving and toCentre.Magnitude < circle.radius + C.CLOUD_CLEARANCE_STUDS then
			continue
		end
		local along = if walk.Magnitude > 0
			then math.clamp(toCentre:Dot(walk) / walk:Dot(walk), 0, 1)
			else 0
		if (toCentre - walk * along).Magnitude < circle.radius + C.CLOUD_CLEARANCE_STUDS then
			return true
		end
	end
	return false
end

-- `position` pulled inside the bot's ground, at the same height.
function BotMovement.clamp(self: BotMovement, position: Vector3): Vector3
	local offset = self._frame:PointToObjectSpace(position)
	return self._frame:PointToWorldSpace(Vector3.new(
		math.clamp(offset.X, C.GOAL_MIN_X, C.GOAL_MAX_X),
		offset.Y,
		math.clamp(offset.Z, -C.GOAL_MAX_Z, C.GOAL_MAX_Z)
	))
end

-- Can a body walk straight from `from` to `to`: nothing solid at the goal
-- or in a body-width sweep on the way.
function BotMovement.isClear(from: Vector3, to: Vector3, ignore: { Instance }): boolean
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = ignore
	overlap.RespectCanCollide = true
	if #workspace:GetPartBoundsInRadius(to, C.BODY_RADIUS_STUDS, overlap) > 0 then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	return workspace:Spherecast(from, C.BODY_RADIUS_STUDS, to - from, params) == nil
end

-- The clear waypoint scoring lowest, other than one underfoot.
function BotMovement._waypoint(
	self: BotMovement,
	from: Vector3,
	score: (point: Vector3) -> number,
	ignore: { Instance }
): Vector3?
	local best: Vector3? = nil
	local bestScore = math.huge
	local height = self._frame:PointToObjectSpace(from).Y
	for _, offset in C.WAYPOINTS do
		local point = self._frame:PointToWorldSpace(Vector3.new(offset.X, height, offset.Z))
		local value = score(point)
		if value < bestScore and (point - from).Magnitude > C.WAYPOINT_MIN_STUDS
			and BotMovement.isClear(from, point, ignore) and not self:_crosses(from, point) then
			best, bestScore = point, value
		end
	end
	return best
end

-- Head for `point` and hold to it, rather than re-picking every goal.
function BotMovement._takeDetour(self: BotMovement, point: Vector3?, now: number)
	self._detour = point
	self._detourUntil = now + C.DETOUR_MAX_SEC
end

-- The next step of the arc, or false for a way round when cover blocks both
-- sides.
function BotMovement._pick(
	self: BotMovement,
	from: Vector3,
	threat: Vector3,
	ignore: { Instance }
): (Vector3?, boolean)
	local toThreat = flat(threat - from)
	local distance = toThreat.Magnitude
	local ahead = if distance > 0 then toThreat.Unit else -self._frame.RightVector
	local radial = if distance > C.BAND_MAX_STUDS then ahead
		elseif distance < C.BAND_MIN_STUDS then -ahead
		else Vector3.zero

	for _, side in { self._side, -self._side } do
		local tangent = ahead:Cross(Vector3.yAxis) * side
		local heading = if radial == Vector3.zero then tangent else radial + tangent * C.BAND_STRAFE_SHARE
		local goal = self:clamp(from + heading.Unit * C.GOAL_STEP_STUDS)
		-- A goal the clamp folded back onto the bot is no goal.
		if (goal - from).Magnitude > C.GOAL_REACHED_STUDS and BotMovement.isClear(from, goal, ignore)
			and not self:_crosses(from, goal) then
			self._side = side
			return goal, true
		end
	end
	-- Round the cover, to whatever best holds the distance band.
	local wanted = (C.BAND_MIN_STUDS + C.BAND_MAX_STUDS) / 2
	return self:_waypoint(from, function(point: Vector3): number
		return math.abs(flat(threat - point).Magnitude - wanted)
	end, ignore), false
end

function BotMovement._moveTo(self: BotMovement, mover: Mover, goal: Vector3, now: number)
	local moved = self._movedTo
	if not moved or (moved - goal).Magnitude > C.GOAL_CHANGE_STUDS or now - self._movedAt >= C.MOVE_REISSUE_SEC then
		mover.humanoid:MoveTo(goal)
		self._movedTo = goal
		self._movedAt = now
	end
end

-- A walk over the waypoints to the reachable one `score` likes best, as the
-- points to pass through. Nil when no waypoint is reachable.
function BotMovement.route(
	self: BotMovement,
	from: Vector3,
	score: (point: Vector3, walked: number) -> number,
	ignore: { Instance }
): { Vector3 }?
	local height = self._frame:PointToObjectSpace(from).Y
	local points: { Vector3 } = {}
	for _, offset in C.WAYPOINTS do
		table.insert(points, self._frame:PointToWorldSpace(Vector3.new(offset.X, height, offset.Z)))
	end

	-- Shortest walk to each waypoint (Dijkstra; there are a few dozen).
	local walked: { [number]: number } = {}
	local previous: { [number]: number } = {}
	local done: { [number]: boolean } = {}
	for index, point in points do
		if BotMovement.isClear(from, point, ignore) then
			walked[index] = (point - from).Magnitude
		end
	end
	local best: number? = nil
	local bestScore = math.huge
	while true do
		local current: number? = nil
		for index, length in walked do
			if not done[index] and (current == nil or length < walked[current :: number]) then
				current = index
			end
		end
		if not current then
			break
		end
		done[current] = true
		local value = score(points[current], walked[current])
		if value < bestScore then
			best, bestScore = current, value
		end
		for index, point in points do
			local link = (point - points[current]).Magnitude
			local length = walked[current] + link
			if not done[index] and link <= C.WAYPOINT_LINK_STUDS and (walked[index] == nil or length < walked[index])
				and BotMovement.isClear(points[current], point, ignore) then
				walked[index] = length
				previous[index] = current
			end
		end
	end

	if not best then
		return nil
	end
	local route: { Vector3 } = {}
	local at: number? = best
	while at do
		table.insert(route, 1, points[at])
		at = previous[at]
	end
	return route
end

-- Walk `route`, consuming it. "arrived" once it is empty, "stuck" when the
-- body stops making progress.
function BotMovement.follow(self: BotMovement, mover: Mover, route: { Vector3 }, now: number): string
	local from = mover.root.Position
	while route[1] and flat(route[1] - from).Magnitude <= C.GOAL_REACHED_STUDS do
		table.remove(route, 1)
	end
	if not route[1] then
		self:stop(mover)
		return "arrived"
	end

	local progressFrom = self._progressFrom
	if not progressFrom then
		self._progressFrom, self._progressAt = from, now
	elseif now - self._progressAt >= C.STUCK_WINDOW_SEC then
		self._progressFrom, self._progressAt = from, now
		if flat(from - progressFrom).Magnitude < C.STUCK_PROGRESS_STUDS then
			return "stuck"
		end
	end
	self:_moveTo(mover, route[1], now)
	return "moving"
end

-- Flip the strafe direction now: the dodge.
function BotMovement.dodge(self: BotMovement, now: number)
	self._side = -self._side
	self._flipAt = now + self._rng:NextNumber(C.STRAFE_FLIP_MIN_SEC, C.STRAFE_FLIP_MAX_SEC)
	self._nextGoalAt = now
end

-- Make for a point `offset` away, or `other` when something is in the way: a
-- solid part, or a circle to avoid that it is not in yet. `update` walks it.
-- With two different ways out and a circle over both it takes one anyway, since
-- what it is dodging hurts more. False when neither is clear.
function BotMovement.sidestep(
	self: BotMovement,
	from: Vector3,
	offset: Vector3,
	other: Vector3,
	ignore: { Instance },
	now: number
): boolean
	local throughCircle: Vector3? = nil
	for _, step in { offset, other } do
		local goal = self:clamp(from + step)
		-- A goal the clamp pulled back would leave it in the lane.
		if (goal - (from + step)).Magnitude <= C.GOAL_CHANGE_STUDS and BotMovement.isClear(from, goal, ignore) then
			if not self:_crosses(from, goal, true) then
				self:_takeDetour(goal, now)
				self._nextGoalAt = now
				return true
			end
			throughCircle = throughCircle or goal
		end
	end
	if throughCircle and offset ~= other then
		self:_takeDetour(throughCircle, now)
		self._nextGoalAt = now
		return true
	end
	return false
end

function BotMovement.update(self: BotMovement, mover: Mover, threat: Vector3, ignore: { Instance }, now: number)
	if now < self._nextGoalAt then
		return
	end
	self._nextGoalAt = now + C.GOAL_INTERVAL_SEC
	if now >= self._flipAt then
		self:dodge(now)
		self._nextGoalAt = now + C.GOAL_INTERVAL_SEC
	end

	local from = mover.root.Position
	local progressFrom = self._progressFrom
	if not progressFrom then
		self._progressFrom, self._progressAt = from, now
	elseif now - self._progressAt >= C.STUCK_WINDOW_SEC then
		local goal = self._movedTo
		if goal and flat(goal - from).Magnitude > C.GOAL_REACHED_STUDS
			and flat(from - progressFrom).Magnitude < C.STUCK_PROGRESS_STUDS then
			self:_takeDetour(self:_waypoint(from, function(point: Vector3): number
				return (point - from).Magnitude
			end, ignore), now)
			log:infoThrottled("stuck", C.DETOUR_MAX_SEC, "no progress — making for a waypoint")
		end
		self._progressFrom, self._progressAt = from, now
	end

	local detour = self._detour
	if detour then
		if now < self._detourUntil and flat(detour - from).Magnitude > C.GOAL_REACHED_STUDS then
			self:_moveTo(mover, detour, now)
			return
		end
		self._detour = nil
	end

	local goal, onArc = self:_pick(from, threat, ignore)
	if goal then
		if not onArc then
			self:_takeDetour(goal, now)
		end
		self:_moveTo(mover, goal, now)
	elseif #self._avoid > 0 then
		-- Hemmed in: wait for a cloud to go.
		self:stop(mover)
	end
end

-- Walk straight to `point` and stand there, to within `near` studs. False when
-- something is in the way.
function BotMovement.goBeside(
	self: BotMovement,
	mover: Mover,
	point: Vector3,
	near: number,
	ignore: { Instance },
	now: number
): boolean
	local from = mover.root.Position
	local offset = flat(point - from)
	if offset.Magnitude <= near then
		self:stop(mover)
		return true
	end
	if not BotMovement.isClear(from, from + offset, ignore) or self:_crosses(from, from + offset) then
		return false
	end
	self:_moveTo(mover, from + offset, now)
	return true
end

-- Stand where it is. Safe to call every tick.
function BotMovement.stop(self: BotMovement, mover: Mover)
	self._detour = nil
	self._progressFrom = nil
	if self._movedTo then
		mover.humanoid:MoveTo(mover.root.Position)
		self._movedTo = nil
	end
end

return BotMovement
