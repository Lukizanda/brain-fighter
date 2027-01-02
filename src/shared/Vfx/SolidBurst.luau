--!strict
----------------------------------------------------------------------
-- SolidBurst — the solid low-poly pieces of an effect (EffectSpec.solids).
----------------------------------------------------------------------
-- Anchored Parts posed by this module on one Heartbeat connection, which
-- exists only while pieces are alive. Nothing is physics-simulated and
-- nothing can collide, be touched or block a ray: instant spells check
-- line of sight with rays, so a queryable piece would change gameplay.
--
-- Pieces live in one client-side folder, workspace.SolidVfx. Its
-- "Stepping" attribute says whether the connection is up.
--
-- CLIENT ONLY, like spawnEffect.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local Logger       = require(ReplicatedStorage.Shared.Core.Logger)
local CosmeticRing = require(ReplicatedStorage.Shared.Vfx.CosmeticRing)
local VfxConfig    = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local VfxMesh      = require(ReplicatedStorage.Shared.Vfx.VfxMesh)
local makeInert    = require(ReplicatedStorage.Shared.Vfx.makeInert)
local VfxTypes     = require(ReplicatedStorage.Shared.Vfx.VfxTypes)

local log = Logger.new("SolidBurst")

local FOLDER_NAME = "SolidVfx"
local PIECE_NAME = "SolidPiece"
local STEPPING_ATTRIBUTE = "Stepping"
-- Parked Parts kept per shape for reuse.
local POOL_MAX_PER_SHAPE = 40

local SHAPE_PROPORTIONS: { [string]: Vector3 } = {
	shard = Vector3.new(0.3, 1, 0.55),
	chunk = Vector3.new(0.85, 1, 0.9),
	ball  = Vector3.new(1, 1, 1),
	leaf  = Vector3.new(0.6, 1, 0.14),
	-- Only until the meshes load; a modelled shape keeps its own proportions.
	flame = Vector3.new(0.3, 1, 0.3),
	crystal = Vector3.new(0.5, 1, 0.5),
	snowflake = Vector3.new(1, 1, 0.12),
	frostShard = Vector3.new(0.5, 1, 0.3),
}
local DEFAULT_FLAMES: { VfxTypes.FlameName } = { "lick", "fork", "blaze" }
-- A flame shoots up out of its foot, then climbs and thins as it burns. Its
-- width never grows back: a pulsing one looks inflated.
local FLAME_START_HEIGHT_SHARE = 0.2
local FLAME_START_GIRTH_SHARE = 0.25
local FLAME_CLIMB_SHARE = 0.25
local FLAME_THIN_SHARE = 0.4
-- The tip licks up and down on two beats, so it never looks like a pulse.
local FLICKER_HZ = NumberRange.new(5, 7)
local FLICKER_SECOND_BEAT = 1.7
local FLICKER_HEIGHT_SHARE = 0.05
-- It leans about its foot, this far and this often.
local FLAME_SWAY_DEG = 5
local FLAME_SWAY_HZ = NumberRange.new(1, 1.8)
-- Matte: the shine on smooth plastic makes a flame look like a balloon.
local FLAME_MATERIAL = Enum.Material.Plaster
-- It burns away by turning see-through, never by shrinking.
local FLAME_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.1),
	NumberSequenceKeypoint.new(0.25, 0.2),
	NumberSequenceKeypoint.new(0.6, 0.55),
	NumberSequenceKeypoint.new(1, 1),
})
-- Slow turn while it burns, either way.
local FLAME_TURN_DEG_PER_SEC = 70
-- How far each side of a chunk may differ from its proportion.
local CHUNK_UNEVENNESS = 0.2
local DEFAULT_MATERIAL = Enum.Material.SmoothPlastic

