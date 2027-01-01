--!strict

----------------------------------------------------------------------
-- PlacePromptBuilder
----------------------------------------------------------------------
-- View-only builder for the prompt shown while a spell is being placed: what
-- a tap will do, and a button that gives up. client/SpellPlacing owns when it
-- shows.
----------------------------------------------------------------------

local HudKit = require(script.Parent.HudKit)
local Locale = require(script.Parent.Parent.Localization.Locale)
local PlacePromptConfig = require(script.Parent.PlacePromptConfig)

export type Handle = {
	screenGui: ScreenGui,
	cancelled: RBXScriptSignal,
	setValid: (self: Handle, valid: boolean) -> (),
	destroy: (self: Handle) -> (),
}

local PlacePromptBuilder = {}

function PlacePromptBuilder.build(): Handle
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "PlacePromptGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local card = HudKit.panel({
		name = "Panel",
		variant = "card",
		radius = PlacePromptConfig.PANEL_RADIUS,
		size = PlacePromptConfig.PANEL_SIZE,
		highlight = false,
	})
	local panel = card.gui
	panel.AnchorPoint = PlacePromptConfig.PANEL_ANCHOR
	panel.Position = PlacePromptConfig.PANEL_POSITION
	panel.Parent = screenGui

	local label = HudKit.label({ name = "Label", size = PlacePromptConfig.TEXT_SIZE, stroke = 0 })
	label.Size = UDim2.new(1, -PlacePromptConfig.CANCEL_SIZE_PX, 1, 0)
	label.Parent = card.face

	local cancel = HudKit.button({
		name = "Cancel",
		size = UDim2.fromOffset(PlacePromptConfig.CANCEL_SIZE_PX, PlacePromptConfig.CANCEL_SIZE_PX),
		variant = "neutral",
		text = PlacePromptConfig.CANCEL_TEXT,
		textSize = PlacePromptConfig.TEXT_SIZE,
		autoLocalize = false,
	})
	cancel.gui.AnchorPoint = Vector2.new(1, 0)
	cancel.gui.Position = UDim2.fromScale(1, 0)
	cancel.gui.Parent = panel

	-- Over the card's face, which it is a sibling of.
	cancel.gui.ZIndex = card.face.ZIndex + 1

	local handle = {} :: Handle
	handle.screenGui = screenGui
	handle.cancelled = cancel.activated

	function handle:setValid(valid: boolean)
		label.Text = Locale.text(if valid then PlacePromptConfig.READY_TEXT else PlacePromptConfig.BLOCKED_TEXT)
		label.TextColor3 = if valid then PlacePromptConfig.READY_COLOR else PlacePromptConfig.BLOCKED_COLOR
	end

	function handle:destroy()
		cancel:destroy()
		screenGui:Destroy()
	end

	handle:setValid(true)
	return handle
end

return PlacePromptBuilder
