--!strict

----------------------------------------------------------------------
-- PlacePromptBuilder
----------------------------------------------------------------------
-- View-only builder for the prompt shown while a spell is being placed: what
-- a tap will do, and a button that gives up. client/SpellPlacing owns when it
-- shows.
----------------------------------------------------------------------

local Locale = require(script.Parent.Parent.Localization.Locale)
local PlacePromptConfig = require(script.Parent.PlacePromptConfig)

export type Handle = {
	screenGui: ScreenGui,
	cancelled: RBXScriptSignal,
	setValid: (self: Handle, valid: boolean) -> (),
	destroy: (self: Handle) -> (),
}

local PlacePromptBuilder = {}

local function makePill(gui: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = gui
end

function PlacePromptBuilder.build(): Handle
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "PlacePromptGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = PlacePromptConfig.PANEL_ANCHOR
	panel.Position = PlacePromptConfig.PANEL_POSITION
	panel.Size = PlacePromptConfig.PANEL_SIZE
	panel.BackgroundColor3 = PlacePromptConfig.PANEL_COLOR
	panel.BackgroundTransparency = PlacePromptConfig.PANEL_TRANSPARENCY
	panel.BorderSizePixel = 0
	panel.Parent = screenGui
	makePill(panel)

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.new(1, -PlacePromptConfig.CANCEL_SIZE_PX, 1, 0)
	label.BackgroundTransparency = 1
	label.Font = PlacePromptConfig.FONT
	label.TextSize = PlacePromptConfig.TEXT_SIZE
	label.Parent = panel

	local cancel = Instance.new("TextButton")
	cancel.Name = "Cancel"
	cancel.AnchorPoint = Vector2.new(1, 0)
	cancel.Position = UDim2.fromScale(1, 0)
	cancel.Size = UDim2.fromOffset(PlacePromptConfig.CANCEL_SIZE_PX, PlacePromptConfig.CANCEL_SIZE_PX)
	cancel.BackgroundColor3 = PlacePromptConfig.CANCEL_COLOR
	cancel.BorderSizePixel = 0
	cancel.Font = PlacePromptConfig.FONT
	cancel.Text = PlacePromptConfig.CANCEL_TEXT
	cancel.AutoLocalize = false
	cancel.TextColor3 = PlacePromptConfig.READY_COLOR
	cancel.TextSize = PlacePromptConfig.TEXT_SIZE
	cancel.Parent = panel
	makePill(cancel)

	local handle = {} :: Handle
	handle.screenGui = screenGui
	handle.cancelled = cancel.Activated :: any

	function handle:setValid(valid: boolean)
		label.Text = Locale.text(if valid then PlacePromptConfig.READY_TEXT else PlacePromptConfig.BLOCKED_TEXT)
		label.TextColor3 = if valid then PlacePromptConfig.READY_COLOR else PlacePromptConfig.BLOCKED_COLOR
	end

	function handle:destroy()
		screenGui:Destroy()
	end

	handle:setValid(true)
	return handle
end

return PlacePromptBuilder
