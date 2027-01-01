--!strict

----------------------------------------------------------------------
-- HudKit
----------------------------------------------------------------------
-- The shared pieces every HUD builder assembles from, drawn once in the
-- HudTheme vocabulary so a panel on the boss bar and a panel on the
-- results card are the same panel:
--
--   HudKit.label(opts)        display text with the ink stroke
--   HudKit.styleText(label)   the same, applied to an existing label
--   HudKit.fitText(label)     shrinks to its box, on any screen
--   HudKit.iconPiece(...)     one bar or disc of an icon drawn from Frames
--   HudKit.panel(opts)        outlined, gradient, bevelled frame
--   HudKit.button(opts)       a panel that presses, in a variant
--   HudKit.slot(opts)         an empty place in a row
--   HudKit.scoreboard(opts)   LED digits on a black board (the accent)
--   HudKit.dimmer(parent)     the overlay behind a modal
--
-- Pure view code, no game state, no LocalPlayer: builds on either VM so
-- the unit suite can run it on the server.
----------------------------------------------------------------------

local TweenService = game:GetService("TweenService")

local HudTheme = require(script.Parent.HudTheme)

local HudKit = {}

-- Children of a panel draw over its face; the edge draws under it.
local Z_EDGE = 1
local Z_FACE = 2
local Z_CONTENT = 3

-- Lightened tints for the two-stop gradient over a body colour.
local GRADIENT_ROTATION = 90 -- key 0 at the top

----------------------------------------------------------------------
-- Text
----------------------------------------------------------------------

export type LabelOptions = {
	name: string?,
	text: string?,
	size: number?,
	font: Enum.Font?,
	color: Color3?,
	strokeColor: Color3?,
	-- Thickness of the outline; derived from the size when nil; 0 for none.
	stroke: number?,
	xAlign: Enum.TextXAlignment?,
	yAlign: Enum.TextYAlignment?,
	autoLocalize: boolean?,
	richText: boolean?,
	wrap: boolean?,
}

local STROKE_NAME = "InkStroke"

-- Apply the display treatment to a label that already exists: the face,
-- the size, the colour and a rounded UIStroke in ink. Replaces the label's
-- own UIStroke if it has one, so calling it twice is safe.
function HudKit.styleText(target: TextLabel | TextButton | TextBox, opts: LabelOptions?): UIStroke?
	local o: LabelOptions = opts or {}
	-- The three text classes share these properties; the checker cannot
	-- write through the union, so one cast here.
	local label = (target :: any) :: TextLabel
	label.Font = o.font or HudTheme.FONT.DISPLAY
	label.TextSize = o.size or HudTheme.TYPE.LABEL
	label.TextColor3 = o.color or HudTheme.COLOR.TEXT
	label.TextStrokeTransparency = 1
	if o.xAlign then
		label.TextXAlignment = o.xAlign
	end
	if o.yAlign then
		label.TextYAlignment = o.yAlign
	end
	if o.autoLocalize ~= nil then
		label.AutoLocalize = o.autoLocalize
	end
	if o.richText ~= nil then
		label.RichText = o.richText
	end
	if o.wrap ~= nil then
		label.TextWrapped = o.wrap
	end

	local existing = label:FindFirstChild(STROKE_NAME)
	if existing then
		existing:Destroy()
	end
	local thickness = if o.stroke ~= nil then o.stroke else HudTheme.textStrokeFor(label.TextSize)
	if thickness <= 0 then
		return nil
	end
	local stroke = Instance.new("UIStroke")
	stroke.Name = STROKE_NAME
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Color = o.strokeColor or HudTheme.COLOR.INK
	stroke.Thickness = thickness
	stroke.Parent = label
	return stroke
end

-- A new TextLabel in the display treatment, transparent background.
function HudKit.label(opts: LabelOptions?): TextLabel
	local o: LabelOptions = opts or {}
	local label = Instance.new("TextLabel")
	label.Name = o.name or "Label"
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Size = UDim2.fromScale(1, 1)
	label.Text = o.text or ""
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.ZIndex = Z_CONTENT
	HudKit.styleText(label, o)
	return label
end

-- Everything that scales `gui`, multiplied together.
local function scaleAbove(gui: GuiObject): number
	local scale = 1
	local at: Instance? = gui
	while at do
		local uiScale = at:FindFirstChildOfClass("UIScale")
		if uiScale then
			scale *= uiScale.Scale
		end
		at = at.Parent
	end
	return scale
