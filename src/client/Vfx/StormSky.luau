--!strict

----------------------------------------------------------------------
-- StormSky
----------------------------------------------------------------------
-- The parts of a drawn storm above the floor: the cloud, the wind under it, its
-- mist and the snow. Also the batch every moving storm piece is posed through,
-- which moves them together and hides what is close to the camera.
-- StormVfx is the only caller.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Skills.StormConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local VfxMesh = require(ReplicatedStorage.Shared.Vfx.VfxMesh)
local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)

local log = Logger.new("StormSky")

local TURN = math.pi * 2
-- A part cannot be smaller than this on any side.
local MIN_SIZE_STUDS = 0.05
-- Transparency is written in this many steps, so a still piece costs nothing.
local FADE_STEPS = 10
-- From the axis the wind ribbon winds round to the middle of its mesh, in the
-- mesh's own studs, and how far out its tip is there.
local WIND_MIDDLE = Vector3.new(1.2044, 4.25, 1.6268)
local WIND_MESH_REACH = 8.6
local FLAKE_SPIN_RAD_PER_SEC = 3
local FLAKE_TUMBLE_SHARE = 0.5
-- Alpha-blended, so the mist shows on a bright wall.
local MIST_TEMPLATE = "FireSmoke"
-- A puff's size at birth, as a share of its full size.
local MIST_BIRTH_SIZE = 0.6

export type Piece = {
	part: BasePart,
	-- The shape's own sides; a size is this, scaled.
	native: Vector3,
	-- False when its mesh has not loaded: it is not drawn.
	ready: boolean,
	hideStuds: number,
	clearStuds: number,
	-- What was last written, to skip repeats.
	size: Vector3,
	transparency: number,
}

export type Batch = {
	make: (shape: VfxMesh.Name, name: string, color: Color3, parent: Instance) -> Piece,
	-- Before the frame's `show` calls, with the camera's position.
	begin: (eye: Vector3?) -> (),
	show: (piece: Piece, cframe: CFrame, size: Vector3) -> (),
	hide: (piece: Piece) -> (),
	flush: () -> (),
}

export type Sky = {
	-- `since` counts from the landing, `age` from when the storm starts to act,
	-- `left` down to its end; `broken` runs 0 to 1 as it ends.
	step: (since: number, age: number, left: number, broken: number) -> (),
}

local StormSky = {}

local rng = Random.new()

local function within(range: NumberRange): number
	return rng:NextNumber(range.Min, range.Max)
end

function StormSky.newBatch(): Batch
	local parts: { BasePart } = {}
	local cframes: { CFrame } = {}
	local eye: Vector3? = nil

	local function setTransparency(piece: Piece, value: number)
		if piece.transparency ~= value then
			piece.transparency = value
			piece.part.Transparency = value
		end
	end

	return {
		make = function(shape: VfxMesh.Name, name: string, color: Color3, parent: Instance): Piece
			local template = VfxMesh.get(shape)
			local part: BasePart = if template then template:Clone() else Instance.new("Part")
			local native = part.Size
			part.Name = name
			part.Color = color
			part.Material = Enum.Material.SmoothPlastic
			part.Transparency = 1
			makeInert(part, true)
			part.Parent = parent
			return {
				part = part,
				native = native,
				ready = template ~= nil,
				hideStuds = C.CAMERA_HIDE_STUDS,
				clearStuds = C.CAMERA_CLEAR_STUDS,
				size = native,
				transparency = 1,
			}
		end,
		begin = function(at: Vector3?)
			eye = at
			table.clear(parts)
			table.clear(cframes)
		end,
		show = function(piece: Piece, cframe: CFrame, size: Vector3)
			if not piece.ready then
				return
			end
			local clear = 1
			if eye then
				-- From the nearest point of the piece, not its middle.
				local from = cframe:PointToObjectSpace(eye)
				local half = size / 2
				local distance = (from - from:Max(-half):Min(half)).Magnitude
				clear = math.clamp(
					(distance - piece.hideStuds) / (piece.clearStuds - piece.hideStuds),
					0,
					1
				)
			end
			local transparency = math.floor((1 - clear) * FADE_STEPS + 0.5) / FADE_STEPS
			if math.min(size.X, size.Y, size.Z) < MIN_SIZE_STUDS then
				transparency = 1
			end
			setTransparency(piece, transparency)
			if transparency >= 1 then
				return
			end
			if piece.size ~= size then
				piece.size = size
				piece.part.Size = size
			end
			table.insert(parts, piece.part)
			table.insert(cframes, cframe)
		end,
		hide = function(piece: Piece)
			setTransparency(piece, 1)
		end,
		flush = function()
			if #parts > 0 then
				workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
			end
		end,
	}
end

type Layer = {
	piece: Piece,
	size: Vector3,
	height: number,
	angle: number,
	turnsPerSec: number,
	delay: number,
	phase: number,
}

type Ribbon = {
	piece: Piece,
	scale: Vector3,
	height: number,
	angle: number,
	turnsPerSec: number,
}

