--!strict

----------------------------------------------------------------------
-- BossIntroBuilder
----------------------------------------------------------------------
-- View-only builder for the boss's cutscenes: black bars, a caption, a name
-- card and the tip. What shows when is their owners' (`BossIntro`,
-- `BossDeathScene`).
--
-- Everything is sized as a share of the screen, so it needs no UIScale.
----------------------------------------------------------------------

local TweenService = game:GetService("TweenService")

local C = require(script.Parent.BossIntroConfig)
local HudKit = require(script.Parent.HudKit)
local Locale = require(script.Parent.Parent.Localization.Locale)

-- What differs from the opening's own.
export type Options = { guiName: string, name: Locale.Line, title: Locale.Line }

export type Handle = {
	screenGui: ScreenGui,
	setBars: (self: Handle, shown: boolean) -> (),
	-- "" for none.
	setCaption: (self: Handle, text: string) -> (),
	setNameShown: (self: Handle, shown: boolean) -> (),
	-- The name card bounces in.
	popName: (self: Handle) -> (),
	setTipShown: (self: Handle, shown: boolean) -> (),
	destroy: (self: Handle) -> (),
}

local CENTRE = Vector2.new(0.5, 0.5)

local BossIntroBuilder = {}

local function newBar(parent: Instance, name: string, anchorY: number): Frame
	local bar = Instance.new("Frame")
	bar.Name = name
	bar.AnchorPoint = Vector2.new(0, anchorY)
	bar.Position = UDim2.fromScale(0, anchorY)
	bar.Size = UDim2.fromScale(1, 0)
	bar.BackgroundColor3 = C.BAR_COLOR
	bar.BorderSizePixel = 0
	bar.Parent = parent
	return bar
end

local function newText(parent: Instance, name: string, position: UDim2, size: UDim2, color: Color3): TextLabel
	local label = HudKit.label({
		name = name,
		font = C.TEXT_FONT,
		color = color,
		stroke = C.STROKE_THICKNESS,
	})
	label.AnchorPoint = CENTRE
	label.Position = position
	label.Size = size
	label.TextScaled = true
	label.Visible = false
	label.Parent = parent
	return label
end

function BossIntroBuilder.build(options: Options?): Handle
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = if options then options.guiName else "BossIntroGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local bars = { newBar(screenGui, "TopBar", 0), newBar(screenGui, "BottomBar", 1) }
	local caption = newText(screenGui, "Caption", C.CAPTION_POSITION, C.CAPTION_SIZE, C.CAPTION_COLOR)
	local nameCard = HudKit.panel({
		name = "NameCard",
		variant = "panel",
		radius = C.NAME_CARD_RADIUS,
		size = C.NAME_CARD_SIZE,
	})
	nameCard.gui.AnchorPoint = CENTRE
	nameCard.gui.Position = C.NAME_POSITION
	nameCard.gui.ZIndex = caption.ZIndex
	nameCard.gui.Visible = false
	nameCard.gui.Parent = screenGui
	local name = newText(nameCard.face, "BossName", UDim2.fromScale(0.5, 0.5), C.NAME_SIZE, C.NAME_COLOR)
	name.Text = Locale.text(if options then options.name else C.NAME)
	name.Visible = true
	local title = newText(screenGui, "BossTitle", C.TITLE_POSITION, C.TITLE_SIZE, C.TITLE_COLOR)
	title.Text = Locale.text(if options then options.title else C.TITLE)
	local tip = newText(screenGui, "Tip", C.TIP_POSITION, C.TIP_SIZE, C.TIP_COLOR)
	tip.Text = Locale.text(C.TIP)

	local handle = {} :: Handle
	handle.screenGui = screenGui

	function handle:setBars(shown: boolean)
		for _, bar in bars do
			TweenService:Create(bar, TweenInfo.new(C.BAR_SLIDE_SEC), {
				Size = UDim2.fromScale(1, if shown then C.BAR_HEIGHT else 0),
			}):Play()
		end
	end

	function handle:setCaption(text: string)
		caption.Text = text
		caption.Visible = text ~= ""
	end

	function handle:setNameShown(shown: boolean)
		nameCard.gui.Visible = shown
		title.Visible = shown
	end

	function handle:popName()
		handle:setNameShown(true)
		HudKit.popIn(nameCard.gui)
	end

	function handle:setTipShown(shown: boolean)
		tip.Visible = shown
	end

	function handle:destroy()
		screenGui:Destroy()
	end

	return handle
end

return BossIntroBuilder