end

-- Text that shrinks to fit its box and grows no larger than `maxSize`
-- reference pixels. A UITextSizeConstraint counts real pixels and ignores
-- UIScale, so a fixed one is too big on a small screen (and a fixed minimum
-- cuts the text there). This one follows the scale; it has no minimum.
function HudKit.fitText(label: TextLabel, maxSize: number)
	label.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	local function refresh()
		limit.MaxTextSize = math.max(1, math.round(maxSize * scaleAbove(label)))
	end
	refresh()
	limit.Parent = label
	label:GetPropertyChangedSignal("AbsoluteSize"):Connect(refresh)
	label.AncestryChanged:Connect(refresh)
end

-- One bar or disc of an icon, `offset` from the middle of `parent`. Icons are
-- drawn from Frames so there is nothing to upload.
function HudKit.iconPiece(name: string, size: Vector2, offset: Vector2, color: Color3, zIndex: number, parent: Instance): Frame
	local piece = Instance.new("Frame")
	piece.Name = name
	piece.AnchorPoint = Vector2.new(0.5, 0.5)
	piece.Position = UDim2.new(0.5, offset.X, 0.5, offset.Y)
	piece.Size = UDim2.fromOffset(size.X, size.Y)
	piece.BackgroundColor3 = color
	piece.BorderSizePixel = 0
	piece.ZIndex = zIndex
	piece.Parent = parent
	return piece
end

----------------------------------------------------------------------
-- Panel
----------------------------------------------------------------------

export type PanelOptions = {
	name: string?,
	size: UDim2?,
	variant: HudTheme.Variant?,
	-- Corner radius in pixels; HudTheme.RADIUS_PILL for a pill or circle.
	radius: (number | UDim)?,
	-- Height of the bevel below the face; 0 for a flat panel.
	edge: number?,
	-- The glossy strip along the top. On by default.
	highlight: boolean?,
	parent: Instance?,
}

export type Panel = {
	-- Register or position this. Holds the footprint.
	gui: Frame,
	-- Put content in here.
	face: Frame,
	edge: Frame,
	stroke: UIStroke,
	gradient: UIGradient,
	setVariant: (self: Panel, variant: HudTheme.Variant) -> (),
	setColors: (self: Panel, colors: HudTheme.VariantColors) -> (),
	-- Drop the face onto its edge (true) or lift it back (false).
	setPressed: (self: Panel, pressed: boolean) -> (),
	destroy: (self: Panel) -> (),
}

local function cornerFor(radius: (number | UDim)?): UDim
	if typeof(radius) == "UDim" then
		return radius
	elseif typeof(radius) == "number" then
		return UDim.new(0, radius)
	end
	return UDim.new(0, HudTheme.RADIUS.MEDIUM)
end

local function addCorner(frame: GuiObject, radius: UDim)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = frame
end