-- A flake carried up round the wind.
type Flurry = {
	piece: Piece,
	size: number,
	angle: number,
	-- Where up the climb it is at age 0, 0 to 1.
	start: number,
	reach: number,
}

-- A flake drifting down among the fighters.
type Flake = {
	piece: Piece,
	size: number,
	orbit: number,
	phase: number,
	turnsPerSec: number,
	fallPerSec: number,
	fallOffset: number,
}

local function buildCloud(batch: Batch, folder: Folder, radius: number): { Layer }
	local layers: { Layer } = {}
	local turned = rng:NextNumber(0, TURN)
	for index, spec in C.CLOUD_LAYERS do
		local piece = batch.make("cloud", "StormCloud", spec.color, folder)
		piece.hideStuds = C.CLOUD_CAMERA_HIDE_STUDS
		piece.clearStuds = C.CLOUD_CAMERA_CLEAR_STUDS
		local across = radius * 2 * spec.widthShare / piece.native.X
		table.insert(layers, {
			piece = piece,
			size = Vector3.new(piece.native.X * across, spec.tallStuds, piece.native.Z * across),
			height = spec.heightStuds,
			angle = turned + math.rad(spec.turnDeg),
			turnsPerSec = spec.turnsPerSec,
			delay = spec.delaySec,
			phase = index,
		})
	end
	return layers
end

local function buildWind(batch: Batch, folder: Folder, radius: number, reduced: boolean): { Ribbon }
	local ribbons: { Ribbon } = {}
	local count = if reduced then C.WIND_REDUCED_COUNT else C.WIND_COUNT
	for index = 1, count do
		local color = C.WIND_COLORS[(index - 1) % #C.WIND_COLORS + 1]
		local piece = batch.make("wind", "StormWind", color, folder)
		local across = radius * within(C.WIND_REACH_SHARE) / WIND_MESH_REACH
		table.insert(ribbons, {
			piece = piece,
			scale = Vector3.new(across, within(C.WIND_TALL_STUDS) / piece.native.Y, across),
			height = C.WIND_FOOT_STUDS + within(C.WIND_LIFT_STUDS),
			angle = TURN * index / count + rng:NextNumber(-C.WIND_ANGLE_JITTER_RAD, C.WIND_ANGLE_JITTER_RAD),
			turnsPerSec = within(C.WIND_TURNS_PER_SEC),
		})
	end
	return ribbons
end

local function buildFlurry(batch: Batch, folder: Folder, reduced: boolean): { Flurry }
	local flurry: { Flurry } = {}
	local count = if reduced then C.FLURRY_REDUCED_COUNT else C.FLURRY_COUNT
	for index = 1, count do
		table.insert(flurry, {
			piece = batch.make("snowflake", "StormFlurry", C.SNOW_COLOR, folder),
			size = within(C.FLURRY_SIZE),
			angle = rng:NextNumber(0, TURN),
			start = index / count,
			reach = within(C.FLURRY_REACH_JITTER),
		})
	end
	return flurry
end

local function buildScatter(batch: Batch, folder: Folder, reduced: boolean): { Flake }
	local flakes: { Flake } = {}
	for _ = 1, if reduced then C.SCATTER_REDUCED_COUNT else C.SCATTER_COUNT do
		table.insert(flakes, {
			piece = batch.make("snowflake", "StormFlake", C.SNOW_COLOR, folder),
			size = within(C.SCATTER_SIZE),
			orbit = within(C.SCATTER_ORBIT_SHARE),
			phase = rng:NextNumber() * TURN,
			turnsPerSec = within(C.SCATTER_TURNS_PER_SEC),
			fallPerSec = within(C.SCATTER_FALL_STUDS_PER_SEC),
			fallOffset = rng:NextNumber() * C.SCATTER_CEILING_STUDS,
		})
	end
	return flakes
end

-- A flake `across` studs wide.
local function flakeSize(piece: Piece, across: number): Vector3
	return piece.native * (across / piece.native.X)
end

local function buildMist(folder: Folder, centre: Vector3, reduced: boolean): { ParticleEmitter }
	local mist: { ParticleEmitter } = {}
	local templates = ReplicatedStorage:FindFirstChild("VfxTemplates")
	local template = templates and templates:FindFirstChild(MIST_TEMPLATE)
	if not template or not template:IsA("ParticleEmitter") then
		log:warn(string.format("template %q missing: a storm without its mist", MIST_TEMPLATE))
		return mist
	end
	for _, band in C.MIST_BANDS do
		local part = Instance.new("Part")
		part.Name = "StormMist"
		part.Transparency = 1
		part.Size = Vector3.new(band.radiusStuds * 2, band.heightStuds, band.radiusStuds * 2)
		part.Position = centre + Vector3.yAxis * (band.bottomStuds + band.heightStuds / 2)
		makeInert(part, true)
		part.Parent = folder

		local emitter = template:Clone()
		emitter.Enabled = false
		emitter.Shape = Enum.ParticleEmitterShape.Cylinder
		emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		emitter.Color = ColorSequence.new(band.color)
		emitter.LightInfluence = C.MIST_LIGHT_INFLUENCE
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, C.MIST_TRANSPARENCY),
			NumberSequenceKeypoint.new(0.7, C.MIST_TRANSPARENCY),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Size = NumberSequence.new(band.sizeStuds * MIST_BIRTH_SIZE, band.sizeStuds)
		emitter.Lifetime = C.MIST_LIFETIME
		emitter.Speed = C.MIST_SPEED
		emitter.Acceleration = Vector3.zero
		emitter.Drag = 0
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = C.MIST_TURN_DEG_PER_SEC
		emitter.Rate = band.rate * (if reduced then C.MIST_REDUCED_RATE_SHARE else 1)
		emitter.Parent = part
		table.insert(mist, emitter)
	end
	return mist
