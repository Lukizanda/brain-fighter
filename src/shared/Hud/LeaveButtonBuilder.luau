--!strict

----------------------------------------------------------------------
-- LeaveButtonBuilder
----------------------------------------------------------------------
-- View-only builder for the arena's "Leave" button. `LeaveGui` wires it.
----------------------------------------------------------------------

local LeaveButtonConfig = require(script.Parent.LeaveButtonConfig)
local Locale = require(script.Parent.Parent.Localization.Locale)

export type LeaveButton = {
	gui: TextButton,
	activated: RBXScriptSignal,
	destroy: (self: LeaveButton) -> (),
}

local LeaveButtonBuilder = {}

function LeaveButtonBuilder.build(): LeaveButton
	local button = Instance.new("TextButton")
	button.Name = "LeaveButton"
	button.Size = LeaveButtonConfig.SIZE
	button.BackgroundColor3 = LeaveButtonConfig.FILL_COLOR
	button.BackgroundTransparency = LeaveButtonConfig.FILL_TRANSPARENCY
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Font = LeaveButtonConfig.FONT
	button.TextSize = LeaveButtonConfig.TEXT_SIZE
	button.TextColor3 = LeaveButtonConfig.TEXT_COLOR
	button.Text = Locale.text(LeaveButtonConfig.TEXT)
	button.LayoutOrder = LeaveButtonConfig.LAYOUT_ORDER

	local corner = Instance.new("UICorner")
	corner.CornerRadius = LeaveButtonConfig.CORNER
	corner.Parent = button

	local handle = {} :: LeaveButton
	handle.gui = button
	handle.activated = button.Activated

	function handle:destroy()
		button:Destroy()
	end

	return handle
end

return LeaveButtonBuilder