local function addInkStroke(frame: GuiObject, thickness: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Name = STROKE_NAME
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Color = HudTheme.COLOR.INK
	stroke.Thickness = thickness
	stroke.Parent = frame
	return stroke
end

function HudKit.panel(opts: PanelOptions?): Panel
	local o: PanelOptions = opts or {}
	local edgeHeight = if o.edge ~= nil then o.edge else HudTheme.EDGE.PANEL
	local radius = cornerFor(o.radius)
	local colors = HudTheme.variant(o.variant or "panel")

	local container = Instance.new("Frame")
	container.Name = o.name or "Panel"
	container.Size = o.size or UDim2.fromOffset(200, 60)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0

	local edge = Instance.new("Frame")
	edge.Name = "Edge"
	edge.AnchorPoint = Vector2.new(0, 1)
	edge.Position = UDim2.fromScale(0, 1)
	edge.Size = UDim2.new(1, 0, 1, -edgeHeight)
	edge.BackgroundColor3 = colors.edge
	edge.BorderSizePixel = 0
	edge.ZIndex = Z_EDGE
	edge.Visible = edgeHeight > 0
	addCorner(edge, radius)
	addInkStroke(edge, HudTheme.STROKE.PANEL)
	edge.Parent = container

	local face = Instance.new("Frame")
	face.Name = "Face"
	face.Size = UDim2.new(1, 0, 1, -edgeHeight)
	face.BackgroundColor3 = colors.body
	face.BorderSizePixel = 0
	face.ZIndex = Z_FACE
	addCorner(face, radius)
	local stroke = addInkStroke(face, HudTheme.STROKE.PANEL)
	face.Parent = container

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = GRADIENT_ROTATION
	gradient.Parent = face

	if o.highlight ~= false then
		local strip = Instance.new("Frame")
		strip.Name = "Highlight"
		-- On a pill or circle the corners curve away under a full-width
		-- strip, so it takes a centred fraction of the width instead.
		strip.AnchorPoint = Vector2.new(0.5, 0)
		if radius.Scale > 0 then
			strip.Position = UDim2.new(0.5, 0, 0, HudTheme.HIGHLIGHT_STRIP.INSET_Y)
			strip.Size = UDim2.new(HudTheme.HIGHLIGHT_STRIP.PILL_WIDTH_SCALE, 0, 0, HudTheme.HIGHLIGHT_STRIP.HEIGHT)
		else
			strip.Position = UDim2.new(0.5, 0, 0, HudTheme.HIGHLIGHT_STRIP.INSET_Y)
			strip.Size = UDim2.new(1, -HudTheme.HIGHLIGHT_STRIP.INSET_X * 2, 0, HudTheme.HIGHLIGHT_STRIP.HEIGHT)
		end
		strip.BackgroundColor3 = HudTheme.COLOR.HIGHLIGHT
		strip.BackgroundTransparency = HudTheme.TRANSPARENCY.HIGHLIGHT
		strip.BorderSizePixel = 0
		strip.ZIndex = Z_FACE
		addCorner(strip, UDim.new(0, HudTheme.HIGHLIGHT_STRIP.HEIGHT))
		strip.Parent = face
	end

	local panel = {
		gui = container,
		face = face,
		edge = edge,
		stroke = stroke,
		gradient = gradient,
	} :: Panel

	local pressTween: Tween? = nil

	function panel:setColors(c: HudTheme.VariantColors)
		edge.BackgroundColor3 = c.edge
		-- A UIGradient multiplies its parent's colour, so the face carries the
		-- light top and the ramp pulls the bottom down to the body colour.
		face.BackgroundColor3 = c.top
		local function ratio(body: number, top: number): number
			return if top > 0 then math.clamp(body / top, 0, 1) else 1
		end
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, Color3.new(ratio(c.body.R, c.top.R), ratio(c.body.G, c.top.G), ratio(c.body.B, c.top.B))),
		})
	end

	function panel:setVariant(variant: HudTheme.Variant)
		self:setColors(HudTheme.variant(variant))
	end

	function panel:setPressed(pressed: boolean)
		if edgeHeight <= 0 then
			return
		end
		if pressTween then
			pressTween:Cancel()
		end
		local drop = if pressed then edgeHeight - HudTheme.EDGE.PRESSED else 0
		local info = if pressed then HudTheme.TWEEN.PRESS else HudTheme.TWEEN.RELEASE
		local tween = TweenService:Create(face, info, { Position = UDim2.fromOffset(0, drop) })
		pressTween = tween
		tween:Play()
	end

	function panel:destroy()
		if pressTween then
			pressTween:Cancel()
		end
		container:Destroy()
	end

	panel:setColors(colors)
	if o.parent then
		container.Parent = o.parent
	end
	return panel
end

----------------------------------------------------------------------
-- Button
----------------------------------------------------------------------

export type ButtonOptions = {
	name: string?,
	size: UDim2?,
	variant: HudTheme.Variant?,
	text: string?,
	textSize: number?,
	radius: (number | UDim)?,
	autoLocalize: boolean?,
	parent: Instance?,
}

export type Button = {
	gui: Frame,
	panel: Panel,
	-- The press target; spans the whole footprint, edge included.
	button: TextButton,
	label: TextLabel,
	activated: RBXScriptSignal,
	setEnabled: (self: Button, enabled: boolean) -> (),
	isEnabled: (self: Button) -> boolean,
	setText: (self: Button, text: string) -> (),
	setVariant: (self: Button, variant: HudTheme.Variant) -> (),
	destroy: (self: Button) -> (),
}