end

function StormSky.new(batch: Batch, folder: Folder, centre: Vector3, radius: number, reduced: boolean): Sky
	local layers = buildCloud(batch, folder, radius)
	local ribbons = buildWind(batch, folder, radius, reduced)
	local flurry = buildFlurry(batch, folder, reduced)
	local flakes = buildScatter(batch, folder, reduced)
	local mist = buildMist(folder, centre, reduced)

	local function stepMist(age: number, left: number)
		local camera = workspace.CurrentCamera
		local away = if camera then camera.CFrame.Position - centre else nil
		local clear = away == nil
			or Vector3.new(away.X, 0, away.Z).Magnitude > radius + C.MIST_CAMERA_CLEAR_STUDS
		local on = age >= 0 and left > C.MIST_STOP_SEC and clear
		for _, emitter in mist do
			if emitter.Enabled ~= on then
				emitter.Enabled = on
				if not clear then
					emitter:Clear()
				end
			end
		end
	end

	local function step(since: number, age: number, left: number, broken: number)
		stepMist(age, left)
		local spread = 1 + broken * C.BREAK_REACH

		for _, layer in layers do
			local grown = math.clamp((since - layer.delay) / C.CLOUD_GROW_SEC, 0, 1)
			-- Fast at first, settling at full size.
			grown = 1 - (1 - grown) * (1 - grown)
			local breath = 1 + C.CLOUD_BREATH_SHARE * math.sin(since * C.CLOUD_BREATH_HZ * TURN + layer.phase)
			local across = grown * breath * spread
			local size = layer.size * Vector3.new(across, grown * (1 - broken), across)
			local angle = layer.angle + since * layer.turnsPerSec * TURN
			batch.show(
				layer.piece,
				CFrame.new(centre + Vector3.yAxis * layer.height) * CFrame.Angles(0, -angle, 0),
				size
			)
		end

		if age < 0 then
			return
		end

		local grownIn = math.clamp(age / C.WIND_GROW_SEC, 0, 1)
		for _, ribbon in ribbons do
			local across = grownIn * spread
			local scale = ribbon.scale * Vector3.new(across, grownIn * (1 - broken), across)
			local angle = ribbon.angle + age * ribbon.turnsPerSec * TURN
			batch.show(
				ribbon.piece,
				CFrame.new(centre + Vector3.yAxis * ribbon.height)
					* CFrame.Angles(0, -angle, 0)
					* CFrame.new(WIND_MIDDLE * scale),
				ribbon.piece.native * scale
			)
		end

		for _, flake in flurry do
			local up = (flake.start + age * C.FLURRY_CLIMB_PER_SEC) % 1
			local edge = math.clamp(math.min(up, 1 - up) / C.FLURRY_EDGE_SHARE, 0, 1)
			local low = C.FLURRY_BOTTOM_RADIUS_STUDS
			local reach = (low + (radius * C.FLURRY_TOP_RADIUS_SHARE - low) * up) * flake.reach * spread
			local angle = flake.angle + age * C.FLURRY_TURNS_PER_SEC * TURN
			local height = C.FLURRY_BOTTOM_STUDS + (C.FLURRY_TOP_STUDS - C.FLURRY_BOTTOM_STUDS) * up
			local spin = flake.angle + age * FLAKE_SPIN_RAD_PER_SEC
			batch.show(
				flake.piece,
				CFrame.new(centre + Vector3.new(math.cos(angle) * reach, height, math.sin(angle) * reach))
					* CFrame.Angles(spin * FLAKE_TUMBLE_SHARE, spin, 0),
				flakeSize(flake.piece, flake.size * edge * grownIn * (1 - broken))
			)
		end

		for _, flake in flakes do
			local angle = flake.phase + age * flake.turnsPerSec * TURN
			local fallen = (flake.fallOffset + age * flake.fallPerSec) % C.SCATTER_CEILING_STUDS
			local reach = radius * flake.orbit
			local at = centre
				+ Vector3.new(math.cos(angle) * reach, C.SCATTER_CEILING_STUDS - fallen, math.sin(angle) * reach)
			batch.show(
				flake.piece,
				CFrame.new(at) * CFrame.Angles(angle, fallen, 0),
				flakeSize(flake.piece, flake.size * grownIn * (1 - broken))
			)
		end
	end

	return { step = step }
end

return StormSky
