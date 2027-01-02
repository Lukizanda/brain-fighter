--!strict

----------------------------------------------------------------------
-- OrbBody
----------------------------------------------------------------------
-- The sphere look for a letter block (GameConfig.BLOCK_STYLE = "orb"):
-- a small glass ball with a glowing core in the mana colour, an ink rim
-- and one glyph that always faces the camera, in place of the cube and its
-- six lettered faces.
--
-- The "ball" is drawn as a lens: flat, and always parallel to the screen.
-- The camera stretches a true sphere into a slanted oval toward the sides
-- of the screen (1.6 times at the edge of a 16:9 view); a flat circle
-- parallel to the screen stays a circle anywhere on it.
--
-- Why one camera-facing glyph: a cube has to be big enough for a letter
-- to survive being seen at an angle, and because it tumbles, N/Z and M/W
-- can be read as each other. A glyph that never turns away stays legible
-- on a much smaller body.
--
-- The body keeps the name "Cube", because the animator, the tow tether
-- and the tests all find a block's visible part by that name.
--
-- The glyph is a SurfaceGui on an invisible plate, not a BillboardGui: the
-- engine draws a billboard only at whole pixels, so the letter jumped from
-- pixel to pixel in front of a ball that glides (measured 2027-01-02).
--
-- Sizes here are at model scale 1. Model:ScaleTo scales the parts and, the
-- other way, the SurfaceGui's PixelsPerStud, so nothing here multiplies by
-- BLOCK_SCALE.
----------------------------------------------------------------------

local OrbConstants = require(script.Parent.OrbConstants)

local C = OrbConstants
local BLACK = Color3.new(0, 0, 0)
local WHITE = Color3.new(1, 1, 1)
local CENTER = UDim2.fromScale(0.5, 0.5)
local CENTER_ANCHOR = Vector2.new(0.5, 0.5)
local HALF = 0.5
local FULLY_ROUND = UDim.new(0.5, 0)
-- Turns a cylinder's axis (X) onto the look direction (-Z), the way the
-- lenses are thin.
local RIM_AXIS_TO_LOOK = CFrame.Angles(0, math.pi / 2, 0)

local OrbBody = {}

-- An invisible, larger ball that takes the tap, so shrinking the visible
-- orb does not make it proportionally harder to hit on a phone.
local function buildHitbox(block: Model, body: BasePart)
	local hitbox = Instance.new("Part")
	hitbox.Name = C.HITBOX_NAME
	hitbox.Shape = Enum.PartType.Ball
	hitbox.Size = Vector3.one * C.HITBOX_DIAMETER_STUDS
	hitbox.Transparency = 1
	hitbox.Anchored = true
	hitbox.CanCollide = false
	hitbox.CanTouch = false
	hitbox.CanQuery = true
	hitbox.CastShadow = false
	hitbox.CFrame = body.CFrame
	hitbox.Parent = block
end

-- Draws a ball part as a lens, thin along its own Z. The part itself stays
-- a ball. Model:ScaleTo leaves this Scale alone (measured 2027-01-02),
-- which is right: it is relative to the part's size.
local function flatten(ball: Part)
	local lens = Instance.new("SpecialMesh")
	lens.Name = C.LENS_NAME
	lens.MeshType = Enum.MeshType.Sphere
	lens.Scale = Vector3.new(1, 1, C.LENS_DEPTH_SCALE)
	lens.Parent = ball
end

-- A ball that is only looked at: no taps, no collision, no shadow.
local function buildLayer(block: Model, body: BasePart, name: string, diameter: number, material: Enum.Material)
	local layer = Instance.new("Part")
	layer.Name = name
	layer.Shape = Enum.PartType.Ball
	layer.Size = Vector3.one * diameter
	layer.Material = material
	layer.Anchored = true
	layer.CanCollide = false
	layer.CanTouch = false
	layer.CanQuery = false
	layer.CastShadow = false
	layer.CFrame = body.CFrame
	flatten(layer)
	layer.Parent = block
end

local function buildShine(box: Frame)
	local shine = Instance.new("Frame")
	shine.Name = C.SHINE_NAME
	shine.AnchorPoint = CENTER_ANCHOR
	shine.Position = C.SHINE_POSITION
	shine.Size = C.SHINE_SIZE
	shine.Rotation = C.SHINE_ROTATION_DEGREES
	shine.BackgroundColor3 = WHITE
	shine.BackgroundTransparency = C.SHINE_TRANSPARENCY
	shine.BorderSizePixel = 0
	shine.ZIndex = C.SHINE_Z_INDEX

	local corner = Instance.new("UICorner")
	corner.CornerRadius = FULLY_ROUND
	corner.Parent = shine

	shine.Parent = box
