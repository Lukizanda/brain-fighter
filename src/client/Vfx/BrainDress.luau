--!strict

----------------------------------------------------------------------
-- BrainDress
----------------------------------------------------------------------
-- Dresses the Brain's skeleton (Shared/Boss/BrainBody) on this client:
-- the folds round each lobe, pupils, brows, mustache, the professor's cap
-- and the dark outline. Shape and colours: BrainBodyConstants.
--
-- It only builds. BossPuppet calls `build` when it starts on a boss and
-- is the one writer of everything handed back.
--
-- The body is drawn by a shell outside the boss (Shared/Vfx/BodyShell):
-- copies of the skeleton's visible parts, the folds and the cap, each
-- welded to the skeleton. A lobe's mesh is scaled every frame, and inside
-- a Humanoid rig that rebuilds the whole boss. The face stays in the rig;
-- nothing in it changes size. When the skeleton streams out the shell has
-- nothing to hang from, so BossPuppet drops it (`isAttached`).
----------------------------------------------------------------------

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BrainBody = require(ReplicatedStorage.Shared.Boss.BrainBody)
local C = require(ReplicatedStorage.Shared.Boss.BrainBodyConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local BodyShell = require(ReplicatedStorage.Shared.Vfx.BodyShell)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)

local log = Logger.new("BrainDress")

local BrainDress = {}

export type Fold = {
	part: Part,
	-- Share of the way from the body colour to white.
	lighten: number,
}

export type Lid = {
	parts: { BasePart },
	weld: Weld,
	-- Where it sits over a shut eye, in the face's frame.
	shut: CFrame,
}

export type Dress = {
	shell: Model,
	link: ObjectValue,
	-- The skeleton's parts that the shell stands in for.
	replaced: { BasePart },
	-- What `scaleLobes` scales, and each mesh's middle in its lobe's frame.
	lobeMeshes: { { mesh: SpecialMesh, offset: Vector3 } },
	folds: { Fold },
	lids: { Lid },
	-- A part shows only the nearest Highlight above it, so any wash of
	-- colour over the body has to be drawn as the fill of these two: one
	-- round the face, one round the rest of the brain.
	bodyOutline: Highlight,
	faceOutline: Highlight,
	-- Welded to the face, inside the rig.
	instances: { Instance },
	connections: { RBXScriptConnection },
}

local SHELL_NAME = "BrainShell"

local function mirrored(v: Vector3, side: number): Vector3
	return Vector3.new(v.X * side, v.Y, v.Z)
end

-- ---------------------------------------------------------------
-- Shell
-- ---------------------------------------------------------------

-- Colours a drawn part. A textured mesh ignores its part's colour.
local function setColor(part: BasePart, color: Color3)
	part.Color = color
	local mesh = part:FindFirstChildOfClass("SpecialMesh")
	if mesh and mesh.TextureId ~= "" then
		mesh.VertexColor = Vector3.new(color.R, color.G, color.B)
	end
end

-- A copy of `source` in the shell, welded onto it and following its colour,
-- which the server owns.
local function skin(dress: Dress, source: BasePart): (BasePart, SpecialMesh?)
	local copy = source:Clone()
	copy:ClearAllChildren()
	local sourceMesh = source:FindFirstChildOfClass("SpecialMesh")
	local mesh: SpecialMesh? = nil
	if sourceMesh then
		local made = sourceMesh:Clone()
		made.Parent = copy
		mesh = made
	end
	BrainBody.weld(source, copy, CFrame.identity)
	copy.Parent = dress.shell
	table.insert(dress.replaced, source)
	table.insert(dress.connections, source:GetPropertyChangedSignal("Color"):Connect(function()
		setColor(copy, source.Color)
	end))
	return copy, mesh
end

-- ---------------------------------------------------------------
-- Lobes and folds
-- ---------------------------------------------------------------

local function useMesh(mesh: SpecialMesh, meshId: string)
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = meshId
	mesh.TextureId = C.LOBE_SHADING
	mesh.Scale = Vector3.one
end

