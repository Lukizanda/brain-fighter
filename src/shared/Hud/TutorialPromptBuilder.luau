--!strict

----------------------------------------------------------------------
-- TutorialPromptBuilder
----------------------------------------------------------------------
-- View-only builder for the tutorial's prompt card and Skip button. Which
-- line is due and when they show are `TutorialGui`'s.
----------------------------------------------------------------------

local Locale = require(script.Parent.Parent.Localization.Locale)
local HudKit = require(script.Parent.HudKit)
local Config = require(script.Parent.TutorialPromptConfig)

export type Handle = {
	screenGui: ScreenGui,
	-- The footprint of each, for the caller to scale on touch or to test.
	card: Frame,
	skip: Frame,
	skipActivated: RBXScriptSignal,
	setLine: (self: Handle, text: string) -> (),
	-- Toggles the children: `ScreenGui.Enabled` belongs to HudGate.
	setCardShown: (self: Handle, shown: boolean, pop: boolean) -> (),
	setSkipShown: (self: Handle, shown: boolean) -> (),
	setSkipEnabled: (self: Handle, enabled: boolean) -> (),
	destroy: (self: Handle) -> (),
}

local TutorialPromptBuilder = {}

function TutorialPromptBuilder.build(): Handle
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = Config.GUI_NAME
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local panel = HudKit.panel({
		name = "Prompt",
		variant = "card",
		radius = Config.CARD_RADIUS,
		size = Config.CARD_SIZE,
		highlight = false,
	})
	local card = panel.gui
	card.AnchorPoint = Config.CARD_ANCHOR
	card.Position = Config.CARD_POSITION
	card.Visible = false
	card.Parent = screenGui

	local line = HudKit.label({
		name = "Line",
		size = Config.TEXT_SIZE,
		color = Config.TEXT_COLOR,
		stroke = 0,
		wrap = true,
	})
	line.Position = UDim2.fromOffset(Config.CARD_PADDING, 0)
	line.Size = UDim2.new(1, -Config.CARD_PADDING * 2, 1, 0)
	line.Parent = panel.face
	HudKit.fitText(line, Config.TEXT_SIZE)

	local skip = HudKit.button({
		name = "Skip",
		size = Config.SKIP_SIZE,
		variant = Config.SKIP_VARIANT,
		text = Locale.text(Config.SKIP),
		textSize = Config.SKIP_TEXT_SIZE,
	})
	skip.gui.AnchorPoint = Config.SKIP_ANCHOR
	skip.gui.Position = Config.SKIP_POSITION
	skip.gui.Visible = false
	skip.gui.Parent = screenGui

	local handle = {
		screenGui = screenGui,
		card = card,
		skip = skip.gui,
		skipActivated = skip.activated,
	} :: Handle

	function handle:setLine(text: string)
		line.Text = text
	end

	function handle:setCardShown(shown: boolean, pop: boolean)
		card.Visible = shown
		if shown and pop then
			HudKit.popIn(card)
		end
	end

	function handle:setSkipShown(shown: boolean)
		skip.gui.Visible = shown
	end

	function handle:setSkipEnabled(enabled: boolean)
		skip:setEnabled(enabled)
	end

	function handle:destroy()
		skip:destroy()
		panel:destroy()
		screenGui:Destroy()
	end

	return handle
end

return TutorialPromptBuilder