local DEFAULT_POP_SEC = 0.12
local DEFAULT_SHRINK_SEC = 0.3
local DEFAULT_GRAVITY = 40
local DEFAULT_SPREAD_DEG = 180
local DEFAULT_BURST_SPEED = NumberRange.new(8, 14)
local DEFAULT_RISE_SPEED = NumberRange.new(2, 4)
local DEFAULT_RADIUS = 2
local DEFAULT_SWAY_HZ = 0.8
-- A crown starts this far in from its radius and snaps outward.
local CROWN_SNAP_START = 0.55
-- What a crown's `disorder` of 1 does to each piece, either way.
local DISORDER_ANGLE_SHARE = 0.9 -- of the gap to the next piece
local DISORDER_RADIUS_SHARE = 0.45
local DISORDER_TILT_DEG = 18
local DISORDER_SIDEWAYS_DEG = 20
local DISORDER_GIRTH_SHARE = 0.35
-- Length gained on the crown's heavy side and lost on the far one.
local DISORDER_HEAVY_SHARE = 0.3
-- Overshoot of the pop-in (the usual "back out" ease constant).
local POP_OVERSHOOT = 1.7

local DEFAULT_RING_START_FRACTION = 0.25
local DEFAULT_RING_GROW_SEC = 0.25
local DEFAULT_RING_FADE_SEC = 0.4
local DEFAULT_RING_STROKE_STUDS = 0.6
-- A ring narrower than this many strokes has no room to draw its outline.
local RING_MIN_DIAMETER_STROKES = 4

local GROUND_RAY_LIFT = 1
local GROUND_RAY_STUDS = 60
local GROUND_RAY_MAX_SKIPS = 8
-- A `clearsCamera` piece is gone this near the camera, and whole from CLEAR on.
local CAMERA_HIDE_STUDS = 9
local CAMERA_CLEAR_STUDS = 18
-- Used when no floor is found: about a character root's height.
local GROUND_FALLBACK_DROP = 3

type Piece = {
	part: BasePart,
	-- Which pool it goes back to; nil for a ring, which is destroyed.
	shape: string?,
	-- Negative while the piece is still waiting to appear.
	age: number,
	life: number,
	size: Vector3,
	-- A ring grows across the floor only.
	flat: boolean,
	scale: number,
	scaleAt: (t: number) -> number,
	-- Replaces size * scale, for a piece that stretches.
	sizeAt: ((t: number, scale: number) -> Vector3)?,
	cframeAt: ((t: number, scale: number) -> CFrame)?,
	transparency: NumberSequence?,
	clearsCamera: boolean?,
	fade: ((t: number) -> ())?,
}

local SolidBurst = {}

local random = Random.new()
local live: { Piece } = {}
local pools: { [string]: { BasePart } } = {}
local folder: Folder? = nil
local connection: RBXScriptConnection? = nil

local function getFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local created = Instance.new("Folder")
	created.Name = FOLDER_NAME
	created.Parent = workspace
	folder = created
	return created
end

local function createPart(shape: string): BasePart
	local part: BasePart
	local modelled = VfxMesh.get(shape :: VfxMesh.Name)
	if modelled then
		part = modelled:Clone()
	elseif shape == "shard" then
		part = Instance.new("WedgePart")
	else
		local block = Instance.new("Part")
		if shape == "ball" then
			block.Shape = Enum.PartType.Ball
		elseif shape == "leaf" then
			-- The engine's own sphere, squashed to the Part's size.
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = block
		end
		part = block
	end
	part.Name = PIECE_NAME
	return makeInert(part, true)
end

local function acquire(shape: string): BasePart
	local pool = pools[shape]
	local parked = if pool then table.remove(pool) else nil
	return parked or createPart(shape)
end

local function release(piece: Piece)
	local shape = piece.shape
	-- A part someone else already removed cannot be parented again.
	if not shape or piece.part.Parent ~= folder then
		piece.part:Destroy()
		return
	end
	local pool = pools[shape]
	if not pool then
		pool = {}
		pools[shape] = pool
	end
	if #pool < POOL_MAX_PER_SHAPE then
		piece.part.Parent = nil
		table.insert(pool, piece.part)
	else
		piece.part:Destroy()
	end
end