-- Draws `lobe` with its groove floor and folds from `meshes`.
local function buildLobe(dress: Dress, lobe: BasePart, meshes: typeof(C.LEFT_LOBE_MESHES))
	local copy, groove = skin(dress, lobe)
	if groove then
		useMesh(groove, meshes.groove)
		copy.Material = C.LOBE_MATERIAL
		setColor(copy, lobe.Color)
		table.insert(dress.lobeMeshes, { mesh = groove, offset = Vector3.zero })
	end
	for _, entry in meshes.folds do
		local part, mesh = BrainBody.newEllipsoid("Fold", entry.size, lobe.Color, dress.shell)
		useMesh(mesh, entry.mesh)
		part.Material = C.LOBE_MATERIAL
		-- The lobe under it, the same size, carries the ice and the fire.
		part:SetAttribute(VfxConfig.COSTUME_ATTRIBUTE, true)
		BrainBody.weld(lobe, part, CFrame.new(entry.centre))
		table.insert(dress.lobeMeshes, { mesh = mesh, offset = entry.centre })
		table.insert(dress.folds, { part = part, lighten = if entry.light then C.FOLD_LIGHTEN else 0 })
	end
end

-- Draws both lobes at `scale` of their rest size, about each lobe's middle.
function BrainDress.scaleLobes(dress: Dress, scale: Vector3)
	for _, entry in dress.lobeMeshes do
		entry.mesh.Scale = scale
		entry.mesh.Offset = entry.offset * (scale - Vector3.one)
	end
end

-- Fetches the lobe meshes and their shading, so the first boss does not
-- arrive without its folds. Yields.
function BrainDress.preload()
	local meshes: { Instance } = {}
	local function add(meshId: string)
		local mesh = Instance.new("SpecialMesh")
		useMesh(mesh, meshId)
		table.insert(meshes, mesh)
	end
	for _, lobe in { C.LEFT_LOBE_MESHES, C.RIGHT_LOBE_MESHES } do
		add(lobe.groove)
		for _, fold in lobe.folds do
			add(fold.mesh)
		end
	end
	ContentProvider:PreloadAsync(meshes, function(contentId: string, status: Enum.AssetFetchStatus)
		if status ~= Enum.AssetFetchStatus.Success then
			log:warn(string.format("%s did not load (%s)", contentId, status.Name))
		end
	end)
	for _, mesh in meshes do
		mesh:Destroy()
	end
end

-- ---------------------------------------------------------------
-- Face
-- ---------------------------------------------------------------

local function buildEye(dress: Dress, eye: BasePart, side: number)
	local gaze = mirrored(C.GAZE, side).Unit
	local pupil = BrainBody.newEllipsoid("Pupil", Vector3.one * C.PUPIL_DIAMETER, C.PUPIL_COLOR, eye)
	-- Unlit, so the core's glare and the gym's lamps cannot grey it out.
	pupil.Material = Enum.Material.Neon
	BrainBody.weld(eye, pupil, CFrame.new(gaze * C.PUPIL_FORWARD))
	local glint = BrainBody.newEllipsoid("Glint", Vector3.one * C.GLINT_DIAMETER, C.GLINT_COLOR, eye)
	glint.Material = Enum.Material.Neon
	BrainBody.weld(eye, glint, CFrame.new(gaze * C.GLINT_FORWARD + C.GLINT_OFFSET))
	table.insert(dress.instances, pupil)
	table.insert(dress.instances, glint)
end

-- Hangs from the face and not the eye, which turns under it.
local function buildLid(dress: Dress, pivot: BasePart, side: number)
	local shut = CFrame.new(mirrored(C.EYE_CENTRE, side) - C.FACE_PIVOT)
	local lid = BrainBody.newEllipsoid("Lid", Vector3.one * C.LID_DIAMETER, C.EYE_COLOR, pivot)
	BrainBody.weld(pivot, lid, shut)
	local lash = BrainBody.newEllipsoid("Lash", C.LASH_SIZE, C.LASH_COLOR, pivot)
	BrainBody.weld(lid, lash, CFrame.new(C.LASH_OFFSET))
	lid:SetAttribute(VfxConfig.COSTUME_ATTRIBUTE, true)
	lash:SetAttribute(VfxConfig.COSTUME_ATTRIBUTE, true)
	table.insert(dress.instances, lid)
	table.insert(dress.instances, lash)
	table.insert(dress.lids, {
		parts = { lid, lash },
		weld = lid:FindFirstChildOfClass("Weld") :: Weld,
		shut = shut,
	})