function HudKit.button(opts: ButtonOptions?): Button
	local o: ButtonOptions = opts or {}
	local variant: HudTheme.Variant = o.variant or "neutral"
	local panel = HudKit.panel({
		name = o.name or "Button",
		size = o.size,
		variant = variant,
		radius = o.radius or HudTheme.RADIUS_PILL,
		edge = HudTheme.EDGE.BUTTON,
	})

	local textSize = o.textSize or HudTheme.TYPE.LABEL
	local label = HudKit.label({
		name = "Label",
		text = o.text or "",
		size = textSize,
		color = HudTheme.variant(variant).text,
		autoLocalize = o.autoLocalize,
	})
	label.Parent = panel.face

	local button = Instance.new("TextButton")
	button.Name = "Press"
	button.Size = UDim2.fromScale(1, 1)
	button.BackgroundTransparency = 1
	button.Text = ""
	button.AutoButtonColor = false
	button.ZIndex = Z_CONTENT + 1
	button.Parent = panel.gui

	local enabled = true
	local connections: { RBXScriptConnection } = {}

	table.insert(connections, button.MouseButton1Down:Connect(function()
		if enabled then
			panel:setPressed(true)
		end
	end))
	local function release()
		panel:setPressed(false)
	end
	table.insert(connections, button.MouseButton1Up:Connect(release))
	table.insert(connections, button.MouseLeave:Connect(release))

	local activatedEvent = Instance.new("BindableEvent")
	activatedEvent.Name = "Activated"
	table.insert(connections, button.Activated:Connect(function()
		if enabled then
			activatedEvent:Fire()
		end
	end))

	local handle = {
		gui = panel.gui,
		panel = panel,
		button = button,
		label = label,
		activated = activatedEvent.Event,
	} :: Button

	function handle:setEnabled(e: boolean)
		enabled = e
		if e then
			panel:setVariant(variant)
			label.TextColor3 = HudTheme.variant(variant).text
			panel.edge.Visible = true
		else
			panel:setColors({
				top = HudTheme.COLOR.DISABLED,
				body = HudTheme.COLOR.DISABLED,
				edge = HudTheme.COLOR.DISABLED,
				text = HudTheme.COLOR.DISABLED_TEXT,
			})
			label.TextColor3 = HudTheme.COLOR.DISABLED_TEXT
			panel:setPressed(false)
		end
	end

	function handle:isEnabled(): boolean
		return enabled
	end

	function handle:setText(text: string)
		label.Text = text
	end

	function handle:setVariant(v: HudTheme.Variant)
		variant = v
		if enabled then
			panel:setVariant(v)
			label.TextColor3 = HudTheme.variant(v).text
		end
	end

	function handle:destroy()
		for _, c in connections do
			c:Disconnect()
		end
		table.clear(connections)
		activatedEvent:Destroy()
		panel:destroy()
	end

	if o.parent then
		panel.gui.Parent = o.parent
	end
	return handle
end

----------------------------------------------------------------------
-- Slot
----------------------------------------------------------------------

export type SlotOptions = {
	name: string?,
	size: UDim2?,
	radius: (number | UDim)?,
}

-- An empty place in a row: see-through ink with a light rim, so a row of
-- twelve reads as "room for twelve" without twelve grey squares.
function HudKit.slot(opts: SlotOptions?): Frame
	local o: SlotOptions = opts or {}
	local slot = Instance.new("Frame")
	slot.Name = o.name or "Slot"
	slot.Size = o.size or UDim2.fromOffset(60, 60)
	slot.BackgroundColor3 = HudTheme.COLOR.SLOT
	slot.BackgroundTransparency = HudTheme.TRANSPARENCY.SLOT
	slot.BorderSizePixel = 0
	addCorner(slot, cornerFor(o.radius or HudTheme.RADIUS.SMALL))
	local rim = Instance.new("UIStroke")
	rim.Name = "Rim"
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Color = HudTheme.COLOR.SLOT_RIM
	rim.Transparency = HudTheme.TRANSPARENCY.SLOT_RIM
	rim.Thickness = HudTheme.STROKE.THIN
	rim.Parent = slot
	return slot
end

----------------------------------------------------------------------
-- Scoreboard
----------------------------------------------------------------------

export type ScoreboardOptions = {
	name: string?,
	size: UDim2?,
	caption: string?,
	text: string?,
	textSize: number?,
	autoLocalize: boolean?,
	parent: Instance?,
}

export type Scoreboard = {
	gui: Frame,
	board: Frame,
	value: TextLabel,
	caption: TextLabel?,
	glow: UIStroke,
	setText: (self: Scoreboard, text: string) -> (),
	setColor: (self: Scoreboard, color: Color3) -> (),
	destroy: (self: Scoreboard) -> (),
}

local CAPTION_HEIGHT = 18
local BEZEL = 4

