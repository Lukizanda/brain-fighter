--!strict

----------------------------------------------------------------------
-- TeamStatusBuilder
----------------------------------------------------------------------
-- View-only builder for the team strip: one line, and a Cancel button for
-- somebody who is ready. What it says and when is `TeamStatusGui`'s.
----------------------------------------------------------------------

local Locale = require(script.Parent.Parent.Localization.Locale)
local HudKit = require(script.Parent.HudKit)
local TeamStatusConfig = require(script.Parent.TeamStatusConfig)

export type Handle = {
	screenGui: ScreenGui,
	panel: Frame,
	cancelled: RBXScriptSignal,
	-- Nil text hides the strip: `ScreenGui.Enabled` belongs to HudGate.
	show: (self: Handle, text: string?, canCancel: boolean) -> (),
	destroy: (self: Handle) -> (),
}

local TeamStatusBuilder = {}

function TeamStatusBuilder.build(): Handle
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "TeamStatusGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local card = HudKit.panel({
		name = "Panel",
		variant = "card",
		radius = TeamStatusConfig.CORNER_RADIUS,
		size = TeamStatusConfig.PANEL_SIZE,
		highlight = false,
	})
	local panel = card.gui
	panel.AnchorPoint = TeamStatusConfig.PANEL_ANCHOR
	panel.Position = TeamStatusConfig.PANEL_POSITION
	panel.Visible = false
	panel.Parent = screenGui

	local line = HudKit.label({
		name = "Line",
		size = TeamStatusConfig.TEXT_SIZE,
		color = TeamStatusConfig.TEXT_COLOR,
		stroke = 0,
		autoLocalize = false,
	})
	line.Position = UDim2.fromOffset(TeamStatusConfig.PADDING_X, 0)
	line.Parent = card.face
	HudKit.fitText(line, TeamStatusConfig.TEXT_SIZE)

	local cancel = HudKit.button({
		name = "Cancel",
		variant = "neutral",
		text = Locale.text(TeamStatusConfig.CANCEL_LABEL),
		textSize = TeamStatusConfig.CANCEL_TEXT_SIZE,
		size = TeamStatusConfig.CANCEL_SIZE,
		parent = card.face :: Instance,
	})
	cancel.gui.AnchorPoint = Vector2.new(1, 0.5)
	cancel.gui.Position = UDim2.new(1, -TeamStatusConfig.CANCEL_GAP, 0.5, 0)

	local handle = {} :: Handle
	handle.screenGui = screenGui
	handle.panel = panel
	handle.cancelled = cancel.activated

	function handle:show(text: string?, canCancel: boolean)
		panel.Visible = text ~= nil
		if not text then
			return
		end
		line.Text = text
		cancel.gui.Visible = canCancel
		local taken = if canCancel
			then TeamStatusConfig.CANCEL_SIZE.X.Offset + TeamStatusConfig.CANCEL_GAP * 2
			else TeamStatusConfig.PADDING_X
		line.Size = UDim2.new(1, -TeamStatusConfig.PADDING_X - taken, 1, 0)
	end

	function handle:destroy()
		cancel:destroy()
		screenGui:Destroy()
	end

	return handle
end

return TeamStatusBuilder
