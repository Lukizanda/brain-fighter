--!strict

----------------------------------------------------------------------
-- PortalPanelBuilder
----------------------------------------------------------------------
-- View-only builder for the portal confirm panel and the floating portal
-- sign. Contains no game logic and knows nothing about arenas or queues —
-- `PortalGui` feeds it text and wires its signals. The panel's setters take a
-- finished string or a `Locale.Line`, which is translated here.
--
-- Why a panel and not a ProximityPrompt: the panel is where the queue
-- count lives (`0/2 duelling - 1 waiting`), and a prompt has nowhere to
-- put it. See `wiki/design/lobby.md` § Stage 4 detail, decision 4.
----------------------------------------------------------------------

local TweenService = game:GetService("TweenService")

local HudKit = require(script.Parent.HudKit)
local HudTheme = require(script.Parent.HudTheme)
local PortalPanelConfig = require(script.Parent.PortalPanelConfig)
local Locale = require(script.Parent.Parent.Localization.Locale)

-- A string is shown as given (already translated or formatted by the caller).
export type PanelText = string | Locale.Line

export type PortalPanel = {
	gui: Frame,
	confirmed: RBXScriptSignal,
	cancelled: RBXScriptSignal,
	soloChosen: RBXScriptSignal,
	setTitle: (self: PortalPanel, text: PanelText) -> (),
	setStatus: (self: PortalPanel, text: PanelText) -> (),
	-- One line each; an empty list hides the row.
	setNotes: (self: PortalPanel, lines: { string }) -> (),
	setPrimaryText: (self: PortalPanel, text: PanelText) -> (),
	-- nil hides the button.
	setSoloText: (self: PortalPanel, text: PanelText?) -> (),
	setCancelText: (self: PortalPanel, text: PanelText) -> (),
	setAccent: (self: PortalPanel, color: Color3) -> (),
	setShown: (self: PortalPanel, shown: boolean) -> (),
	destroy: (self: PortalPanel) -> (),
}

export type PortalSign = {
	setLabel: (self: PortalSign, text: string) -> (),
	setCounts: (self: PortalSign, text: string) -> (),
	destroy: (self: PortalSign) -> (),
}

local PortalPanelBuilder = {}

local function resolve(text: PanelText): string
	return if type(text) == "string" then text else Locale.text(text)
end

-- The panel sits in the HUD's own ScreenGui, which draws by ZIndex across
-- the whole gui: a button's parts have to be lifted over the card's face.
local CARD_CONTENT_Z = 3

local function makeButton(name: string, variant: HudTheme.Variant, text: string, order: number): HudKit.Button
	local button = HudKit.button({
		name = name,
		size = UDim2.new(1, 0, 0, PortalPanelConfig.BUTTON_HEIGHT),
		variant = variant,
		text = text,
		textSize = PortalPanelConfig.BUTTON_TEXT_SIZE,
	})
	button.gui.LayoutOrder = order
	for _, part in button.gui:GetDescendants() do
		if part:IsA("GuiObject") then
			part.ZIndex += CARD_CONTENT_Z
		end
	end
	return button
end

local function newRow(name: string, font: Enum.Font, size: number, color: Color3, stroke: number?): TextLabel
	return HudKit.label({ name = name, font = font, size = size, color = color, stroke = stroke })
end

