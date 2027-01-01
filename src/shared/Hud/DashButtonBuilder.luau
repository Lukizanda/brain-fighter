--!strict

----------------------------------------------------------------------
-- DashButtonBuilder
----------------------------------------------------------------------
-- View-only builder for the mobile dash button. Returns a circular kit
-- button centred in a container Frame sized per DashButtonConfig so the
-- HUD's BottomRight UIListLayout allocates the correct slot.
-- Contains no game logic — DashButtonGui wires `activated` to the
-- shared dash dispatcher.
----------------------------------------------------------------------

local Locale = require(script.Parent.Parent.Localization.Locale)
local DashButtonConfig = require(script.Parent.DashButtonConfig)
local HudKit = require(script.Parent.HudKit)
local HudTheme = require(script.Parent.HudTheme)

export type DashButton = {
	gui: Frame,
	button: GuiButton,
	activated: RBXScriptSignal,
	destroy: (self: DashButton) -> (),
}

local DashButtonBuilder = {}

function DashButtonBuilder.build(): DashButton
	local container = Instance.new("Frame")
	container.Name = "DashButton"
	container.Size = DashButtonConfig.SIZE
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0

	-- The kit button's bevel is part of its height, so it is that much
	-- narrower than tall to keep the face a circle.
	local size = DashButtonConfig.SIZE
	local kit = HudKit.button({
		name = "Button",
		size = size - UDim2.fromOffset(HudTheme.EDGE.BUTTON, 0),
		variant = DashButtonConfig.VARIANT,
		text = Locale.text(DashButtonConfig.LABEL_TEXT),
		textSize = DashButtonConfig.LABEL_TEXT_SIZE,
		radius = DashButtonConfig.CORNER_RADIUS,
	})
	kit.gui.Parent = container
	kit.gui.AnchorPoint = Vector2.new(0.5, 0.5)
	kit.gui.Position = UDim2.fromScale(0.5, 0.5)

	local handle: DashButton = {
		gui = container,
		button = kit.button,
		activated = kit.activated,
		destroy = function(self: DashButton)
			kit:destroy()
			self.gui:Destroy()
		end,
	}

	return handle
end

return DashButtonBuilder
