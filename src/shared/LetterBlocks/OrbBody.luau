--!strict

----------------------------------------------------------------------
-- OrbBody
----------------------------------------------------------------------
-- The sphere look for a letter block (GameConfig.BLOCK_STYLE = "orb"):
-- a small glass ball with a glowing core in the mana colour, an ink rim
-- and one glyph that always faces the camera, in place of the cube and its
-- six lettered faces.
--
-- Why one camera-facing glyph: a cube has to be big enough for a letter
-- to survive being seen at an angle, and because it tumbles, N/Z and M/W
-- can be read as each other. A glyph that never turns away stays legible
-- on a much smaller body.
--
-- The body keeps the name "Cube", because the animator, the tow tether
-- and the tests all find a block's visible part by that name.
--
-- Sizes here are at model scale 1. Model:ScaleTo scales the parts and the
-- BillboardGui's stud size and offset (measured 2026-12-29), so nothing
-- here multiplies by BLOCK_SCALE.
----------------------------------------------------------------------

local OrbConstants = require(script.Parent.OrbConstants)

local C = OrbConstants
local BLACK = Color3.new(0, 0, 0)
local WHITE = Color3.new(1, 1, 1)
local CENTER = UDim2.fromScale(0.5, 0.5)
local CENTER_ANCHOR = Vector2.new(0.5, 0.5)
local HALF = 0.5
local FULLY_ROUND = UDim.new(0.5, 0)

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
	layer.Parent = block
end

local function buildShine(gui: BillboardGui)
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

	shine.Parent = gui
end

local function buildRim(body: BasePart)
	local gui = Instance.new("BillboardGui")
	gui.Name = C.RIM_GUI_NAME
	local box = C.RIM_DIAMETER_STUDS * C.RIM_BOX_RATIO
	gui.Size = UDim2.fromScale(box, box)
	gui.LightInfluence = 0
	gui.ClipsDescendants = false
	gui.Active = false

	local ink = Instance.new("Frame")
	ink.Name = C.RIM_INK_NAME
	ink.AnchorPoint = CENTER_ANCHOR
	ink.Position = CENTER
	ink.Size = UDim2.fromScale(1 / C.RIM_BOX_RATIO, 1 / C.RIM_BOX_RATIO)
	ink.BackgroundColor3 = C.RIM_COLOR
	ink.BorderSizePixel = 0

	local corner = Instance.new("UICorner")
	corner.CornerRadius = FULLY_ROUND
	corner.Parent = ink

	ink.Parent = gui
	gui.Parent = body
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

local function buildGlyph(body: BasePart)
	local gui = Instance.new("BillboardGui")
	gui.Name = C.GLYPH_GUI_NAME
	gui.Size = UDim2.fromScale(C.LETTER_BOX_STUDS, C.LETTER_BOX_STUDS)
	-- Drawn in front of the ball rather than AlwaysOnTop: a letter must
	-- stay hidden behind walls and behind nearer orbs. This offset is only
	-- right at the centre of the screen; faceCamera corrects it per frame.
	gui.StudsOffset = Vector3.new(0, 0, body.Size.X * HALF * C.GLYPH_OFFSET_RADII)
	-- Unlit, so a letter reads the same in the gym and the dusk arena.
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	-- The letter outgrows the box at range.
	gui.ClipsDescendants = false
	-- Clicks go to the world ray in BlockTapController, never to the gui.
	gui.Active = false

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
	label.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
	stroke.Thickness = C.LETTER_STROKE_SCALE
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label

	buildShine(gui)
	gui.Parent = body
end

-- Turns a fresh clone of the cube template into an orb. Safe to call again:
-- a block that is already an orb is left alone.
local function build(block: Model, body: Part)
	if body:FindFirstChild(C.GLYPH_GUI_NAME) then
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
	buildLayer(block, body, C.CORE_NAME, C.CORE_DIAMETER_STUDS, C.CORE_MATERIAL)
	shapeMotes(body)
	buildHitbox(block, body)
	buildRim(body)
	buildGlyph(body)
end

-- Builds the orb if needed, then paints it. `text` is what the player
-- reads ("★" for a wildcard).
function OrbBody.apply(block: Model, body: Part, tint: Color3, text: string)
	build(block, body)
	body.Color = tint
	paintLayer(block, C.CORE_NAME, tint:Lerp(BLACK, C.CORE_DARKEN))

	local gui = body:FindFirstChild(C.GLYPH_GUI_NAME)
	local label = gui and gui:FindFirstChild(C.LETTER_NAME)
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

