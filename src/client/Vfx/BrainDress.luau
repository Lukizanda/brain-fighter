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

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BrainBody = require(ReplicatedStorage.Shared.Boss.BrainBody)
local C = require(ReplicatedStorage.Shared.Boss.BrainBodyConstants)
local BodyShell = require(ReplicatedStorage.Shared.Vfx.BodyShell)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)

local BrainDress = {}

export type Fold = {
	part: Part,
	mesh: SpecialMesh,
	-- Place in the lobe's frame.
	offset: Vector3,
	rotation: CFrame,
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
	-- What the puppet scales, and each mesh's scale at rest.
	lobeMeshes: { { mesh: SpecialMesh, base: Vector3 } },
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
local TAU = 2 * math.pi

local function mirrored(v: Vector3, side: number): Vector3
	return Vector3.new(v.X * side, v.Y, v.Z)
end

-- ---------------------------------------------------------------
-- Shell
-- ---------------------------------------------------------------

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
		copy.Color = source.Color
	end))
	return copy, mesh
end

-- ---------------------------------------------------------------
-- Folds
-- ---------------------------------------------------------------

-- The point `angle` round the lobe's long axis (0 = outer side, a quarter
-- turn = top, a half = inner side) and `t` along it (-1 front, 1 back).
local function onLobe(side: number, angle: number, t: number): Vector3
	local ring = math.sqrt(1 - t * t)
	local radii = C.LOBE_RADII
	return Vector3.new(side * radii.X * ring * math.cos(angle), radii.Y * ring * math.sin(angle), radii.Z * t)
end

local function buildFolds(dress: Dress, lobe: BasePart, side: number)
	for band = 1, C.FOLD_BANDS do
		local angle = (band - 1) * TAU / C.FOLD_BANDS
		local function point(i: number): (Vector3, number)
			local t = C.FOLD_REACH * (2 * i / C.FOLD_SEGMENTS - 1)
			local wave = math.sin(C.FOLD_WAVES * math.pi * t + band * C.FOLD_PHASE_STEP)
			return onLobe(side, angle + C.FOLD_WIGGLE_RADIANS * wave, t), t
		end
		for i = 0, C.FOLD_SEGMENTS - 1 do
			local a, ta = point(i)
			local b, tb = point(i + 1)
			local middle = (ta + tb) / 2
			local tip = C.FOLD_TIP_THICKNESS
			local thickness = C.FOLD_THICKNESS * (tip + (1 - tip) * math.sqrt(1 - middle * middle))
			local size = Vector3.new(thickness, thickness, (b - a).Magnitude * C.FOLD_OVERLAP)
			local part, mesh = BrainBody.newEllipsoid("Fold", size, lobe.Color, dress.shell)
			local at = CFrame.lookAt((a + b) / 2, b)
			BrainBody.weld(lobe, part, at)
			table.insert(dress.folds, {
				part = part,
				mesh = mesh,
				offset = at.Position,
				rotation = at.Rotation,
				lighten = if band % 2 == 0 then 0 else C.FOLD_LIGHTEN,
			})
		end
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
		fold.part.Color = color:Lerp(Color3.new(1, 1, 1), fold.lighten)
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
	for _, name in BrainBody.LOBE_PARTS do
		local _, mesh = skin(dress, parts[name])
		if mesh then
			table.insert(dress.lobeMeshes, { mesh = mesh, base = mesh.Scale })
		end
	end
	for _, name in { N.Core, N.Cerebellum, N.Stem } do
		skin(dress, parts[name])
	end
	buildFolds(dress, parts[N.LeftLobe], -1)
	buildFolds(dress, parts[N.RightLobe], 1)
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
