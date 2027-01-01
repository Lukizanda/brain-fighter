--!strict

----------------------------------------------------------------------
-- CutsceneSkipBuilder
----------------------------------------------------------------------
-- View-only builder for the Skip button. When it shows, what it says and what
-- it does are client/Arena/CutsceneSkip's.
----------------------------------------------------------------------

local C = require(script.Parent.CutsceneSkipConfig)
local HudConstants = require(script.Parent.HudConstants)

export type Handle = {
	screenGui: ScreenGui,
	activated: RBXScriptSignal,
	setShown: (self: Handle, shown: boolean) -> (),
	setText: (self: Handle, text: string) -> (),
	-- It has been pressed: dimmed, and takes no more.
	setWaiting: (self: Handle, waiting: boolean) -> (),
}

local CutsceneSkipBuilder = {}

function CutsceneSkipBuilder.build(): Handle
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "CutsceneSkipGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = HudConstants.LAYERS.CutsceneSkip
	screenGui.Enabled = false

	local button = Instance.new("TextButton")
	button.Name = "SkipButton"
	button.AnchorPoint = C.ANCHOR
	button.Position = C.POSITION
	button.Size = C.SIZE
	button.BackgroundColor3 = C.FILL_COLOR
	button.BackgroundTransparency = C.FILL_TRANSPARENCY
	button.BorderSizePixel = 0
	button.Text = ""
	button.Parent = screenGui

	local minimum = Instance.new("UISizeConstraint")
	minimum.MinSize = C.MIN_SIZE_PX
	minimum.Parent = button
	local corner = Instance.new("UICorner")
	corner.CornerRadius = C.CORNER
	corner.Parent = button

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Text = ""
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.9, C.TEXT_HEIGHT)
	label.BackgroundTransparency = 1
	label.Font = C.FONT
	label.TextColor3 = C.TEXT_COLOR
	label.TextScaled = true
	label.Parent = button

	local handle = {} :: Handle
	handle.screenGui = screenGui
	handle.activated = button.Activated

	function handle:setShown(shown: boolean)
		screenGui.Enabled = shown
	end

	function handle:setText(text: string)
		label.Text = text
	end

	function handle:setWaiting(waiting: boolean)
		button.Active = not waiting
		button.AutoButtonColor = not waiting
		button.BackgroundTransparency = if waiting then C.WAITING_TRANSPARENCY else C.FILL_TRANSPARENCY
	end

	return handle
end

return CutsceneSkipBuilder
