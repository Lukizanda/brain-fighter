--!strict

----------------------------------------------------------------------
-- BotDuelTipBuilder
----------------------------------------------------------------------
-- View-only builder for the lost-bot-duel tip. When it shows, for how long and
-- what it says are `BotDuelTipGui`'s.
----------------------------------------------------------------------

local Locale = require(script.Parent.Parent.Localization.Locale)
local BotDuelTipConfig = require(script.Parent.BotDuelTipConfig)
local HudKit = require(script.Parent.HudKit)

export type Handle = {
	screenGui: ScreenGui,
	setTip: (self: Handle, text: string) -> (),
	-- Toggles the panel: `ScreenGui.Enabled` belongs to HudGate.
	setShown: (self: Handle, shown: boolean) -> (),
	destroy: (self: Handle) -> (),
}

local BotDuelTipBuilder = {}

function BotDuelTipBuilder.build(): Handle
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "BotDuelTipGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true

	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local card = HudKit.panel({
		name = "Panel",
		variant = "card",
		radius = BotDuelTipConfig.CORNER_RADIUS,
		size = BotDuelTipConfig.PANEL_SIZE,
		highlight = false,
	})
	local panel = card.gui
	panel.AnchorPoint = BotDuelTipConfig.PANEL_ANCHOR
	panel.Position = BotDuelTipConfig.PANEL_POSITION
	panel.Visible = false
	panel.Parent = screenGui

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.Parent = card.face

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = BotDuelTipConfig.PADDING
	padding.PaddingBottom = BotDuelTipConfig.PADDING
	padding.PaddingLeft = BotDuelTipConfig.PADDING
	padding.PaddingRight = BotDuelTipConfig.PADDING
	padding.Parent = content

	local title = HudKit.label({
		name = "Title",
		text = Locale.text(BotDuelTipConfig.TITLE_TEXT),
		size = BotDuelTipConfig.TITLE_TEXT_SIZE,
		color = BotDuelTipConfig.TITLE_COLOR,
	})
	title.Size = UDim2.new(1, 0, 0, BotDuelTipConfig.TITLE_HEIGHT)
	title.Parent = content

	local tip = HudKit.label({
		name = "Tip",
		font = BotDuelTipConfig.TIP_FONT,
		size = BotDuelTipConfig.TIP_TEXT_SIZE,
		color = BotDuelTipConfig.TIP_COLOR,
		stroke = 0,
		wrap = true,
	})
	tip.Position = UDim2.fromOffset(0, BotDuelTipConfig.TITLE_HEIGHT)
	tip.Size = UDim2.new(1, 0, 1, -BotDuelTipConfig.TITLE_HEIGHT)
	tip.Parent = content

	local handle = {} :: Handle
	handle.screenGui = screenGui

	function handle:setTip(text: string)
		tip.Text = text
	end

	function handle:setShown(shown: boolean)
		panel.Visible = shown
		if shown then
			HudKit.popIn(panel)
		end
	end

	function handle:destroy()
		screenGui:Destroy()
	end

	return handle
end

return BotDuelTipBuilder