local function fadeAt(sequence: NumberSequence, fraction: number): number
	local keypoints = sequence.Keypoints
	for index = 2, #keypoints do
		local after = keypoints[index]
		if fraction <= after.Time then
			local before = keypoints[index - 1]
			local alpha = (fraction - before.Time) / math.max(after.Time - before.Time, 1e-6)
			return before.Value + (after.Value - before.Value) * alpha
		end
	end
	return keypoints[#keypoints].Value
end

-- How much of a piece the camera's distance leaves, 0 to 1. Measured to the
-- nearest point of the piece: a tall one is close long before its middle is.
local function cameraShare(part: BasePart, cframe: CFrame): number
	local camera = workspace.CurrentCamera
	if not camera then
		return 1
	end
	local eye = cframe:PointToObjectSpace(camera.CFrame.Position)
	local half = part.Size / 2
	local nearest = eye:Max(-half):Min(half)
	return math.clamp(
		((eye - nearest).Magnitude - CAMERA_HIDE_STUDS) / (CAMERA_CLEAR_STUDS - CAMERA_HIDE_STUDS),
		0,
		1
	)
end

-- Poses one piece for its current age. Returns the CFrame to move it to, or
-- nil while it is hidden or never moves.
local function pose(piece: Piece): CFrame?
	local t = piece.age
	if t < 0 then
		piece.part.Transparency = 1
		return nil
	end
	local scale = math.max(piece.scaleAt(t), 0)
	if piece.sizeAt then
		piece.part.Size = piece.sizeAt(t, scale)
	elseif scale ~= piece.scale then
		piece.scale = scale
		local size = piece.size
		piece.part.Size = if piece.flat
			then Vector3.new(size.X * scale, size.Y, size.Z * scale)
			else size * scale
	end
	if piece.fade then
		piece.fade(t)
	else
		piece.part.Transparency = if piece.transparency
			then fadeAt(piece.transparency, math.min(t / piece.life, 1))
			else 0
	end
	local cframe = if piece.cframeAt then piece.cframeAt(t, scale) else nil
	if cframe and piece.clearsCamera then
		local part = piece.part
		part.Transparency = 1 - (1 - part.Transparency) * cameraShare(part, cframe)
	end
	return cframe
end

local function stop()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	if folder then
		folder:SetAttribute(STEPPING_ATTRIBUTE, false)
	end
end

local function step(dt: number)
	local parts: { BasePart } = {}
	local cframes: { CFrame } = {}
	for index = #live, 1, -1 do
		local piece = live[index]
		piece.age += dt
		if piece.age >= piece.life then
			release(piece)
			live[index] = live[#live]
			live[#live] = nil
		else
			local cframe = pose(piece)
			if cframe then
				table.insert(parts, piece.part)
				table.insert(cframes, cframe)
			end
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if #live == 0 then
		stop()
	end
end

local function add(piece: Piece)
	local cframe = pose(piece)
	if cframe then
		piece.part.CFrame = cframe
	end
	local parent = getFolder()
	piece.part.Parent = parent
	table.insert(live, piece)
	if not connection then
		connection = RunService.Heartbeat:Connect(step)
		parent:SetAttribute(STEPPING_ATTRIBUTE, true)
	end
end

local function findGround(from: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local excluded: { Instance } = {}
	local origin = from + Vector3.yAxis * GROUND_RAY_LIFT
	for _ = 1, GROUND_RAY_MAX_SKIPS do
		params.FilterDescendantsInstances = excluded
		local hit = workspace:Raycast(origin, -Vector3.yAxis * GROUND_RAY_STUDS, params)
		if not hit then
			break
		end
		-- A character standing there is not the floor.
		local model = hit.Instance:FindFirstAncestorOfClass("Model")
		if not model or not model:FindFirstChildOfClass("Humanoid") then
			return hit.Position
		end
		table.insert(excluded, model)
	end
	return from - Vector3.yAxis * GROUND_FALLBACK_DROP
end

local function sample(range: NumberRange): number
	return random:NextNumber(range.Min, range.Max)
end

-- Anywhere from -reach to reach.
local function either(reach: number): number
	return random:NextNumber(-reach, reach)
end

local function backOut(x: number): number
	local u = x - 1
	return 1 + (POP_OVERSHOOT + 1) * u * u * u + POP_OVERSHOOT * u * u
end

-- Pop in over `popSec`, hold, shrink to nothing over the last `shrinkSec`.
local function popAndShrink(life: number, popSec: number, shrinkSec: number): (number) -> number
	return function(t: number): number
		local grown = if t < popSec then backOut(t / popSec) else 1
		local left = if shrinkSec > 0 then math.min((life - t) / shrinkSec, 1) else 1
		return grown * left
	end
end

-- A rotation whose Y axis is `up` and whose X axis is as near `xHint` as
-- that allows.
local function alignY(up: Vector3, xHint: Vector3): CFrame
	local x = xHint - up * xHint:Dot(up)
	if x.Magnitude < 1e-3 then
		x = up:Cross(Vector3.zAxis)
		if x.Magnitude < 1e-3 then
			x = up:Cross(Vector3.xAxis)
		end
	end
	return CFrame.fromMatrix(Vector3.zero, x.Unit, up)
end

local function burstPath(spec: VfxTypes.SolidPieceSpec, anchor: CFrame, point: Vector3): (number) -> CFrame
	local spread = math.rad(spec.spreadDeg or DEFAULT_SPREAD_DEG)
	local cosine = random:NextNumber(math.cos(spread), 1)
	local sine = math.sqrt(math.max(1 - cosine * cosine, 0))
	local around = random:NextNumber(0, math.pi * 2)
	local direction = anchor:VectorToWorldSpace(
		Vector3.new(sine * math.cos(around), cosine, sine * math.sin(around))
	)
	local start = point + random:NextUnitVector() * random:NextNumber(0, spec.radius or 0)
	local velocity = direction * sample(spec.speed or DEFAULT_BURST_SPEED)
	local fall = Vector3.new(0, -(spec.gravity or DEFAULT_GRAVITY), 0)
	if spec.shape == "flame" then
		-- Foot first with the tip trailing behind, like a comet.
		local hint = random:NextUnitVector()
		return function(t: number): CFrame
			local heading = velocity + fall * t
			local trailing = if heading.Magnitude > 1e-3 then -heading.Unit else Vector3.yAxis
			return CFrame.new(start + velocity * t + fall * (t * t / 2)) * alignY(trailing, hint)
		end
	end
	local rotation = alignY(direction, random:NextUnitVector())
	local spinAxis = random:NextUnitVector()
	local spin = math.rad(spec.spinDegPerSec or 0)
	return function(t: number): CFrame
		return CFrame.new(start + velocity * t + fall * (t * t / 2))
			* CFrame.fromAxisAngle(spinAxis, spin * t)
			* rotation
	end
end

local function crownPath(
	spec: VfxTypes.SolidPieceSpec,
	anchor: CFrame,
	point: Vector3,
	angle: number
): (number) -> CFrame
	local outward = anchor:VectorToWorldSpace(Vector3.new(math.cos(angle), 0, math.sin(angle)))
	local disorder = spec.disorder or 0
	local tilt = math.rad((spec.tiltDeg or 0) + either(DISORDER_TILT_DEG * disorder))
	local sideways = math.rad(either(DISORDER_SIDEWAYS_DEG * disorder))
	local around = anchor.UpVector:Cross(outward)
	local direction = (anchor.UpVector * math.cos(tilt) + outward * math.sin(tilt)) * math.cos(sideways)
		+ around * math.sin(sideways)
	local twist = math.rad(spec.twistDeg or 0)
	-- X (a shard's thin side) faces outward, so a ring shows its blades.
	local rotation = alignY(direction, outward) * CFrame.Angles(0, random:NextNumber(-twist, twist), 0)
	local radius = (spec.radius or DEFAULT_RADIUS) * (1 + either(DISORDER_RADIUS_SHARE * disorder))
	local popSec = spec.popSec or DEFAULT_POP_SEC
	return function(t: number): CFrame
		local reach = CROWN_SNAP_START + (1 - CROWN_SNAP_START) * math.min(t / popSec, 1)
		return CFrame.new(point + outward * (radius * reach)) * rotation
	end
end

-- The piece stands on its base, so it grows out of the ring.
local function standing(foot: (number) -> CFrame, length: number): (number, number) -> CFrame
	return function(t: number, scale: number): CFrame
		return foot(t) * CFrame.new(0, length * scale / 2, 0)
	end
end

local function risePath(spec: VfxTypes.SolidPieceSpec, anchor: CFrame, point: Vector3): (number) -> CFrame
	local angle = random:NextNumber(0, math.pi * 2)
	local distance = math.sqrt(random:NextNumber()) * (spec.radius or DEFAULT_RADIUS)
	local start = point
		+ anchor:VectorToWorldSpace(Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance)
	local climb = anchor.UpVector * sample(spec.speed or DEFAULT_RISE_SPEED)
	local swayAngle = random:NextNumber(0, math.pi * 2)
	local sway = anchor:VectorToWorldSpace(Vector3.new(math.cos(swayAngle), 0, math.sin(swayAngle)))
		* (spec.swayStuds or 0)
	local omega = math.pi * 2 * (spec.swayHz or DEFAULT_SWAY_HZ)
	local phase = random:NextNumber(0, math.pi * 2)
	local rotation = alignY(random:NextUnitVector(), random:NextUnitVector())
	local spinAxis = random:NextUnitVector()
	local spin = math.rad(spec.spinDegPerSec or 0)
	return function(t: number): CFrame
		return CFrame.new(start + climb * t + sway * math.sin(omega * t + phase))
			* CFrame.fromAxisAngle(spinAxis, spin * t)
			* rotation
	end
end

-- How one layer of a flame stretches as it burns.
local function flameSize(size: Vector3, life: number, popSec: number): (number) -> Vector3
	local omega = math.pi * 2 * sample(FLICKER_HZ)
	local phase = random:NextNumber(0, math.pi * 2)
	return function(t: number): Vector3
		local left = if popSec > 0 then 1 - math.min(t / popSec, 1) else 0
		local grown = 1 - left * left
		local burnt = math.min(t / life, 1)
		local lick = (math.sin(omega * t + phase) + math.sin(omega * FLICKER_SECOND_BEAT * t)) / 2
		local girth = (FLAME_START_GIRTH_SHARE + (1 - FLAME_START_GIRTH_SHARE) * grown) * (1 - FLAME_THIN_SHARE * burnt)
		local height = (FLAME_START_HEIGHT_SHARE + (1 - FLAME_START_HEIGHT_SHARE) * grown)
			* (1 + FLAME_CLIMB_SHARE * burnt + FLICKER_HEIGHT_SHARE * lick)
		return Vector3.new(size.X * girth, size.Y * height, size.Z * girth)
	end
end

-- A flame's own `sizeAt` does all of its growing.
local function flameScale(_t: number): number
	return 1
end

-- A flame is its layers, each a piece, all standing on one moving foot.
local function addFlame(
	spec: VfxTypes.SolidPieceSpec,
	name: VfxTypes.FlameName,
	size: Vector3,
	age: number,
	life: number,
	popSec: number,
	foot: (number) -> CFrame
)
	local shape: string = if VfxMesh.get(name) then name else "leaf"
	local turnPerSec = math.rad(either(FLAME_TURN_DEG_PER_SEC))
	local firstTurn = random:NextNumber(0, math.pi * 2)
	local swayReach = math.rad(FLAME_SWAY_DEG)
	local swayOmega = math.pi * 2 * sample(FLAME_SWAY_HZ)
	local swayPhase = random:NextNumber(0, math.pi * 2)
	local layers: { VfxTypes.FlameLayer } = spec.layers
		or { { color = spec.colors[random:NextInteger(1, #spec.colors)], width = 1, height = 1, turnDeg = 0 } }

	for _, layer in layers do
		local layerSize = size * Vector3.new(layer.width, layer.height, layer.width)
		local sizeAt = flameSize(layerSize, life, popSec)
		local layerTurn = firstTurn + math.rad(layer.turnDeg)
		local part = acquire(shape)
		part.Color = layer.color
		if part:IsA("MeshPart") then
			-- Cleared as well as set: a pooled flame keeps its last image.
			part.TextureID = spec.texture or ""
		end
		part.Material = spec.material or FLAME_MATERIAL
		add({
			part = part,
			shape = shape,
			age = age,
			life = life,
			size = layerSize,
			flat = false,
			scale = 1,
			scaleAt = flameScale,
			sizeAt = sizeAt,
			cframeAt = function(t: number): CFrame
				local angle = swayOmega * t + swayPhase
				local sway = CFrame.Angles(math.sin(angle) * swayReach, 0, math.cos(angle) * swayReach)
				local turn = CFrame.Angles(0, layerTurn + turnPerSec * t, 0)
				return foot(t) * sway * turn * CFrame.new(0, sizeAt(t).Y / 2, 0)
			end,
			transparency = spec.transparency or FLAME_FADE,
			clearsCamera = spec.clearsCamera,
		})
	end
end

local function playPieces(spec: VfxTypes.SolidPieceSpec, anchor: CFrame, countScale: number)
	local count = math.max(1, math.floor(spec.count * countScale))
	local layerCount = if spec.layers then #spec.layers else 1
	local room = math.floor((VfxConfig.PERF.maxSolidPieces - #live) / layerCount)
	if room <= 0 then
		return
	end

	local point = anchor.Position
	if spec.onGround then
		point = findGround(point)
	end
	if spec.offset then
		point += anchor:VectorToWorldSpace(spec.offset)
	end

	local modelled = VfxMesh.get((spec.shape :: string) :: VfxMesh.Name)
	local proportions = spec.proportions
		or (if modelled then modelled.Size / modelled.Size.Y else SHAPE_PROPORTIONS[spec.shape])
	local firstAngle = random:NextNumber(0, math.pi * 2)
	local heavyAngle = random:NextNumber(0, math.pi * 2)

	for index = 1, math.min(count, room) do
		local length = sample(spec.size)
		local flame: VfxTypes.FlameName? = nil
		if spec.shape == "flame" then
			local names = spec.flames or DEFAULT_FLAMES
			flame = names[random:NextInteger(1, #names)]
			local mesh = VfxMesh.get(flame :: VfxTypes.FlameName)
			proportions = if mesh then mesh.Size / mesh.Size.Y else SHAPE_PROPORTIONS.flame
		end
		local size = proportions * length
		if spec.shape == "chunk" then
			size *= Vector3.new(
				1 + random:NextNumber(-CHUNK_UNEVENNESS, CHUNK_UNEVENNESS),
				1,
				1 + random:NextNumber(-CHUNK_UNEVENNESS, CHUNK_UNEVENNESS)
			)
		end
		local life = sample(spec.lifetime)

		-- Where the middle of the piece goes, and for a flame where its foot does.
		local path: (number, number) -> CFrame
		local foot: (number) -> CFrame
		local popSec = 0
		if spec.motion == "crown" then
			popSec = spec.popSec or DEFAULT_POP_SEC
			-- Spaced by the count actually drawn, so a thinned ring stays whole.
			local gap = math.pi * 2 / math.min(count, room)
			local disorder = spec.disorder or 0
			local angle = firstAngle + (index - 1) * gap + either(gap * DISORDER_ANGLE_SHARE * disorder)
			local girth = 1 + either(DISORDER_GIRTH_SHARE * disorder)
			local heavy = 1 + math.cos(angle - heavyAngle) * DISORDER_HEAVY_SHARE * disorder
			size *= Vector3.new(girth, 1, girth) * heavy
			local ring = crownPath(spec, anchor, point, angle)
			foot = ring
			path = standing(ring, size.Y)
		elseif spec.motion == "rise" then
			popSec = spec.popSec or DEFAULT_POP_SEC
			local rise = risePath(spec, anchor, point)
			path, foot = rise, rise
		else
			popSec = spec.popSec or 0
			local burst = burstPath(spec, anchor, point)
			path, foot = burst, burst
		end

		local age = -((spec.delaySec or 0) + random:NextNumber(0, spec.staggerSec or 0))
		if flame then
			addFlame(spec, flame, size, age, life, popSec, foot)
			continue
		end

		local part = acquire(spec.shape)
		part.Color = spec.colors[random:NextInteger(1, #spec.colors)]
		part.Material = spec.material or DEFAULT_MATERIAL
		part.Size = size

		add({
			part = part,
			shape = spec.shape,
			age = age,
			life = life,
			size = size,
			flat = false,
			scale = 1,
			scaleAt = popAndShrink(life, popSec, spec.shrinkSec or DEFAULT_SHRINK_SEC),
			cframeAt = path,
			transparency = spec.transparency,
			clearsCamera = spec.clearsCamera,
		})
	end
end

local function playRing(spec: VfxTypes.SolidRingSpec, anchor: CFrame)
	if #live >= VfxConfig.PERF.maxSolidPieces then
		return
	end
	local ground = findGround(anchor.Position)
	if spec.offset then
		ground += anchor:VectorToWorldSpace(spec.offset)
	end
	local stroke = spec.strokeStuds or DEFAULT_RING_STROKE_STUDS
	local ring = CosmeticRing.new(ground, {
		radius = spec.radius,
		color = spec.colors[1],
		fillColor = spec.colors[2],
		strokeStuds = stroke,
		fillTransparency = spec.fillTransparency,
	})
	if spec.fillTransparency then
		ring.setFill(1)
	end

	local part = ring.part
	local gui = part:FindFirstChildWhichIsA("SurfaceGui") :: SurfaceGui
	local outline = gui:FindFirstChildWhichIsA("UIStroke", true) :: UIStroke
	-- CosmeticRing draws the fill as the only child Frame of the outlined one.
	local fill = (outline.Parent :: Instance):FindFirstChildWhichIsA("Frame") :: Frame
	local outlineStart = outline.Transparency
	local fillStart = fill.BackgroundTransparency
	-- A SurfaceGui draws whatever the Part's transparency, so a delayed ring
	-- is hidden here.
	gui.Enabled = (spec.delaySec or 0) <= 0

	local life = sample(spec.lifetime)
	local growSec = spec.growSec or DEFAULT_RING_GROW_SEC
	local fadeSec = spec.fadeSec or DEFAULT_RING_FADE_SEC
	local startFraction = math.clamp(
		math.max(spec.startFraction or DEFAULT_RING_START_FRACTION, stroke * RING_MIN_DIAMETER_STROKES / part.Size.X),
		0,
		1
	)

	add({
		part = part,
		age = -(spec.delaySec or 0),
		life = life,
		size = part.Size,
		flat = true,
		scale = 1,
		scaleAt = function(t: number): number
			local grown = math.min(t / growSec, 1)
			-- Fast out, settling at the full radius.
			return startFraction + (1 - startFraction) * (1 - (1 - grown) * (1 - grown))
		end,
		fade = function(t: number)
			-- The Part itself stays invisible; only what is drawn on it fades.
			local gone = 1 - math.clamp((life - t) / fadeSec, 0, 1)
			gui.Enabled = true
			outline.Transparency = outlineStart + (1 - outlineStart) * gone
			fill.BackgroundTransparency = fillStart + (1 - fillStart) * gone
		end,
	})
end

-- `anchor` is where and which way up; `countScale` thins the pieces for the
-- viewer's Reduced-effects setting. A ring is one piece and is not thinned.
function SolidBurst.play(spec: VfxTypes.SolidSpec, anchor: CFrame, countScale: number)
	if RunService:IsServer() then
		log:warnThrottled("server_call", 5, string.format(
			"refused on the server — pieces must be drawn by each client. " ..
			"Use VfxBroadcast.playAt/playOn instead.\n%s",
			debug.traceback()
		))
		return
	end

	if spec.motion == "ring" then
		playRing(spec :: VfxTypes.SolidRingSpec, anchor)
	else
		playPieces(spec :: VfxTypes.SolidPieceSpec, anchor, countScale)
	end
end

if RunService:IsClient() then
	VfxMesh.load()
end

return SolidBurst