-- The orb's glyph and ball, or nil while either is not in the world.
function OrbBody.find(block: Model): (BillboardGui?, BasePart?)
	local body = block:FindFirstChild(C.BODY_NAME)
	local gui = body and body:FindFirstChild(C.GLYPH_GUI_NAME)
	if body and body:IsA("BasePart") and gui and gui:IsA("BillboardGui") then
		return gui, body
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

export type RimShape = {
	-- Studs on the screen-parallel plane through the ball's centre.
	radial: number, -- full width along the line from screen centre
	tangential: number, -- full width across it
	shift: number, -- how far the outline's centre sits outward of the ball's
	outward: Vector2, -- unit direction away from screen centre, y up
}

-- The outline a ball of `radius` has on screen, with its centre at
-- `position` in camera space. Away from the middle of the screen it is an
-- ellipse stretched outward, and a plain circle left the ball sticking out
-- of its rim (seen 2027-01-02). Nil when the ball is not wholly in front.
function OrbBody.rimShape(position: Vector3, radius: number): RimShape?
	local depth = -position.Z
	local distance = position.Magnitude
	if depth <= 0 or distance <= radius then
		return nil
	end
	local cosAxis = depth / distance
	local sinBall = radius / distance
	local spread = cosAxis * cosAxis - sinBall * sinBall
	if spread <= 0 then
		return nil
	end
	local lateral = Vector2.new(position.X, position.Y)
	local offAxis = lateral.Magnitude
	return {
		radial = 2 * depth * sinBall * math.sqrt(1 - sinBall * sinBall) / spread,
		tangential = 2 * depth * sinBall / math.sqrt(spread),
		shift = offAxis * sinBall * sinBall / spread,
		outward = if offAxis > 0 then lateral / offAxis else Vector2.xAxis,
	}
end

local function movedEnough(from: UDim2, to: UDim2): boolean
	return math.abs(from.X.Scale - to.X.Scale) > C.RIM_WRITE_STEP
		or math.abs(from.Y.Scale - to.Y.Scale) > C.RIM_WRITE_STEP
end

local function shapeRim(body: BasePart, camera: Camera)
	local gui = body:FindFirstChild(C.RIM_GUI_NAME)
	local ink = gui and gui:FindFirstChild(C.RIM_INK_NAME)
	if not (gui and gui:IsA("BillboardGui") and ink and ink:IsA("Frame")) then
		return
	end
	-- Read from the gui, which the spawn-in grows with the block.
	local box = gui.Size.X.Scale
	local shape = OrbBody.rimShape(
		camera.CFrame:PointToObjectSpace(body.Position),
		box / C.RIM_BOX_RATIO * HALF
	)
	if not shape then
		return
	end
	local size = UDim2.fromScale(shape.radial / box, shape.tangential / box)
	local shift = shape.outward * (shape.shift / box)
	local position = UDim2.fromScale(HALF + shift.X, HALF - shift.Y)
	local rotation = math.deg(math.atan2(-shape.outward.Y, shape.outward.X))
	-- A turn only shows once the disc is longer than it is wide.
	local stretch = math.abs(size.X.Scale - size.Y.Scale)
	local turn = math.abs(math.rad(rotation - ink.Rotation)) * stretch
	if movedEnough(ink.Size, size) or movedEnough(ink.Position, position) or turn > C.RIM_WRITE_STEP then
		ink.Size = size
		ink.Position = position
		ink.Rotation = rotation
	end
end

-- Moves the glyph onto the line between the ball and the camera.
-- StudsOffset runs along the camera's look direction, so a fixed offset
-- slides the letter off the ball toward the edges of the screen (seen
-- 2026-12-29). Also grows the letter with distance and fits the
-- ink rim to the ball. Client only, once per rendered frame.
function OrbBody.faceCamera(gui: BillboardGui, body: BasePart, camera: Camera)
	local toCamera = camera.CFrame.Position - body.Position
	if toCamera.Magnitude < C.MIN_FACING_DISTANCE_STUDS then
		return
	end
	gui.StudsOffset = camera.CFrame:VectorToObjectSpace(toCamera.Unit)
		* (body.Size.X * HALF * C.GLYPH_OFFSET_RADII)
	shapeRim(body, camera)

	local label = gui:FindFirstChild(C.LETTER_NAME)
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
