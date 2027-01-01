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

local PortalPanelConfig = require(script.Parent.PortalPanelConfig)
local Locale = require(script.Parent.Parent.Localization.Locale)

-- A string is shown as given (already translated or formatted by the caller).
export type PanelText = string | Locale.Line

export type PortalPanel = {
	gui: Frame,
	confirmed: RBXScriptSignal,
	cancelled: RBXScriptSignal,
	setTitle: (self: PortalPanel, text: PanelText) -> (),
	setStatus: (self: PortalPanel, text: PanelText) -> (),
	-- One line each; an empty list hides the row.
	setNotes: (self: PortalPanel, lines: { string }) -> (),
	setPrimaryText: (self: PortalPanel, text: PanelText) -> (),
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

local function makeButton(name: string, fill: Color3, textColor: Color3, text: string, order: number): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.Size = UDim2.new(1, 0, 0, PortalPanelConfig.BUTTON_HEIGHT)
	button.BackgroundColor3 = fill
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Font = PortalPanelConfig.BUTTON_FONT
	button.TextSize = PortalPanelConfig.BUTTON_TEXT_SIZE
	button.TextColor3 = textColor
	button.Text = text
	button.LayoutOrder = order

	local corner = Instance.new("UICorner")
	corner.CornerRadius = PortalPanelConfig.BUTTON_CORNER
	corner.Parent = button

	return button
end

function PortalPanelBuilder.build(): PortalPanel
	local container = Instance.new("Frame")
	container.Name = "PortalPanel"
	container.Size = PortalPanelConfig.SIZE
	container.Position = PortalPanelConfig.POSITION
	container.AnchorPoint = PortalPanelConfig.ANCHOR
	container.BackgroundColor3 = PortalPanelConfig.FILL_COLOR
	container.BackgroundTransparency = PortalPanelConfig.FILL_TRANSPARENCY
	container.BorderSizePixel = 0
	container.Visible = false

	local corner = Instance.new("UICorner")
	corner.CornerRadius = PortalPanelConfig.CORNER_RADIUS
	corner.Parent = container

	local stroke = Instance.new("UIStroke")
	stroke.Color = PortalPanelConfig.BORDER_COLOR
	stroke.Thickness = PortalPanelConfig.BORDER_THICKNESS
	stroke.Transparency = PortalPanelConfig.BORDER_TRANSPARENCY
	stroke.Parent = container

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = PortalPanelConfig.PADDING
	padding.PaddingBottom = PortalPanelConfig.PADDING
	padding.PaddingLeft = PortalPanelConfig.PADDING
	padding.PaddingRight = PortalPanelConfig.PADDING
	padding.Parent = container

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, PortalPanelConfig.BUTTON_GAP)
	layout.Parent = container

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0, PortalPanelConfig.TITLE_HEIGHT)
	title.BackgroundTransparency = 1
	title.Font = PortalPanelConfig.TITLE_FONT
	title.TextSize = PortalPanelConfig.TITLE_TEXT_SIZE
	title.TextColor3 = PortalPanelConfig.TITLE_COLOR
	title.Text = ""
	title.LayoutOrder = PortalPanelConfig.ORDER.TITLE
	title.Parent = container

	local status = Instance.new("TextLabel")
	status.Name = "Status"
	status.Size = UDim2.new(1, 0, 0, PortalPanelConfig.STATUS_HEIGHT)
	status.BackgroundTransparency = 1
	status.Font = PortalPanelConfig.STATUS_FONT
	status.TextSize = PortalPanelConfig.STATUS_TEXT_SIZE
	status.TextColor3 = PortalPanelConfig.STATUS_COLOR
	status.Text = ""
	status.LayoutOrder = PortalPanelConfig.ORDER.STATUS
	status.Parent = container

	local notes = Instance.new("TextLabel")
	notes.Name = "Notes"
	notes.BackgroundTransparency = 1
	notes.Font = PortalPanelConfig.NOTES_FONT
	notes.TextSize = PortalPanelConfig.NOTES_TEXT_SIZE
	notes.TextColor3 = PortalPanelConfig.NOTES_COLOR
	notes.Text = ""
	notes.Visible = false
	notes.LayoutOrder = PortalPanelConfig.ORDER.NOTES
	notes.Parent = container

	local primary = makeButton("Primary", PortalPanelConfig.PRIMARY_COLOR,
		PortalPanelConfig.PRIMARY_TEXT, Locale.text(PortalPanelConfig.PRIMARY_LABEL), PortalPanelConfig.ORDER.PRIMARY)
	primary.Parent = container

	local cancel = makeButton("Cancel", PortalPanelConfig.CANCEL_COLOR,
		PortalPanelConfig.CANCEL_TEXT, Locale.text(PortalPanelConfig.CANCEL_LABEL), PortalPanelConfig.ORDER.CANCEL)
	cancel.Parent = container

	local panel = {} :: PortalPanel
	local activeTween: Tween? = nil
	local activeCompleted: RBXScriptConnection? = nil

	-- `Tween:Cancel()` re-fires `Completed` — with `Cancelled`, and even on a
	-- tween that already finished naturally. Dropping the listener before the
	-- cancel is what keeps a stale fade from talking after its turn is over.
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
	panel.confirmed = primary.Activated
	panel.cancelled = cancel.Activated

	function panel:setTitle(text: PanelText)
		title.Text = resolve(text)
	end

	function panel:setStatus(text: PanelText)
		status.Text = resolve(text)
	end

	function panel:setNotes(lines: { string })
		local height = #lines * PortalPanelConfig.NOTES_LINE_HEIGHT
		local shown = height > 0
		notes.Text = table.concat(lines, "\n")
		notes.Size = UDim2.new(1, 0, 0, height)
		notes.Visible = shown
		local added = if shown then height + PortalPanelConfig.BUTTON_GAP else 0
		container.Size = PortalPanelConfig.SIZE + UDim2.fromOffset(0, added)
	end

	function panel:setPrimaryText(text: PanelText)
		primary.Text = resolve(text)
	end

	function panel:setCancelText(text: PanelText)
		cancel.Text = resolve(text)
	end

	function panel:setAccent(color: Color3)
		primary.BackgroundColor3 = color
	end

	-- Fades rather than snapping, but sets Visible first on the way in so
	-- the fade has something to act on. HudGate owns the *policy* half of
	-- visibility; this is the proximity half, and they compose because the
	-- gate ANDs over the owner's intent.
	function panel:setShown(shown: boolean)
		clearActiveTween()
		if shown then
			container.Visible = true
		end
		local goal = { BackgroundTransparency = shown and PortalPanelConfig.FILL_TRANSPARENCY or 1 }
		local tween = TweenService:Create(container,
			TweenInfo.new(PortalPanelConfig.TWEEN_SEC, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
		activeTween = tween
		if not shown then
			-- Only a fade that ran to the end means "hidden". A `Cancelled` fire
			-- means someone asked for the panel back, and the guard below is the
			-- whole bug: the re-fire lands deferred, just after `Visible = true`
			-- and just before the show tween has moved transparency off 1, so the
			-- old handler hid a panel that was on its way in. Stepping off a
			-- portal and back on then showed nothing.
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
		container:Destroy()
	end

	return panel
end

local function buildMountedGui(portal: BasePart, heightStuds: number, mount: Vector3): (SurfaceGui, Instance)
	local plate = Instance.new("Part")
	plate.Name = "PortalSignPlate"
	plate.Anchored = true
	plate.CanCollide = false
	plate.CanQuery = false
	plate.CanTouch = false
	plate.CastShadow = false
	plate.Transparency = 1
	plate.Size = PortalPanelConfig.MOUNTED_SIGN_SIZE_STUDS
	plate.CFrame = CFrame.lookAlong(portal.Position + mount + Vector3.yAxis * heightStuds, mount.Unit)

	local surface = Instance.new("SurfaceGui")
	surface.Name = "PortalSign"
	surface.Face = Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = PortalPanelConfig.MOUNTED_SIGN_PIXELS_PER_STUD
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

-- Replaces a label's own hairline outline with one that reads across the hub.
local function thickenOutline(label: TextLabel)
	label.TextStrokeTransparency = 1
	local stroke = Instance.new("UIStroke")
	stroke.Color = PortalPanelConfig.MOUNTED_SIGN_OUTLINE_COLOR
	stroke.Thickness = PortalPanelConfig.MOUNTED_SIGN_OUTLINE_THICKNESS
	stroke.Parent = label
end

-- Floating world-space sign above a portal pad. World-space, so it is not
-- a HUD element and carries no HudGate policy — it is culled by distance
-- like any other part of the scene.
--
-- With `mount` the sign hangs flat, that far from the portal and facing that
-- way. Without it the sign turns to the camera, which suits a pad in the open.
function PortalPanelBuilder.buildSign(portal: BasePart, heightStuds: number, mount: Vector3?): PortalSign
	local gui: Instance
	local root: Instance
	if mount then
		gui, root = buildMountedGui(portal, heightStuds, mount)
	else
		gui = buildTurningGui(portal, heightStuds)
		root = gui
	end

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = gui

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.new(1, 0, PortalPanelConfig.SIGN_LABEL_HEIGHT_FRACTION, 0)
	label.BackgroundTransparency = 1
	label.Font = PortalPanelConfig.TITLE_FONT
	label.TextScaled = true
	label.TextColor3 = PortalPanelConfig.SIGN_LABEL_COLOR
	label.TextStrokeTransparency = PortalPanelConfig.SIGN_LABEL_STROKE_TRANSPARENCY
	label.Text = ""
	label.LayoutOrder = PortalPanelConfig.SIGN_ORDER.LABEL
	label.Parent = gui

	local counts = Instance.new("TextLabel")
	counts.Name = "Counts"
	counts.Size = UDim2.new(1, 0, PortalPanelConfig.SIGN_COUNT_HEIGHT_FRACTION, 0)
	counts.BackgroundTransparency = 1
	counts.Font = PortalPanelConfig.STATUS_FONT
	counts.TextScaled = true
	counts.TextColor3 = PortalPanelConfig.SIGN_COUNT_COLOR
	counts.TextStrokeTransparency = PortalPanelConfig.SIGN_COUNT_STROKE_TRANSPARENCY
	counts.Text = ""
	counts.LayoutOrder = PortalPanelConfig.SIGN_ORDER.COUNTS
	counts.Parent = gui

	if mount then
		thickenOutline(label)
		thickenOutline(counts)
	end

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
