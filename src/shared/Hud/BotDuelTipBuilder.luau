--!strict

----------------------------------------------------------------------
-- BotDuelTipBuilder
----------------------------------------------------------------------
-- View-only builder for the lost-bot-duel tip. When it shows, for how long and
-- what it says are `BotDuelTipGui`'s.
----------------------------------------------------------------------

local Locale = require(script.Parent.Parent.Localization.Locale)
local BotDuelTipConfig = require(script.Parent.BotDuelTipConfig)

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

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = BotDuelTipConfig.PANEL_ANCHOR
	panel.Position = BotDuelTipConfig.PANEL_POSITION
	panel.Size = BotDuelTipConfig.PANEL_SIZE
	panel.BackgroundColor3 = BotDuelTipConfig.PANEL_COLOR
	panel.BackgroundTransparency = BotDuelTipConfig.PANEL_TRANSPARENCY
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = BotDuelTipConfig.CORNER_RADIUS
	corner.Parent = panel

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = BotDuelTipConfig.PADDING
	padding.PaddingBottom = BotDuelTipConfig.PADDING
	padding.PaddingLeft = BotDuelTipConfig.PADDING
	padding.PaddingRight = BotDuelTipConfig.PADDING
	padding.Parent = panel

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0, BotDuelTipConfig.TITLE_HEIGHT)
	title.BackgroundTransparency = 1
	title.Font = BotDuelTipConfig.TITLE_FONT
	title.Text = Locale.text(BotDuelTipConfig.TITLE_TEXT)
	title.TextColor3 = BotDuelTipConfig.TITLE_COLOR
	title.TextSize = BotDuelTipConfig.TITLE_TEXT_SIZE
	title.Parent = panel

	local tip = Instance.new("TextLabel")
	tip.Name = "Tip"
	tip.Text = ""
	tip.Position = UDim2.fromOffset(0, BotDuelTipConfig.TITLE_HEIGHT)
	tip.Size = UDim2.new(1, 0, 1, -BotDuelTipConfig.TITLE_HEIGHT)
	tip.BackgroundTransparency = 1
	tip.Font = BotDuelTipConfig.TIP_FONT
	tip.TextColor3 = BotDuelTipConfig.TIP_COLOR
	tip.TextSize = BotDuelTipConfig.TIP_TEXT_SIZE
	tip.TextWrapped = true
	tip.Parent = panel

	local handle = {} :: Handle
	handle.screenGui = screenGui

	function handle:setTip(text: string)
		tip.Text = text
	end

	function handle:setShown(shown: boolean)
		panel.Visible = shown
	end

	function handle:destroy()
		screenGui:Destroy()
	end

	return handle
end

return BotDuelTipBuilder