end

-- 0 = out of sight, 1 = over the eyes.
function BrainDress.setEyesShut(dress: Dress, shut: number)
	for _, lid in dress.lids do
		for _, part in lid.parts do
			part.Transparency = if shut > 0 then 0 else 1
		end
		lid.weld.C0 = lid.shut * CFrame.new(C.LID_OPEN_OFFSET * (1 - shut))
	end
end

-- A point on one half of the mustache: 0 = the middle, 1 = the tip.
local function whisker(side: number, u: number): Vector3
	local flick = math.max(0, u - C.MUSTACHE_FLICK_FROM) / (1 - C.MUSTACHE_FLICK_FROM)
	return C.MUSTACHE_START + Vector3.new(
		side * C.MUSTACHE_HALF_WIDTH * u,
		-C.MUSTACHE_DROP * u ^ C.MUSTACHE_DROP_POWER + C.MUSTACHE_FLICK * flick * flick,
		C.MUSTACHE_WRAP * u * u
	)
end

local function buildHair(dress: Dress, pivot: BasePart, side: number)
	local toPivot = CFrame.new(-C.FACE_PIVOT)
	local function hair(name: string, size: Vector3, at: CFrame)
		local part = BrainBody.newEllipsoid(name, size, C.HAIR_COLOR, pivot)
		part:SetAttribute(VfxConfig.COSTUME_ATTRIBUTE, true)
		BrainBody.weld(pivot, part, toPivot * at)
		table.insert(dress.instances, part)
	end
	hair("Brow", C.BROW_SIZE, CFrame.new(mirrored(C.BROW_CENTRE, side)) * CFrame.Angles(0, 0, C.BROW_TILT_RADIANS * side))
	for i = 0, C.MUSTACHE_SEGMENTS - 1 do
		local ua, ub = i / C.MUSTACHE_SEGMENTS, (i + 1) / C.MUSTACHE_SEGMENTS
		local a, b = whisker(side, ua), whisker(side, ub)
		local thickness = C.MUSTACHE_THICKNESS * (1 - (ua + ub) / 2) ^ C.MUSTACHE_TAPER_POWER + C.MUSTACHE_TIP_THICKNESS
		local size = Vector3.new(thickness * C.MUSTACHE_FLATTEN, thickness, (b - a).Magnitude * C.MUSTACHE_OVERLAP)
		hair("Mustache", size, CFrame.lookAt((a + b) / 2, b))
	end
end

-- ---------------------------------------------------------------
-- Cap
-- ---------------------------------------------------------------

local function buildCap(dress: Dress, pivot: BasePart)
	local toPivot = CFrame.new(-C.CAP_PIVOT) * C.CAP_CFRAME
	local function piece(name: string, size: Vector3, at: CFrame, color: Color3): Part
		local part = BrainBody.newPart(name, size, color, dress.shell)
		part:SetAttribute(VfxConfig.COSTUME_ATTRIBUTE, true)
		BrainBody.weld(pivot, part, toPivot * at)
		return part
	end
	-- A cylinder standing on the Y axis of `at` (a Cylinder lies along X).
	local function cylinder(name: string, diameter: number, length: number, at: CFrame, color: Color3)
		local size = Vector3.new(length, diameter, diameter)
		piece(name, size, at * CFrame.Angles(0, 0, math.pi / 2), color).Shape = Enum.PartType.Cylinder
	end
	local function cord(name: string, a: Vector3, b: Vector3, diameter: number)
		local at = CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(math.pi / 2, 0, 0)
		cylinder(name, diameter, (b - a).Magnitude, at, C.TASSEL_COLOR)
	end

	cylinder("Skullcap", C.SKULLCAP_DIAMETER, C.SKULLCAP_HEIGHT, CFrame.new(0, C.SKULLCAP_Y, 0), C.CAP_COLOR)
	piece("Board", C.BOARD_SIZE, CFrame.new(0, C.BOARD_Y, 0) * CFrame.Angles(0, C.BOARD_TURN_RADIANS, 0), C.CAP_COLOR)
	cylinder("Button", C.BUTTON_DIAMETER, C.BUTTON_HEIGHT, CFrame.new(0, C.BUTTON_Y, 0), C.TASSEL_COLOR)
	local corner = C.CORD_CORNER
	local knot = corner - Vector3.yAxis * C.CORD_DROP
	cord("Cord", C.CORD_START, corner, C.CORD_DIAMETER)
	cord("CordDrop", corner, knot, C.CORD_DIAMETER)
	piece("Knot", Vector3.one * C.KNOT_DIAMETER, CFrame.new(knot), C.TASSEL_COLOR).Shape = Enum.PartType.Ball
	cord("Tassel", knot, knot - Vector3.yAxis * C.TASSEL_LENGTH, C.TASSEL_DIAMETER)