function PortalPanelBuilder.build(): PortalPanel
	local card = HudKit.panel({
		name = "PortalPanel",
		variant = "card",
		radius = PortalPanelConfig.CORNER_RADIUS,
		size = PortalPanelConfig.SIZE,
		highlight = false,
	})
	local container = card.gui
	container.Position = PortalPanelConfig.POSITION
	container.AnchorPoint = PortalPanelConfig.ANCHOR
	container.Visible = false
	local scale = Instance.new("UIScale")
	scale.Scale = HudTheme.POP_IN_FROM_SCALE
	scale.Parent = container

	local accent = Instance.new("Frame")
	accent.Name = "Accent"
	accent.AnchorPoint = Vector2.new(0.5, 0)
	accent.Position = UDim2.new(0.5, 0, 0, PortalPanelConfig.ACCENT_INSET.Y.Offset)
	accent.Size = UDim2.new(1, -PortalPanelConfig.ACCENT_INSET.X.Offset, 0, PortalPanelConfig.ACCENT_HEIGHT)
	accent.BackgroundColor3 = PortalPanelConfig.ACCENT_COLOR
	accent.BorderSizePixel = 0
	accent.ZIndex = CARD_CONTENT_Z
	Instance.new("UICorner", accent).CornerRadius = HudTheme.RADIUS_PILL
	accent.Parent = card.face

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.ZIndex = CARD_CONTENT_Z
	content.Parent = card.face

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = PortalPanelConfig.PADDING_Y
	padding.PaddingBottom = PortalPanelConfig.PADDING_Y
	padding.PaddingLeft = PortalPanelConfig.PADDING_X
	padding.PaddingRight = PortalPanelConfig.PADDING_X
	padding.Parent = content

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, PortalPanelConfig.BUTTON_GAP)
	layout.Parent = content

	local title = newRow("Title", HudTheme.FONT.DISPLAY, PortalPanelConfig.TITLE_TEXT_SIZE, PortalPanelConfig.TITLE_COLOR, nil)
	title.Size = UDim2.new(1, 0, 0, PortalPanelConfig.TITLE_HEIGHT)
	title.LayoutOrder = PortalPanelConfig.ORDER.TITLE
	title.Parent = content

	local status = newRow("Status", PortalPanelConfig.STATUS_FONT, PortalPanelConfig.STATUS_TEXT_SIZE, PortalPanelConfig.STATUS_COLOR, 0)
	status.Size = UDim2.new(1, 0, 0, PortalPanelConfig.STATUS_HEIGHT)
	status.LayoutOrder = PortalPanelConfig.ORDER.STATUS
	status.Parent = content

	local notes = newRow("Notes", PortalPanelConfig.NOTES_FONT, PortalPanelConfig.NOTES_TEXT_SIZE, PortalPanelConfig.NOTES_COLOR, 0)
	notes.Visible = false
	notes.LayoutOrder = PortalPanelConfig.ORDER.NOTES
	notes.Parent = content

	local primary = makeButton("Primary", "primary", Locale.text(PortalPanelConfig.PRIMARY_LABEL), PortalPanelConfig.ORDER.PRIMARY)
	primary.gui.Parent = content

	local solo = makeButton("Solo", "primary", Locale.text(PortalPanelConfig.SOLO_LABEL), PortalPanelConfig.ORDER.SOLO)
	solo.gui.Visible = false
	solo.gui.Parent = content

	local cancel = makeButton("Cancel", "neutral", Locale.text(PortalPanelConfig.CANCEL_LABEL), PortalPanelConfig.ORDER.CANCEL)
	cancel.gui.Parent = content

	local panel = {} :: PortalPanel
	local activeTween: Tween? = nil
	local activeCompleted: RBXScriptConnection? = nil

	-- `Tween:Cancel()` re-fires `Completed` — with `Cancelled`, and even on a
	-- tween that already finished naturally. Dropping the listener before the
	-- cancel is what keeps a stale tween from talking after its turn is over.
	local function clearActiveTween()
		if activeCompleted then
			activeCompleted:Disconnect()
			activeCompleted = nil
		end
		if activeTween then
			activeTween:Cancel()
			activeTween = nil
		end
	end

	panel.gui = container
	panel.confirmed = primary.activated
	panel.cancelled = cancel.activated
	panel.soloChosen = solo.activated

	local notesHeight = 0
	local function fitHeight()
		local added = if notesHeight > 0 then notesHeight + PortalPanelConfig.BUTTON_GAP else 0
		if solo.gui.Visible then
			added += PortalPanelConfig.BUTTON_HEIGHT + PortalPanelConfig.BUTTON_GAP
		end
		container.Size = PortalPanelConfig.SIZE + UDim2.fromOffset(0, added)
	end

	function panel:setTitle(text: PanelText)
		title.Text = resolve(text)
	end

	function panel:setStatus(text: PanelText)
		status.Text = resolve(text)
	end

	function panel:setNotes(lines: { string })
		notesHeight = #lines * PortalPanelConfig.NOTES_LINE_HEIGHT
		notes.Text = table.concat(lines, "\n")
		notes.Size = UDim2.new(1, 0, 0, notesHeight)
		notes.Visible = notesHeight > 0
		fitHeight()
	end

	function panel:setSoloText(text: PanelText?)
		solo.gui.Visible = text ~= nil
		if text ~= nil then
			solo:setText(resolve(text))
		end
		fitHeight()
	end

	function panel:setPrimaryText(text: PanelText)
		primary:setText(resolve(text))
	end

	function panel:setCancelText(text: PanelText)
		cancel:setText(resolve(text))
	end

	function panel:setAccent(color: Color3)
		accent.BackgroundColor3 = color
	end

	-- Pops rather than snapping, and sets Visible first on the way in so the
	-- tween has something to act on. Asking for a panel already up changes
	-- nothing. HudGate owns the *policy* half of visibility; this is the
	-- proximity half, and they compose because the gate ANDs over the owner's
	-- intent.
	function panel:setShown(shown: boolean)
		clearActiveTween()
		if shown then
			if not container.Visible then
				scale.Scale = HudTheme.POP_IN_FROM_SCALE
			end
			container.Visible = true
		end
		local info = if shown
			then HudTheme.TWEEN.POP_IN
			else TweenInfo.new(PortalPanelConfig.TWEEN_SEC, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local tween = TweenService:Create(scale, info, { Scale = if shown then 1 else HudTheme.POP_IN_FROM_SCALE })
		activeTween = tween
		if not shown then
			-- Only a shrink that ran to the end means "hidden". A `Cancelled` fire
			-- means someone asked for the panel back, and the guard below is the
			-- whole bug: the re-fire lands deferred, just after `Visible = true`
			-- and just before the show tween has moved, so the old handler hid a
			-- panel that was on its way in. Stepping off a portal and back on then
			-- showed nothing.
			activeCompleted = tween.Completed:Connect(function(state: Enum.PlaybackState)
				if state ~= Enum.PlaybackState.Completed then
					return
				end
				container.Visible = false
			end)
		end
		tween:Play()
	end

	function panel:destroy()
		clearActiveTween()
		primary:destroy()
		solo:destroy()
		cancel:destroy()
		card:destroy()
	end

	return panel
end

local function buildMountedGui(portal: BasePart, heightStuds: number, mount: Vector3, scale: number): (SurfaceGui, Instance)
	local plate = Instance.new("Part")
	plate.Name = "PortalSignPlate"
	plate.Anchored = true
	plate.CanCollide = false
	plate.CanQuery = false
	plate.CanTouch = false
	plate.CastShadow = false
	plate.Transparency = 1
	plate.Size = PortalPanelConfig.MOUNTED_SIGN_SIZE_STUDS * Vector3.new(scale, scale, 1)
	plate.CFrame = CFrame.lookAlong(portal.Position + mount + Vector3.yAxis * heightStuds, mount.Unit)

	local surface = Instance.new("SurfaceGui")
	surface.Name = "PortalSign"
	surface.Face = Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	-- The same pixels on a smaller plate, so the outline shrinks with the text.
	surface.PixelsPerStud = PortalPanelConfig.MOUNTED_SIGN_PIXELS_PER_STUD / scale
	surface.MaxDistance = PortalPanelConfig.SIGN_MAX_DISTANCE
	surface.LightInfluence = 0
	surface.Parent = plate

	plate.Parent = portal
	return surface, plate
end

local function buildTurningGui(portal: BasePart, heightStuds: number): BillboardGui
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "PortalSign"
	billboard.Adornee = portal
	billboard.Size = PortalPanelConfig.SIGN_SIZE
	billboard.StudsOffsetWorldSpace = Vector3.new(0, heightStuds, 0)
	billboard.StudsOffset = Vector3.new(0, 0, PortalPanelConfig.SIGN_TOWARD_CAMERA_STUDS)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = PortalPanelConfig.SIGN_MAX_DISTANCE
	billboard.LightInfluence = 0
	billboard.Parent = portal
	return billboard
end

local function newSignRow(name: string, color: Color3, heightFraction: number, order: number, mounted: boolean): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Size = UDim2.new(1, 0, heightFraction, 0)
	label.BackgroundTransparency = 1
	label.Text = ""
	label.TextScaled = true
	label.LayoutOrder = order
	local stroke = HudKit.styleText(label, { color = color, stroke = PortalPanelConfig.MOUNTED_SIGN_OUTLINE_THICKNESS })
	-- A turning sign is drawn at whatever size the distance gives it.
	if stroke and not mounted then
		stroke.StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize
		stroke.Thickness = PortalPanelConfig.SIGN_OUTLINE_RATIO
	end
	return label
end

-- Floating world-space sign above a portal pad. World-space, so it is not
-- a HUD element and carries no HudGate policy — it is culled by distance
-- like any other part of the scene.
--
-- With `mount` the sign hangs flat, that far from the portal and facing that
-- way, at `scale` of its full size. Without it the sign turns to the camera,
-- which suits a pad in the open.
function PortalPanelBuilder.buildSign(portal: BasePart, heightStuds: number, mount: Vector3?, scale: number?): PortalSign
	local gui: Instance
	local root: Instance
	if mount then
		gui, root = buildMountedGui(portal, heightStuds, mount, scale or 1)
	else
		gui = buildTurningGui(portal, heightStuds)
		root = gui
	end

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = gui

	local mounted = mount ~= nil
	local label = newSignRow("Label", PortalPanelConfig.SIGN_LABEL_COLOR,
		PortalPanelConfig.SIGN_LABEL_HEIGHT_FRACTION, PortalPanelConfig.SIGN_ORDER.LABEL, mounted)
	label.Parent = gui

	local counts = newSignRow("Counts", PortalPanelConfig.SIGN_COUNT_COLOR,
		PortalPanelConfig.SIGN_COUNT_HEIGHT_FRACTION, PortalPanelConfig.SIGN_ORDER.COUNTS, mounted)
	counts.Parent = gui

	local sign = {} :: PortalSign

	function sign:setLabel(text: string)
		label.Text = text
	end

	function sign:setCounts(text: string)
		counts.Text = text
	end

	function sign:destroy()
		root:Destroy()
	end

	return sign
end

return PortalPanelBuilder