end

-- A disc is a cylinder whose axis, its X, is the thin way.
local function buildRim(block: Model, body: BasePart)
	local rim = Instance.new("Part")
	rim.Name = C.RIM_NAME
	rim.Shape = Enum.PartType.Cylinder
	rim.Size = Vector3.new(C.RIM_THICKNESS_STUDS, C.RIM_DIAMETER_STUDS, C.RIM_DIAMETER_STUDS)
	rim.Material = C.RIM_MATERIAL
	rim.Color = C.RIM_COLOR
	rim.Anchored = true
	rim.CanCollide = false
	rim.CanTouch = false
	rim.CanQuery = false
	rim.CastShadow = false
	rim.CFrame = body.CFrame * RIM_AXIS_TO_LOOK
	rim.Parent = block
end

local function shapeMotes(body: BasePart)
	local motes = body:FindFirstChildOfClass("ParticleEmitter")
	if not motes then
		return
	end
	motes.Shape = Enum.ParticleEmitterShape.Sphere
	motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	motes.Lifetime = C.MOTE_LIFETIME
	motes.Speed = C.MOTE_SPEED
	motes.LightEmission = C.MOTE_LIGHT_EMISSION
	motes.ZOffset = C.MOTE_Z_OFFSET
	motes.Transparency = C.MOTE_TRANSPARENCY
end

local function paintLayer(block: Model, name: string, color: Color3)
	local layer = block:FindFirstChild(name)
	if layer and layer:IsA("BasePart") then
		layer.Color = color
	end
end

local function buildGlyph(block: Model, body: BasePart)
	local plate = Instance.new("Part")
	plate.Name = C.PLATE_NAME
	plate.Size = Vector3.new(C.PLATE_STUDS, C.PLATE_STUDS, C.PLATE_THICKNESS_STUDS)
	plate.Transparency = 1
	plate.Anchored = true
	plate.CanCollide = false
	plate.CanTouch = false
	plate.CanQuery = false
	plate.CastShadow = false
	plate.CFrame = body.CFrame

	local gui = Instance.new("SurfaceGui")
	gui.Name = C.GLYPH_GUI_NAME
	-- The plate has the camera's rotation, and a camera looks along -Z.
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = C.GLYPH_PIXELS_PER_STUD
	-- Unlit, so a letter reads the same in the gym and the dusk arena.
	gui.LightInfluence = 0
	-- A letter must stay hidden behind walls and behind nearer orbs.
	gui.AlwaysOnTop = false
	-- Clicks go to the world ray in BlockTapController, never to the gui.
	gui.Active = false

	-- The letter outgrows this box at range and a SurfaceGui cannot draw past
	-- its part, so the plate is larger than the box.
	local box = Instance.new("Frame")
	box.Name = C.BOX_NAME
	box.AnchorPoint = CENTER_ANCHOR
	box.Position = CENTER
	box.Size = UDim2.fromScale(C.LETTER_BOX_STUDS / C.PLATE_STUDS, C.LETTER_BOX_STUDS / C.PLATE_STUDS)
	box.BackgroundTransparency = 1
	box.Parent = gui

	local label = Instance.new("TextLabel")
	label.Name = C.LETTER_NAME
	label.AnchorPoint = CENTER_ANCHOR
	label.Position = CENTER
	label.Size = UDim2.fromScale(C.LETTER_FILL_NEAR, C.LETTER_FILL_NEAR)
	label.ZIndex = C.LETTER_Z_INDEX
	label.BackgroundTransparency = 1
	label.FontFace = C.FONT
	label.TextScaled = true
	label.AutoLocalize = false
	label.Parent = box

	local stroke = Instance.new("UIStroke")
	stroke.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	stroke.Thickness = C.LETTER_STROKE_SCALE
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label

	buildShine(box)
	gui.Parent = plate
	plate.Parent = block
end

-- Turns a fresh clone of the cube template into an orb. Safe to call again:
-- a block that is already an orb is left alone.
local function build(block: Model, body: Part)
	if block:FindFirstChild(C.PLATE_NAME) then
		return
	end
	for _, child in body:GetChildren() do
		if child:IsA("SurfaceGui") then
			child:Destroy()
		end
	end
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.one * C.DIAMETER_STUDS
	body.Material = C.SHELL_MATERIAL
	body.Transparency = C.SHELL_TRANSPARENCY
	body.Reflectance = C.SHELL_REFLECTANCE
	flatten(body)
	buildLayer(block, body, C.CORE_NAME, C.CORE_DIAMETER_STUDS, C.CORE_MATERIAL)
	shapeMotes(body)
	buildHitbox(block, body)
	buildRim(block, body)
	buildGlyph(block, body)