-- The gym accent: amber digits on a black board with a bezel. For the
-- round timer and the duel score only.
function HudKit.scoreboard(opts: ScoreboardOptions?): Scoreboard
	local o: ScoreboardOptions = opts or {}

	local container = Instance.new("Frame")
	container.Name = o.name or "Scoreboard"
	container.Size = o.size or UDim2.fromOffset(160, 64)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0

	-- One UIStroke renders per object, so the ink outline sits on the
	-- container and the bezel on a board inset by its own thickness.
	addCorner(container, UDim.new(0, HudTheme.RADIUS.SMALL))
	addInkStroke(container, HudTheme.STROKE.PANEL)

	local board = Instance.new("Frame")
	board.Name = "Board"
	board.AnchorPoint = Vector2.new(0.5, 0.5)
	board.Position = UDim2.fromScale(0.5, 0.5)
	board.Size = UDim2.new(1, -BEZEL * 2, 1, -BEZEL * 2)
	board.BackgroundColor3 = HudTheme.COLOR.LED_BOARD
	board.BorderSizePixel = 0
	board.ZIndex = Z_FACE
	addCorner(board, UDim.new(0, HudTheme.RADIUS.SMALL - BEZEL))
	local bezel = Instance.new("UIStroke")
	bezel.Name = "Bezel"
	bezel.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	bezel.Color = HudTheme.COLOR.LED_BEZEL
	bezel.Thickness = BEZEL
	bezel.Parent = board
	board.Parent = container

	local caption: TextLabel? = nil
	if o.caption and o.caption ~= "" then
		local cap = HudKit.label({
			name = "Caption",
			text = o.caption,
			font = HudTheme.FONT.BODY,
			size = HudTheme.TYPE.CAPTION,
			color = HudTheme.COLOR.LED_CAPTION,
			stroke = 0,
			autoLocalize = o.autoLocalize,
		})
		cap.Size = UDim2.new(1, 0, 0, CAPTION_HEIGHT)
		cap.Position = UDim2.fromOffset(0, BEZEL)
		cap.Parent = board
		caption = cap
	end

	local value = HudKit.label({
		name = "Value",
		text = o.text or "",
		font = HudTheme.FONT.SCOREBOARD,
		size = o.textSize or HudTheme.TYPE.HEADLINE,
		color = HudTheme.COLOR.LED,
		stroke = 0,
		autoLocalize = false,
	})
	local top = if caption then CAPTION_HEIGHT + BEZEL else 0
	value.Position = UDim2.fromOffset(0, top)
	value.Size = UDim2.new(1, 0, 1, -top)
	value.Parent = board

	local glow = Instance.new("UIStroke")
	glow.Name = "Glow"
	glow.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	glow.LineJoinMode = Enum.LineJoinMode.Round
	glow.Color = HudTheme.COLOR.LED
	glow.Transparency = HudTheme.TRANSPARENCY.LED_GLOW
	glow.Thickness = HudTheme.STROKE.TEXT_SMALL
	glow.Parent = value

	local handle = {
		gui = container,
		board = board,
		value = value,
		caption = caption,
		glow = glow,
	} :: Scoreboard

	function handle:setText(text: string)
		value.Text = text
	end

	function handle:setColor(color: Color3)
		value.TextColor3 = color
		glow.Color = color
	end

	function handle:destroy()
		container:Destroy()
	end

	if o.parent then
		container.Parent = o.parent
	end
	return handle
end

----------------------------------------------------------------------
-- Dimmer
----------------------------------------------------------------------

-- The overlay behind a modal: full-screen, ink-black, half transparent.
function HudKit.dimmer(parent: Instance?): Frame
	local dim = Instance.new("Frame")
	dim.Name = "Dimmer"
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = HudTheme.COLOR.DIM
	dim.BackgroundTransparency = HudTheme.TRANSPARENCY.DIM
	dim.BorderSizePixel = 0
	if parent then
		dim.Parent = parent
	end
	return dim
end

----------------------------------------------------------------------
-- Motion
----------------------------------------------------------------------

-- Pop a panel in: from POP_IN_FROM_SCALE to full with the shared overshoot.
-- Returns the tween so a caller can wait on it.
function HudKit.popIn(target: GuiObject): Tween
	local scale = target:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Scale = HudTheme.POP_IN_FROM_SCALE
	scale.Parent = target
	local tween = TweenService:Create(scale, HudTheme.TWEEN.POP_IN, { Scale = 1 })
	tween:Play()
	return tween
end

return HudKit