end

-- ---------------------------------------------------------------
-- Outline
-- ---------------------------------------------------------------

local function newOutline(model: Instance): Highlight
	local highlight = Instance.new("Highlight")
	highlight.Name = "Outline"
	highlight.OutlineColor = C.OUTLINE_COLOR
	highlight.OutlineTransparency = 0
	highlight.FillTransparency = 1
	-- Not through walls: cover hides the boss.
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Adornee = model
	highlight.Parent = model
	return highlight
end

-- Paints the folds for a phase.
function BrainDress.paint(dress: Dress, color: Color3)
	for _, fold in dress.folds do
		setColor(fold.part, color:Lerp(Color3.new(1, 1, 1), fold.lighten))
	end
	for _, lid in dress.lids do
		lid.parts[1].Color = color
	end
end

-- Dresses `boss`, or returns nil when part of its body has not arrived yet.
function BrainDress.build(boss: Model): Dress?
	local N = BrainBody.Name
	local parts: { [string]: BasePart } = {}
	for _, name in {
		N.LeftLobe, N.RightLobe, N.Core, N.Cerebellum, N.Stem,
		N.LeftEye, N.RightEye, N.FacePivot, N.CapPivot,
	} do
		local part = BrainBody.find(boss, name)
		if not part or not part:IsA("BasePart") then
			return nil
		end
		parts[name] = part
	end
	local face = BrainBody.find(boss, N.Face)
	if not face then
		return nil
	end

	local shell = Instance.new("Model")
	shell.Name = SHELL_NAME
	local faceOutline = newOutline(face)
	local dress: Dress = {
		shell = shell,
		link = nil :: any, -- set below, once the replaced parts are known
		replaced = {},
		lobeMeshes = {},
		folds = {},
		lids = {},
		bodyOutline = newOutline(shell),
		faceOutline = faceOutline,
		instances = { faceOutline },
		connections = {},
	}
	buildLobe(dress, parts[N.LeftLobe], C.LEFT_LOBE_MESHES)
	buildLobe(dress, parts[N.RightLobe], C.RIGHT_LOBE_MESHES)
	for _, name in { N.Core, N.Cerebellum, N.Stem } do
		skin(dress, parts[name])
	end
	buildEye(dress, parts[N.LeftEye], -1)
	buildEye(dress, parts[N.RightEye], 1)
	buildLid(dress, parts[N.FacePivot], -1)
	buildLid(dress, parts[N.FacePivot], 1)
	BrainDress.setEyesShut(dress, 0)
	buildHair(dress, parts[N.FacePivot], -1)
	buildHair(dress, parts[N.FacePivot], 1)
	buildCap(dress, parts[N.CapPivot])
	local color = boss:GetAttribute(BrainBody.COLOR_ATTRIBUTE)
	if typeof(color) == "Color3" then
		BrainDress.paint(dress, color)
	end
	dress.link = BodyShell.attach(boss, shell, dress.replaced)
	shell.Parent = workspace
	return dress
end

-- False once part of the skeleton has left the world.
function BrainDress.isAttached(dress: Dress): boolean
	for _, part in dress.replaced do
		if not part:IsDescendantOf(workspace) then
			return false
		end
	end
	return true
end

-- Takes the drawn body out of the world for good: the boss has burst.
function BrainDress.hide(dress: Dress)
	dress.shell.Parent = nil
end

function BrainDress.destroy(dress: Dress)
	for _, connection in dress.connections do
		connection:Disconnect()
	end
	BodyShell.detach(dress.link, dress.replaced)
	dress.shell:Destroy()
	for _, instance in dress.instances do
		instance:Destroy()
	end
end

return BrainDress
