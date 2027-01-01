--!strict

----------------------------------------------------------------------
-- BossWarningBuilder
----------------------------------------------------------------------
-- View only: the card that names the boss's coming attack and the pointer to
-- a boss out of view. BossWarningGui says what, when and where, and owns the
-- sounds.
----------------------------------------------------------------------

local BossWarningConfig = require(script.Parent.BossWarningConfig)
local HudKit = require(script.Parent.HudKit)

export type BossWarning = {
	screenGui: ScreenGui,
	show: (self: BossWarning, attack: BossWarningConfig.AttackWarning, isTarget: boolean) -> (),
	hide: (self: BossWarning) -> (),
	-- 1 = just announced, 0 = it lands now.
	setTimeLeft: (self: BossWarning, fraction: number) -> (),
	setCardScale: (self: BossWarning, scale: number) -> (),
	-- The card's upper edge, in the HUD's own pixels.
	setCardTop: (self: BossWarning, top: number) -> (),
	-- `position` in shares of the screen; `bearing` in degrees clockwise from
	-- straight ahead. Nil hides it.
	setPointer: (self: BossWarning, position: Vector2?, bearing: number, scale: number) -> (),
	destroy: (self: BossWarning) -> (),
}

local C = BossWarningConfig
local CENTRE = Vector2.new(0.5, 0.5)
local ROUND = UDim.new(0.5, 0)
-- Above the card panel's face.
local CONTENT_Z = 3

local BossWarningBuilder = {}

local function corner(radius: UDim, parent: GuiObject)
	local uiCorner = Instance.new("UICorner")
	uiCorner.CornerRadius = radius
	uiCorner.Parent = parent
end

local function stroke(thickness: number, parent: GuiObject): UIStroke
	local uiStroke = Instance.new("UIStroke")
	uiStroke.Thickness = thickness
	uiStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	uiStroke.Parent = parent
	return uiStroke
end

local function label(name: string, size: UDim2, position: UDim2, font: Enum.Font, parent: GuiObject): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.Text = ""
	text.Size = size
	text.Position = position
	text.BackgroundTransparency = 1
	text.Font = font
	text.TextScaled = true
	text.TextColor3 = C.ADVICE_COLOR
	text.Parent = parent
	return text
end

-- An icon in the middle of a pale disc.
local function iconOn(disc: GuiObject): TextLabel
	local icon = label("Icon", UDim2.fromScale(C.ICON_SHARE, C.ICON_SHARE), UDim2.fromScale(CENTRE.X, CENTRE.Y), C.FONT, disc)
	icon.AnchorPoint = CENTRE
	disc.BackgroundColor3 = C.ICON_BACK_COLOR
	disc.BorderSizePixel = 0
	corner(ROUND, disc)
	return icon
end