end

-- Builds the orb if needed, then paints it. `text` is what the player
-- reads ("★" for a wildcard).
function OrbBody.apply(block: Model, body: Part, tint: Color3, text: string)
	build(block, body)
	body.Color = tint
	paintLayer(block, C.CORE_NAME, tint:Lerp(BLACK, C.CORE_DARKEN))

	local plate = block:FindFirstChild(C.PLATE_NAME)
	local label = plate and plate:FindFirstChild(C.LETTER_NAME, true)
	if label and label:IsA("TextLabel") then
		label.Text = text
		label.TextColor3 = tint:Lerp(WHITE, C.LETTER_LIGHTEN)
		local stroke = label:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = C.LETTER_STROKE_COLOR
		end
	end
end

-- Recolours and enlarges the motes. Call straight after LetterBlocks' value
-- tell has written Rate and Size: this multiplies what it finds there.
function OrbBody.styleMotes(motes: ParticleEmitter, tint: Color3)
	local peak = motes.Size.Keypoints[1].Value * C.MOTE_SIZE_SCALE
	motes.Rate *= C.MOTE_RATE_SCALE
	motes.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, peak * C.MOTE_BIRTH_SIZE),
		NumberSequenceKeypoint.new(C.MOTE_PEAK_TIME, peak),
		NumberSequenceKeypoint.new(1, 0),
	})
	motes.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, tint:Lerp(WHITE, C.MOTE_BIRTH_LIGHTEN)),
		ColorSequenceKeypoint.new(C.MOTE_MID_TIME, tint:Lerp(WHITE, C.MOTE_MID_LIGHTEN)),
		ColorSequenceKeypoint.new(1, tint),
	})
end

-- The orb's letter plate and ball, or nil while either is not in the world.
function OrbBody.find(block: Model): (BasePart?, BasePart?)
	local body = block:FindFirstChild(C.BODY_NAME)
	local plate = block:FindFirstChild(C.PLATE_NAME)
	if body and body:IsA("BasePart") and plate and plate:IsA("BasePart") then
		return plate, body
	end
	return nil, nil
end

local function letterFillFor(distanceStuds: number): number
	local alpha = math.clamp(
		(distanceStuds - C.LETTER_NEAR_STUDS) / (C.LETTER_FAR_STUDS - C.LETTER_NEAR_STUDS), 0, 1
	)
	local fill = C.LETTER_FILL_NEAR + (C.LETTER_FILL_FAR - C.LETTER_FILL_NEAR) * alpha
	return math.round(fill / C.LETTER_FILL_STEP) * C.LETTER_FILL_STEP
end

-- Turns the whole block parallel to the screen and puts the letter's plate on
-- the line between the ball and the camera, so the letter is centred on the
-- ball anywhere on screen. To the screen and not to the camera's position, or
-- the lens would stretch like a sphere. Also grows the letter with distance.
-- This is the only writer of an orb's rotation; LetterBlockAnimator moves it
-- but does not spin it. Client only, once per rendered frame.
function OrbBody.faceCamera(plate: BasePart, body: BasePart, camera: Camera)
	local toCamera = camera.CFrame.Position - body.Position
	if toCamera.Magnitude < C.MIN_FACING_DISTANCE_STUDS then
		return
	end
	local block = body.Parent
	if block and block:IsA("Model") then
		block:PivotTo(camera.CFrame.Rotation + body.Position)
	end
	-- After the pivot, which carries the plate along.
	plate.CFrame = camera.CFrame.Rotation
		+ body.Position
		+ toCamera.Unit * (body.Size.X * HALF * C.GLYPH_OFFSET_RADII)

	local label = plate:FindFirstChild(C.LETTER_NAME, true)
	if label and label:IsA("TextLabel") then
		local fill = letterFillFor(toCamera.Magnitude)
		if math.abs(label.Size.X.Scale - fill) > C.LETTER_FILL_STEP * HALF then
			label.Size = UDim2.fromScale(fill, fill)
		end
	end
end

-- The room one orb needs, at model scale 1. The hitbox rather than the
-- visible ball: two overlapping hitboxes would make a tap pop the wrong
-- letter.
function OrbBody.footprintDiameter(): number
	return C.HITBOX_DIAMETER_STUDS
end

return OrbBody
