--!strict
--[[
	SeeThrough
	Fades level geometry that stands between the camera and the player, on this
	client only, through LocalTransparencyModifier.

	The visible level is art with CanQuery off, which raycasts and part queries
	cannot see, so this module keeps its own XZ grid of the anchored parts under
	the level roots and tests the camera-focus segment against their boxes.
	A part's box is cached when it is indexed: level parts are taken as static.

	A modifier that other code holds is left alone: a part is faded only from 0,
	and is let go if something else writes it while faded.

	The owner calls update() once per render frame.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local C = require(script.Parent.SeeThroughConstants)

local log = Logger.new("SeeThrough")

type Entry = {
	part: BasePart,
	root: Instance,
	cframe: CFrame,
	halfSize: Vector3,
	min: Vector3,
	max: Vector3,
	large: boolean,
	-- Wide and low: floor, once its top is below the focus.
	slab: boolean,
	-- The last query that tested it: a part sits in several cells.
	stamp: number,
}

type Fade = {
	alpha: number,
	hold: number,
	-- The modifier last written to the part and its decals.
	written: number,
	decals: { Decal },
}

type Grid = {
	cells: { [number]: { Entry } },
	large: { Entry },
}

type Fields = {
	_enabled: boolean,
	_grid: Grid,
	_entries: { [BasePart]: Entry },
	_fades: { [BasePart]: Fade },
	-- Instances waiting to be indexed, in slots _queueHead.._queueTail. Both
	-- ends are tracked: `#` is not reliable once the front is cleared.
	_queue: { [number]: Instance },
	_queueHead: number,
	_queueTail: number,
	_rootConnections: { [Instance]: { RBXScriptConnection } },
	_connections: { RBXScriptConnection },
	_queryTimer: number,
	_queryId: number,
	-- Reused by every query.
	_targets: { Vector3 },
}

local SeeThrough = {}
SeeThrough.__index = SeeThrough

export type SeeThrough = typeof(setmetatable({} :: Fields, SeeThrough))

-- Geometry ------------------------------------------------------------------

-- The span of the segment (as fractions of it) inside one axis' slab, narrowed
-- from [enter, exit]. An empty span comes back with enter > exit.
local function clipAxis(origin: number, delta: number, half: number, enter: number, exit: number): (number, number)
	if delta == 0 then
		if math.abs(origin) > half then
			return 1, 0
		end
		return enter, exit
	end
	local near = (-half - origin) / delta
	local far = (half - origin) / delta
	if near > far then
		near, far = far, near
	end
	return math.max(enter, near), math.min(exit, far)
end

-- True when the segment touches the box grown by `inflate` on every side,
-- including when it starts or ends inside it.
local function segmentHitsBox(
	from: Vector3,
	to: Vector3,
	boxCFrame: CFrame,
	halfSize: Vector3,
	inflate: number
): boolean
	local origin = boxCFrame:PointToObjectSpace(from)
	local delta = boxCFrame:PointToObjectSpace(to) - origin
	local enter, exit = clipAxis(origin.X, delta.X, halfSize.X + inflate, 0, 1)
	if enter > exit then
		return false
	end
	enter, exit = clipAxis(origin.Y, delta.Y, halfSize.Y + inflate, enter, exit)
	if enter > exit then
		return false
	end
	enter, exit = clipAxis(origin.Z, delta.Z, halfSize.Z + inflate, enter, exit)
	return enter <= exit
end

SeeThrough.segmentHitsBox = segmentHitsBox

-- Grid ----------------------------------------------------------------------

local function cellRange(min: Vector3, max: Vector3): (number, number, number, number)
	local size = C.CELL_SIZE_STUDS
	return math.floor(min.X / size), math.floor(max.X / size), math.floor(min.Z / size), math.floor(max.Z / size)
end

local function gridInsert(grid: Grid, entry: Entry)
	local x0, x1, z0, z1 = cellRange(entry.min, entry.max)
	entry.large = (x1 - x0 + 1) * (z1 - z0 + 1) > C.MAX_CELLS_PER_PART
	if entry.large then
		table.insert(grid.large, entry)
		return
	end
	for x = x0, x1 do
		for z = z0, z1 do
			local key = x * C.CELL_KEY_STRIDE + z
			local cell = grid.cells[key]
			if cell then
				table.insert(cell, entry)
			else
				grid.cells[key] = { entry }
			end
		end
	end
end

local function swapRemove(list: { Entry }, entry: Entry)
	local index = table.find(list, entry)
	if index then
		list[index] = list[#list]
		list[#list] = nil
	end
end

local function gridRemove(grid: Grid, entry: Entry)
	if entry.large then
		swapRemove(grid.large, entry)
		return
	end
	local x0, x1, z0, z1 = cellRange(entry.min, entry.max)
	for x = x0, x1 do
		for z = z0, z1 do
			local key = x * C.CELL_KEY_STRIDE + z
			local cell = grid.cells[key]
			if cell then
				swapRemove(cell, entry)
				if #cell == 0 then
					grid.cells[key] = nil
				end
			end
		end
	end
end

-- Half-size of the world-axis box around a rotated one.
local function worldExtent(cframe: CFrame, half: Vector3): Vector3
	return cframe.RightVector:Abs() * half.X + cframe.UpVector:Abs() * half.Y + cframe.LookVector:Abs() * half.Z
end

local function isSlab(extent: Vector3): boolean
	local width = math.min(extent.X, extent.Z)
	return width * 2 >= C.SLAB_MIN_WIDTH_STUDS and width >= extent.Y * C.SLAB_WIDTH_TO_HEIGHT
end

-- Floors never fade. `top` is the height of the part's highest point.
local function isFloor(top: number, slab: boolean, focusY: number): boolean
	return top <= focusY - C.FLOOR_BELOW_FOCUS_STUDS or (slab and top <= focusY)
end

local function makeEntry(part: BasePart, root: Instance): Entry
	local cframe = part.CFrame
	local half = part.Size / 2
	local extent = worldExtent(cframe, half)
	return {
		part = part,
		root = root,
		cframe = cframe,
		halfSize = half,
		min = cframe.Position - extent,
		max = cframe.Position + extent,
		large = false,
		slab = isSlab(extent),
		stamp = 0,
	}
end

-- Which parts count --------------------------------------------------------

local function isExcludedModel(instance: Instance): boolean
	return CollectionService:HasTag(instance, LetterBlocks.TAG)
		or CollectionService:HasTag(instance, SkillConstants.BOSS_TAG)
		or (instance:IsA("Model") and instance:FindFirstChildOfClass("Humanoid") ~= nil)
end

-- The level root `part` is under, or nil when it is under none or belongs to a
-- letter block, the boss or a character.
local function levelRootOf(part: BasePart): Instance?
	local current: Instance = part
	while true do
		if isExcludedModel(current) then
			return nil
		end
		local parent = current.Parent
		if parent == nil then
			return nil
		end
		if parent == Workspace then
			return if C.LEVEL_ROOT_NAMES[current.Name] then current else nil
		end
		current = parent
	end
end

-- Fading --------------------------------------------------------------------

local function isOurs(modifier: number, written: number): boolean
	return math.abs(modifier - written) <= C.MODIFIER_EPSILON
end

local function writeFade(part: BasePart, fade: Fade, modifier: number)
	part.LocalTransparencyModifier = modifier
	for _, decal in fade.decals do
		if isOurs(decal.LocalTransparencyModifier, fade.written) then
			decal.LocalTransparencyModifier = modifier
		end
	end
	fade.written = modifier
end

-- Puts back 0 on everything that still holds what was written here.
local function restore(part: BasePart, fade: Fade)
	if isOurs(part.LocalTransparencyModifier, fade.written) then
		part.LocalTransparencyModifier = 0
	end
	for _, decal in fade.decals do
		if isOurs(decal.LocalTransparencyModifier, fade.written) then
			decal.LocalTransparencyModifier = 0
		end
	end
end

function SeeThrough._markOccluder(self: SeeThrough, part: BasePart)
	local fade = self._fades[part]
	if fade then
		fade.hold = C.HOLD_SEC
		return
	end
	if part.LocalTransparencyModifier ~= 0 then
		return
	end
	local decals: { Decal } = {}
	for _, child in part:GetChildren() do
		if child:IsA("Decal") and child.LocalTransparencyModifier == 0 then
			table.insert(decals, child)
		end
	end
	self._fades[part] = { alpha = 0, hold = C.HOLD_SEC, written = 0, decals = decals }
end

function SeeThrough._stepFades(self: SeeThrough, dt: number)
	for part, fade in self._fades do
		if not part:IsDescendantOf(Workspace) or not isOurs(part.LocalTransparencyModifier, fade.written) then
			-- It was destroyed or streamed out (a crossed part has no index to
			-- say so), or someone else took it over.
			restore(part, fade)
			self._fades[part] = nil
			continue
		end
		if fade.hold > 0 then
			fade.hold -= dt
			fade.alpha = math.min(1, fade.alpha + dt / C.FADE_IN_SEC)
		else
			fade.alpha = math.max(0, fade.alpha - dt / C.FADE_OUT_SEC)
		end
		if fade.alpha <= 0 then
			restore(part, fade)
			self._fades[part] = nil
		else
			local modifier = fade.alpha * C.FADED_MODIFIER
			if modifier ~= fade.written then
				writeFade(part, fade, modifier)
			end
		end
	end
end

-- Query ---------------------------------------------------------------------

-- Marks what stands between `from` and any of `targets`; low..high is the box
-- around all of those lines.
function SeeThrough._testList(
	self: SeeThrough,
	list: { Entry },
	from: Vector3,
	targets: { Vector3 },
	low: Vector3,
	high: Vector3,
	focusY: number
)
	local radius = C.SEGMENT_RADIUS_STUDS
	local queryId = self._queryId
	for _, entry in list do
		if entry.stamp == queryId then
			continue
		end
		entry.stamp = queryId
		local min, max = entry.min, entry.max
		if
			isFloor(max.Y, entry.slab, focusY)
			or min.X - radius > high.X
			or max.X + radius < low.X
			or min.Y - radius > high.Y
			or max.Y + radius < low.Y
			or min.Z - radius > high.Z
			or max.Z + radius < low.Z
		then
			continue
		end
		local cframe, halfSize = entry.cframe, entry.halfSize
		local hit = false
		for _, target in targets do
			if segmentHitsBox(from, target, cframe, halfSize, radius) then
				hit = true
				break
			end
		end
		if not hit then
			continue
		end
		-- Read now, not at indexing: walls break, reveal and come back.
		local part = entry.part
		if part.Anchored and part.Transparency < C.MAX_VISIBLE_TRANSPARENCY then
			self:_markOccluder(part)
		end
	end
end

function SeeThrough._testLines(self: SeeThrough, from: Vector3, targets: { Vector3 }, focusY: number)
	local low, high = from, from
	for _, target in targets do
		low = low:Min(target)
		high = high:Max(target)
	end
	self._queryId += 1
	local margin = Vector3.one * C.SEGMENT_RADIUS_STUDS
	local x0, x1, z0, z1 = cellRange(low - margin, high + margin)
	for x = x0, x1 do
		for z = z0, z1 do
			local cell = self._grid.cells[x * C.CELL_KEY_STRIDE + z]
			if cell then
				self:_testList(cell, from, targets, low, high, focusY)
			end
		end
	end
	self:_testList(self._grid.large, from, targets, low, high, focusY)
end

function SeeThrough._query(self: SeeThrough, cameraPosition: Vector3, focusPosition: Vector3, lookDepth: number)
	local toFocus = focusPosition - cameraPosition
	local length = toFocus.Magnitude
	local reach = length - C.FOCUS_CLEARANCE_STUDS
	local targets = self._targets
	table.clear(targets)
	targets[1] = if reach > 0 then cameraPosition + toFocus * (reach / length) else cameraPosition
	self:_testLines(cameraPosition, targets, focusPosition.Y)

	-- Never up to the player: what stands beside them is not in the way.
	local depth = math.min(lookDepth + C.VIEW_PAST_WALL_STUDS, reach)
	if lookDepth <= 0 or depth <= 0 then
		return
	end
	table.clear(targets)
	local view = CFrame.lookAt(cameraPosition, focusPosition)
	for _, right in C.VIEW_RAY_RIGHT do
		for _, up in C.VIEW_RAY_UP do
			table.insert(targets, view * (Vector3.new(right, up, -1) * depth))
		end
	end
	self:_testLines(cameraPosition, targets, focusPosition.Y)
end

-- The colliders the camera sweep is looking through. They need no index entry
-- and no segment test, and their geometry is read live: some are player-made.
function SeeThrough._markCrossed(self: SeeThrough, crossed: { BasePart }, focusPosition: Vector3)
	for _, part in crossed do
		local extent = worldExtent(part.CFrame, part.Size / 2)
		if
			part.Transparency < C.MAX_VISIBLE_TRANSPARENCY
			and part:IsDescendantOf(Workspace)
			and not isFloor(part.Position.Y + extent.Y, isSlab(extent), focusPosition.Y)
		then
			self:_markOccluder(part)
		end
	end
end

-- What others may ask -------------------------------------------------------

-- True once `part` is faded enough, by this module, to see what is behind it.
function SeeThrough.isFaded(self: SeeThrough, part: BasePart): boolean
	local fade = self._fades[part]
	return fade ~= nil and fade.alpha >= C.CLEAR_ALPHA
end

function SeeThrough._listHides(self: SeeThrough, list: { Entry }, from: Vector3, to: Vector3): boolean
	for _, entry in list do
		local part = entry.part
		if
			segmentHitsBox(from, to, entry.cframe, entry.halfSize, 0)
			and part.Transparency < C.CLEAR_TRANSPARENCY
			and not self:isFaded(part)
		then
			return true
		end
	end
	return false
end

-- True when solid-looking level art stands on the line. Raycasts cannot tell:
-- the art has CanQuery off.
function SeeThrough.isHidden(self: SeeThrough, from: Vector3, to: Vector3): boolean
	local x0, x1, z0, z1 = cellRange(from:Min(to), from:Max(to))
	for x = x0, x1 do
		for z = z0, z1 do
			local cell = self._grid.cells[x * C.CELL_KEY_STRIDE + z]
			if cell and self:_listHides(cell, from, to) then
				return true
			end
		end
	end
	return self:_listHides(self._grid.large, from, to)
end

-- Index ---------------------------------------------------------------------

function SeeThrough._unindex(self: SeeThrough, instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local entry = self._entries[instance]
	if not entry then
		return
	end
	gridRemove(self._grid, entry)
	self._entries[instance] = nil
	local fade = self._fades[instance]
	if fade then
		restore(instance, fade)
		self._fades[instance] = nil
	end
end

function SeeThrough._enqueue(self: SeeThrough, instance: Instance)
	if instance:IsA("BasePart") then
		self._queueTail += 1
		self._queue[self._queueTail] = instance
	elseif instance:IsA("Humanoid") then
		-- A character that streamed in after some of its parts.
		local model = instance.Parent
		if model then
			for _, descendant in model:GetDescendants() do
				self:_unindex(descendant)
			end
		end
	end
end

function SeeThrough._processQueue(self: SeeThrough)
	local head = self._queueHead
	local last = math.min(self._queueTail, head + C.INDEX_BUDGET_PER_FRAME - 1)
	for i = head, last do
		local part = self._queue[i] :: BasePart
		-- Slots are cleared as they go, so the queue holds no dead parts.
		self._queue[i] = nil
		if not self._entries[part] and part.Anchored then
			-- Checked now: it may have left since it was queued.
			local root = levelRootOf(part)
			if root then
				local entry = makeEntry(part, root)
				self._entries[part] = entry
				gridInsert(self._grid, entry)
			end
		end
	end
	if last >= self._queueTail then
		self._queueHead, self._queueTail = 1, 0
	else
		self._queueHead = last + 1
	end
end

function SeeThrough._watchRoot(self: SeeThrough, root: Instance)
	if not C.LEVEL_ROOT_NAMES[root.Name] or self._rootConnections[root] then
		return
	end
	self._rootConnections[root] = {
		root.DescendantAdded:Connect(function(descendant: Instance)
			self:_enqueue(descendant)
		end),
		root.DescendantRemoving:Connect(function(descendant: Instance)
			self:_unindex(descendant)
		end),
	}
	for _, descendant in root:GetDescendants() do
		self:_enqueue(descendant)
	end
	log:info("indexing " .. root:GetFullName())
end

function SeeThrough._unwatchRoot(self: SeeThrough, root: Instance)
	local connections = self._rootConnections[root]
	if not connections then
		return
	end
	for _, connection in connections do
		connection:Disconnect()
	end
	self._rootConnections[root] = nil
	for part, entry in self._entries do
		if entry.root == root then
			self:_unindex(part)
		end
	end
end

-- Lifecycle -----------------------------------------------------------------

function SeeThrough.new(): SeeThrough
	local fields: Fields = {
		_enabled = false,
		_grid = { cells = {}, large = {} },
		_entries = {},
		_fades = {},
		_queue = {},
		_queueHead = 1,
		_queueTail = 0,
		_rootConnections = {},
		_connections = {},
		_queryTimer = 0,
		_queryId = 0,
		_targets = {},
	}
	local self = setmetatable(fields, SeeThrough)
	self:enable()
	return self
end

local sharedInstance: SeeThrough? = nil

-- The one the camera runs. CameraController owns its lifecycle; others only
-- ask it questions.
function SeeThrough.get(): SeeThrough
	local existing = sharedInstance
	if existing then
		return existing
	end
	local made = SeeThrough.new()
	sharedInstance = made
	return made
end

-- `crossed` are parts the camera is known to be looking through this frame;
-- the caller reuses the table, so it is not kept. `lookDepth` is how far from
-- the camera the last of them starts; 0 when nothing is looked through.
function SeeThrough.update(
	self: SeeThrough,
	dt: number,
	cameraPosition: Vector3,
	focusPosition: Vector3,
	crossed: { BasePart },
	lookDepth: number
)
	if not self._enabled then
		return
	end
	self:_processQueue()
	self._queryTimer -= dt
	if self._queryTimer <= 0 then
		self._queryTimer = C.QUERY_INTERVAL_SEC
		self:_query(cameraPosition, focusPosition, lookDepth)
	end
	self:_markCrossed(crossed, focusPosition)
	self:_stepFades(dt)
end

function SeeThrough.enable(self: SeeThrough)
	if self._enabled then
		return
	end
	self._enabled = true
	table.insert(self._connections, Workspace.ChildAdded:Connect(function(child: Instance)
		self:_watchRoot(child)
	end))
	table.insert(self._connections, Workspace.ChildRemoved:Connect(function(child: Instance)
		self:_unwatchRoot(child)
	end))
	for _, child in Workspace:GetChildren() do
		self:_watchRoot(child)
	end
end

-- Reversible. The index goes too: without connections it would go stale, and
-- enable() rebuilds it.
function SeeThrough.disable(self: SeeThrough)
	if not self._enabled then
		return
	end
	self._enabled = false
	for _, connection in self._connections do
		connection:Disconnect()
	end
	table.clear(self._connections)
	for _, connections in self._rootConnections do
		for _, connection in connections do
			connection:Disconnect()
		end
	end
	table.clear(self._rootConnections)
	for part, fade in self._fades do
		restore(part, fade)
	end
	table.clear(self._fades)
	table.clear(self._entries)
	table.clear(self._grid.cells)
	table.clear(self._grid.large)
	table.clear(self._queue)
	self._queueHead, self._queueTail = 1, 0
	self._queryTimer = 0
end

function SeeThrough.destroy(self: SeeThrough)
	self:disable()
end

return SeeThrough