function BossWarningBuilder.build(): BossWarning
	local screenGui = Instance.new("ScreenGui")
	-- The kit's edge/face/content ZIndexes compare within a parent.
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Name = C.GUI_NAME
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true

	-- ── Card ────────────────────────────────────────────────────
	-- The content sits on the card itself, not on the panel's face, so the
	-- title and the advice stay its direct children.
	local panel = HudKit.panel({
		name = C.CARD_NAME,
		size = UDim2.fromOffset(C.CARD_SIZE.X, C.CARD_SIZE.Y),
		variant = "card",
		radius = C.CARD_RADIUS,
	})
	local card = panel.gui
	card.AnchorPoint = Vector2.new(CENTRE.X, 0)
	card.Position = UDim2.new(CENTRE.X, 0, 0, C.CARD_TOP)
	card.Active = false
	card.Visible = false
	card.Parent = screenGui
	local cardScale = Instance.new("UIScale")
	cardScale.Parent = card

	local disc = Instance.new("Frame")
	disc.Name = "Disc"
	disc.Size = C.ICON_DISC_SIZE
	disc.Position = C.ICON_DISC_POSITION
	disc.ZIndex = CONTENT_Z
	disc.Parent = card
	local icon = iconOn(disc)
	disc.BackgroundColor3 = C.ICON_BACK_COLOR
	stroke(C.ICON_RIM, disc).Color = C.ICON_RIM_COLOR

	local title = label("Title", C.TITLE_SIZE, C.TITLE_POSITION, C.FONT, card)
	HudKit.styleText(title, { size = C.TITLE_TEXT_SIZE })
	title.TextScaled = true
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = CONTENT_Z
	local advice = label("Advice", C.ADVICE_SIZE, C.ADVICE_POSITION, C.ADVICE_FONT, card)
	advice.TextXAlignment = Enum.TextXAlignment.Left
	advice.ZIndex = CONTENT_Z

	local timer = Instance.new("Frame")
	timer.Name = "Timer"
	timer.AnchorPoint = Vector2.new(0, 1)
	timer.Position = UDim2.new(0, C.TIMER_INSET, 1, -C.TIMER_BOTTOM)
	timer.Size = UDim2.new(1, -C.TIMER_INSET * 2, 0, C.TIMER_HEIGHT)
	timer.BackgroundColor3 = C.TIMER_BACK_COLOR
	timer.BorderSizePixel = 0
	timer.ZIndex = CONTENT_Z
	timer.Parent = card
	corner(ROUND, timer)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BorderSizePixel = 0
	fill.Parent = timer
	corner(ROUND, fill)

	-- ── Pointer ─────────────────────────────────────────────────
	local pointer = Instance.new("Frame")
	pointer.Name = C.POINTER_NAME
	pointer.AnchorPoint = CENTRE
	pointer.Size = UDim2.fromOffset(C.POINTER_DIAMETER, C.POINTER_DIAMETER)
	pointer.Active = false
	pointer.Visible = false
	pointer.Parent = screenGui
	local pointerStroke = stroke(C.POINTER_STROKE, pointer)
	local pointerScale = Instance.new("UIScale")
	pointerScale.Parent = pointer
	local pointerIcon = iconOn(pointer)
	local arrow = label("Arrow", UDim2.fromOffset(C.POINTER_ARROW_SIZE, C.POINTER_ARROW_SIZE), UDim2.fromScale(0.5, 0.5), C.FONT, pointer)
	arrow.AnchorPoint = CENTRE
	arrow.Text = C.POINTER_ARROW

	local handle: BossWarning = {
		screenGui = screenGui,
		show = function(_self, attack, isTarget)
			panel.edge.BackgroundColor3 = attack.color
			disc.BackgroundColor3 = attack.color
			fill.BackgroundColor3 = attack.color
			pointerStroke.Color = attack.color
			arrow.TextColor3 = attack.color
			title.TextColor3 = attack.color
			title.Text = attack.title
			advice.Text = if isTarget then attack.advice else attack.adviceNotTarget or attack.advice
			icon.Text = attack.icon
			pointerIcon.Text = attack.icon
			card.Visible = true
		end,
		hide = function(_self)
			card.Visible = false
			pointer.Visible = false
		end,
		setTimeLeft = function(_self, fraction)
			fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
		end,
		setCardScale = function(_self, scale)
			cardScale.Scale = scale
		end,
		setCardTop = function(_self, top)
			card.Position = UDim2.new(CENTRE.X, 0, 0, top)
		end,
		setPointer = function(_self, position, bearing, scale)
			pointer.Visible = position ~= nil
			if position then
				pointer.Position = UDim2.fromScale(position.X, position.Y)
				pointerScale.Scale = scale
				local angle = math.rad(bearing)
				arrow.Position = UDim2.new(
					CENTRE.X, math.sin(angle) * C.POINTER_ARROW_REACH,
					CENTRE.Y, -math.cos(angle) * C.POINTER_ARROW_REACH
				)
				arrow.Rotation = bearing
			end
		end,
		destroy = function(self)
			self.screenGui:Destroy()
		end,
	}
	return handle
end

return BossWarningBuilder
