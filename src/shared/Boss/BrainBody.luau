--!strict

----------------------------------------------------------------------
-- BrainBody
----------------------------------------------------------------------
-- The Brain boss's body, built from native primitives on Motor6Ds so
-- each client can animate it (wiki/design/boss-movement.md). The server
-- builds only the skeleton below; the folds, pupils, brows, mustache, cap
-- and outline are welded on by each client (client/Vfx/BrainDress), which
-- keeps about 230 cosmetic parts off the network and out of every
-- server-side check.
--
--   HumanoidRootPart
--   └─ BrainRoot (invisible pivot: hover, lean, wobble)
--      ├─ LeftLobe / RightLobe  (ellipsoids hinged at the bottom of the
--      │                         fissure, so a lobe can swing open)
--      ├─ Core                  (neon ball the closed lobes hide)
--      ├─ Cerebellum, Stem
--      ├─ FacePivot (invisible) └─ LeftEye / RightEye
--      ├─ CapPivot (invisible)
--      └─ Neuron1..N            (orbit; a Beam ties each to the Core)
--
-- In the tree, the parts the outline goes round sit in a Model named
-- Brain, and the face's in a Model named Face inside it: a Highlight takes
-- a whole Model, and a part shows only the nearest one above it. Look a
-- part up with `BrainBody.find`, not as a direct child of the boss.
--
-- Ownership (wiki/concepts/SingleOwnership.md): the server builds the
-- parts and joints once, and owns their colour and the BodyColor
-- attribute. Every joint's `Transform` is written only by the client's
-- BossPuppet and does not replicate. Meshes here are never scaled: clients
-- hide the visible parts and draw copies outside the rig (BrainDress).
--
-- Shared, not server-only, because the puppet reads the joint names and
-- the rest values from here.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Boss.BrainBodyConstants)

local BrainBody = {}

-- The attribute a spawned boss carries to say which body it wears; the
-- puppet animates only the bodies it knows.
BrainBody.BODY_ATTRIBUTE = "BossBody"
BrainBody.BODY_NAME = "Brain"
-- The colour of the folds in the current phase (Color3), for the clients.
BrainBody.COLOR_ATTRIBUTE = "BodyColor"

-- Parts of the old welded BossBrain template that this body replaces.
BrainBody.LEGACY_PARTS = { "BrainBody", "BrainStem", "LeftEye", "RightEye" }

-- Joint names, read by the puppet.
BrainBody.Joint = {
	Root       = "BrainRootJoint",
	LeftLobe   = "LeftLobeJoint",
	RightLobe  = "RightLobeJoint",
	Core       = "CoreJoint",
	Cerebellum = "CerebellumJoint",
	Stem       = "StemJoint",
	Face       = "FaceJoint",
	LeftEye    = "LeftEyeJoint",
	RightEye   = "RightEyeJoint",
	Cap        = "CapJoint",
}

-- Part and Model names, read by the puppet, its pose layers and BrainDress.
BrainBody.Name = {
	Brain     = "Brain",
	Face      = "Face",
	Root      = "BrainRoot",
	LeftLobe  = "LeftLobe",
	RightLobe = "RightLobe",
	Core      = "Core",
	Cerebellum = "Cerebellum",
	Stem      = "Stem",
	FacePivot = "FacePivot",
	LeftEye   = "LeftEye",
	RightEye  = "RightEye",
	CapPivot  = "CapPivot",
}

BrainBody.NEURON_JOINT_PREFIX = "NeuronJoint"
BrainBody.NEURON_COUNT = 4
BrainBody.CORE_LIGHT_NAME = "CoreLight"
BrainBody.LOBE_PARTS = { BrainBody.Name.LeftLobe, BrainBody.Name.RightLobe }

-- Parts painted in the body colour, and in its darker groove shade.
local FOLD_COLORED = { BrainBody.Name.Stem }
local GROOVE_COLORED = { BrainBody.Name.LeftLobe, BrainBody.Name.RightLobe, BrainBody.Name.Cerebellum }

-- ---------------------------------------------------------------
-- Part helpers, shared with client/Vfx/BrainDress
-- ---------------------------------------------------------------

