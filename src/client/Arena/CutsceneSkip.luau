--!strict

----------------------------------------------------------------------
-- CutsceneSkip
----------------------------------------------------------------------
-- The Skip button and its key while a cutscene has the screen. CutsceneStage
-- runs it, so it goes away on every way out of a scene; the scene says when it
-- may be pressed and what that does.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local C = require(ReplicatedStorage.Shared.Hud.CutsceneSkipConfig)
local CutsceneSkipBuilder = require(ReplicatedStorage.Shared.Hud.CutsceneSkipBuilder)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

export type Skip = {
	-- Is there still something worth skipping?
	isOpen: () -> boolean,
	-- At most once a scene.
	press: () -> (),
	-- How many have asked, out of how many, where everyone has to.
	tally: (() -> (number, number))?,
}

local CutsceneSkip = {}

local gui = CutsceneSkipBuilder.build()
gui.screenGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local context = Instance.new("InputContext")
context.Name = "CutsceneSkipContext"
context.Enabled = false
local action = Instance.new("InputAction")
action.Name = "SkipCutscene"
action.Parent = context
local function bind(name: string, key: Enum.KeyCode)
	local binding = Instance.new("InputBinding")
	binding.Name = name
	binding.KeyCode = key
	binding.Parent = action
end
bind("KeyboardBinding", C.KEY)
bind("GamepadBinding", C.GAMEPAD_KEY)
context.Parent = ReplicatedStorage

local offered: Skip? = nil
local beganAt = 0
local isPressed = false
local isShown = false

local function setShown(shown: boolean)
	if isShown ~= shown then
		isShown = shown
		gui:setShown(shown)
		context.Enabled = shown
	end
end

local function textFor(skip: Skip): string
	local votes, needed = 0, 0
	if skip.tally then
		votes, needed = skip.tally()
	end
	local isShared = needed > 1
	local function withTally(words: string): string
		return Locale.format(C.TALLY_FORMAT, { words, tostring(votes), tostring(needed) })
	end
	if isPressed then
		return if isShared then withTally(Locale.text(C.WAITING_TEXT)) else Locale.text(C.TEXT)
	end
	local text = Locale.text(C.TEXT)
	if UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse then
		text = Locale.format(C.KEY_FORMAT, { text, UserInputService:GetStringForKeyCode(C.KEY) })
	end
	return if isShared and votes > 0 then withTally(text) else text
end

local function press()
	local skip = offered
	if not skip or not isShown or isPressed then
		return
	end
	isPressed = true
	gui:setWaiting(true)
	skip.press()
end

-- A scene has begun. nil for one that cannot be skipped.
function CutsceneSkip.offer(skip: Skip?)
	offered = skip
	beganAt = os.clock()
	isPressed = false
	setShown(false)
	gui:setWaiting(false)
end

-- Every frame of the scene.
function CutsceneSkip.update()
	local skip = offered
	if not skip then
		return
	end
	local shown = os.clock() - beganAt >= C.DELAY_SEC and skip.isOpen()
	if shown then
		gui:setText(textFor(skip))
	end
	setShown(shown)
end

function CutsceneSkip.withdraw()
	offered = nil
	setShown(false)
end

gui.activated:Connect(press)
action.Pressed:Connect(function()
	-- An X in the chat is not a skip.
	if not UserInputService:GetFocusedTextBox() then
		press()
	end
end)

return CutsceneSkip
