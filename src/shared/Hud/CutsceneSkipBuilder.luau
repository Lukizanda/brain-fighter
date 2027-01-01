--!strict

----------------------------------------------------------------------
-- CutsceneSkipBuilder
----------------------------------------------------------------------
-- View-only builder for the Skip button. When it shows, what it says and what
-- it does are client/Arena/CutsceneSkip's.
----------------------------------------------------------------------

local C = require(script.Parent.CutsceneSkipConfig)
local HudConstants = require(script.Parent.HudConstants)
local HudKit = require(script.Parent.HudKit)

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
	-- The kit's edge/face/content ZIndexes compare within a parent.
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Name = "CutsceneSkipGui"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = HudConstants.LAYERS.CutsceneSkip
	screenGui.Enabled = false

	local button = HudKit.button({
		name = "SkipButton",
		size = C.SIZE,
		variant = C.VARIANT,
		textSize = C.TEXT_SIZE,
		autoLocalize = false, -- set through Locale, with a key name and counts
	})
	button.gui.AnchorPoint = C.ANCHOR
	button.gui.Position = C.POSITION
	button.gui.Parent = screenGui

	local minimum = Instance.new("UISizeConstraint")
	minimum.MinSize = C.MIN_SIZE_PX
	minimum.Parent = button.gui

	local label = button.label
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.9, C.TEXT_HEIGHT)
	label.TextScaled = true

	local handle = {} :: Handle
	handle.screenGui = screenGui
	handle.activated = button.activated

	function handle:setShown(shown: boolean)
		screenGui.Enabled = shown
	end

	function handle:setText(text: string)
		label.Text = text
	end

	function handle:setWaiting(waiting: boolean)
		button.button.Active = not waiting
		button:setEnabled(not waiting)
	end

	return handle
end

return CutsceneSkipBuilder