-- A smooth, massless part that nothing collides with, hits or touches.
function BrainBody.newPart(name: string, size: Vector3, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- A Part drawn as an ellipsoid of its own size (a Ball part is forced
-- round; a Sphere SpecialMesh is not).
function BrainBody.newEllipsoid(name: string, size: Vector3, color: Color3, parent: Instance): (Part, SpecialMesh)
	local part = BrainBody.newPart(name, size, color, parent)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	return part, mesh
end

-- Rigidly fixes `child` to `parent` at `offset`. A Weld and not a joint:
-- LineOfSight measures a rig by its joints, and the server never sees what
-- a client welds on.
function BrainBody.weld(parent: BasePart, child: BasePart, offset: CFrame)
	local w = Instance.new("Weld")
	w.Part0 = parent
	w.Part1 = child
	w.C0 = offset
	child.CFrame = parent.CFrame * offset
	w.Parent = child
end

-- The body part, Model or pivot of `boss` named `name`, at any depth.
function BrainBody.find(boss: Model, name: string): Instance?
	return boss:FindFirstChild(name, true)
end

function BrainBody.grooveColor(color: Color3): Color3
	return color:Lerp(Color3.new(0, 0, 0), C.GROOVE_DARKEN)
end

-- ---------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------

local function newBall(name: string, diameter: number, color: Color3, parent: Instance): Part
	local part = BrainBody.newPart(name, Vector3.one * diameter, color, parent)
	part.Shape = Enum.PartType.Ball
	return part
end

local function newPivot(name: string, parent: Instance): Part
	local part = BrainBody.newPart(name, C.PIVOT_SIZE, Color3.new(), parent)
	part.Transparency = 1
	return part
end

-- Hangs `child` from `parent` on a Motor6D named `jointName`. `c0` is the
-- joint's place in the parent, `c1` the same point in the child.
local function joint(jointName: string, parent: BasePart, child: BasePart, c0: CFrame, c1: CFrame)
	local motor = Instance.new("Motor6D")
	motor.Name = jointName
	motor.Part0 = parent
	motor.Part1 = child
	motor.C0 = c0
	motor.C1 = c1
	motor.Parent = child
	child.CFrame = parent.CFrame * c0 * c1:Inverse()
end

local function attach(part: BasePart, name: string): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.Parent = part
	return a
end

local function buildLobe(name: string, side: number, root: BasePart, brain: Model, color: Color3)
	local lobe, mesh = BrainBody.newEllipsoid(name, C.LOBE_SIZE, BrainBody.grooveColor(color), brain)
	mesh.Scale = C.LOBE_RADII * 2 / C.LOBE_SIZE
	lobe.CastShadow = true
	local hingeInRoot = Vector3.new(C.LOBE_HINGE.X * side, C.LOBE_HINGE.Y, C.LOBE_HINGE.Z)
	local centreInRoot = Vector3.new(C.LOBE_CENTRE_X * side, 0, 0)
	joint(name .. "Joint", root, lobe, CFrame.new(hingeInRoot), CFrame.new(hingeInRoot - centreInRoot))
end

local function buildEye(name: string, side: number, facePivot: BasePart, face: Model)
	local eye = newBall(name, C.EYE_DIAMETER, C.EYE_COLOR, face)
	local centre = Vector3.new(C.EYE_CENTRE.X * side, C.EYE_CENTRE.Y, C.EYE_CENTRE.Z)
	joint(name .. "Joint", facePivot, eye, CFrame.new(centre - C.FACE_PIVOT), CFrame.identity)
end

-- Builds the body on `boss`, hung from `hrp`, in `color`. Removes the old
-- template's welded parts first.
function BrainBody.build(boss: Model, hrp: BasePart, color: Color3)
	for _, legacyName in BrainBody.LEGACY_PARTS do
		local legacy = boss:FindFirstChild(legacyName)
		if legacy then
			legacy:Destroy()
		end
	end
	for _, child in boss:GetChildren() do
		if child:IsA("WeldConstraint") and (child.Part0 == nil or child.Part1 == nil) then
			child:Destroy()
		end
	end

	local J, N = BrainBody.Joint, BrainBody.Name
	local brain = Instance.new("Model")
	brain.Name = N.Brain
	brain.Parent = boss
	local face = Instance.new("Model")
	face.Name = N.Face
	face.Parent = brain

	local root = BrainBody.newPart(N.Root, Vector3.one, Color3.new(), boss)
	root.Transparency = 1
	joint(J.Root, hrp, root, CFrame.new(C.ROOT_OFFSET), CFrame.identity)

	local core = newBall(N.Core, C.CORE_DIAMETER, C.CORE_COLOR, brain)
	core.Material = Enum.Material.Neon
	joint(J.Core, root, core, CFrame.new(C.CORE_OFFSET), CFrame.identity)
	local light = Instance.new("PointLight")
	light.Name = BrainBody.CORE_LIGHT_NAME
	light.Color = C.CORE_COLOR
	light.Range = C.CORE_LIGHT_RANGE
	light.Brightness = C.CORE_LIGHT_BRIGHTNESS
	light.Parent = core

	buildLobe(N.LeftLobe, -1, root, brain, color)
	buildLobe(N.RightLobe, 1, root, brain, color)

	local cerebellum = BrainBody.newEllipsoid(N.Cerebellum, C.CEREBELLUM_SIZE, BrainBody.grooveColor(color), brain)
	joint(J.Cerebellum, root, cerebellum, CFrame.new(C.CEREBELLUM_OFFSET), CFrame.identity)

	-- The stem hangs from its top end.
	local stem = BrainBody.newEllipsoid(N.Stem, C.STEM_SIZE, color, brain)
	local stemTop = CFrame.new(0, C.STEM_SIZE.Y / 2, 0)
	joint(J.Stem, root, stem, C.STEM_CFRAME * stemTop, stemTop)

	local facePivot = newPivot(N.FacePivot, face)
	joint(J.Face, root, facePivot, CFrame.new(C.FACE_PIVOT), CFrame.identity)
	buildEye(N.LeftEye, -1, facePivot, face)
	buildEye(N.RightEye, 1, facePivot, face)

	local capPivot = newPivot(N.CapPivot, brain)
	joint(J.Cap, root, capPivot, CFrame.new(C.CAP_PIVOT), CFrame.identity)

	local coreAttachment = attach(core, "SynapseHub")
	for i = 1, BrainBody.NEURON_COUNT do
		local neuron = newBall("Neuron" .. i, C.NEURON_DIAMETER, C.NEURON_COLOR, boss)
		neuron.Material = Enum.Material.Neon
		-- Rests inside the core; the puppet's Transform carries it out to
		-- its orbit.
		joint(BrainBody.NEURON_JOINT_PREFIX .. i, root, neuron, CFrame.new(C.CORE_OFFSET), CFrame.identity)
		local beam = Instance.new("Beam")
		beam.Name = "Synapse"
		beam.Attachment0 = attach(neuron, "Synapse")
		beam.Attachment1 = coreAttachment
		beam.Width0 = C.SYNAPSE_WIDTH
		beam.Width1 = C.SYNAPSE_WIDTH
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.Color = ColorSequence.new(C.NEURON_COLOR)
		beam.Transparency = NumberSequence.new(C.SYNAPSE_TRANSPARENCY)
		beam.Parent = neuron
	end

	boss:SetAttribute(BrainBody.COLOR_ATTRIBUTE, color)
	boss:SetAttribute(BrainBody.BODY_ATTRIBUTE, BrainBody.BODY_NAME)
end

-- Paints the body for a phase: the stem in `color`, the grooves a shade
-- darker. The clients' folds follow the BodyColor attribute.
function BrainBody.recolor(boss: Model, color: Color3)
	local function paint(names: { string }, shade: Color3)
		for _, name in names do
			local part = BrainBody.find(boss, name)
			if part and part:IsA("BasePart") then
				part.Color = shade
			end
		end
	end
	paint(FOLD_COLORED, color)
	paint(GROOVE_COLORED, BrainBody.grooveColor(color))
	boss:SetAttribute(BrainBody.COLOR_ATTRIBUTE, color)
end

return BrainBody
