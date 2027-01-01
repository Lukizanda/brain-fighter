--!strict

----------------------------------------------------------------------
-- TutorialGui
----------------------------------------------------------------------
-- What a player in a tutorial room sees: the one prompt that is due
-- (TutorialRules), a glow on the next letter, a ring on the button to
-- press and a Skip button; and afterwards, in the hub, an arrow to the
-- Boss Fight door. See wiki/design/tutorial.md.
--
-- It reads the buffer, the mana and `CastAction.spellResolved`, and writes
-- none of them. The one thing it asks of the server is to leave.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CastAction = require(ReplicatedStorage.Shared.CastAction)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local InputCategorizer = require(ReplicatedStorage.Shared.Core.InputCategorizer)
local Dictionary = require(ReplicatedStorage.Shared.Dictionary)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local MemorizeButtonConfig = require(ReplicatedStorage.Shared.Hud.MemorizeButtonConfig)
local TutorialPromptBuilder = require(ReplicatedStorage.Shared.Hud.TutorialPromptBuilder)
local Config = require(ReplicatedStorage.Shared.Hud.TutorialPromptConfig)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)
local Settings = require(ReplicatedStorage.Shared.Settings)
local TutorialConstants = require(ReplicatedStorage.Shared.Tutorial.TutorialConstants)
local TutorialRules = require(ReplicatedStorage.Shared.Tutorial.TutorialRules)
local PlayerSession = require(script.Parent.Parent.PlayerSession)
local HubArrow = require(script.Parent.Parent.Tutorial.HubArrow)
local TutorialHighlights = require(script.Parent.Parent.Tutorial.TutorialHighlights)

-- The names the HUD builders give the two things the lesson presses.
local ABSORB_NAME = "MemorizeButton"
local SPELL_PANEL_NAME = "Panel_" .. TutorialConstants.COLOR

local log = Logger.new("TutorialGui")

local player = Players.LocalPlayer
local leaveRequestRemote = ReplicatedStorage.Shared.Lobby.Remotes.LeaveRequest :: RemoteEvent
local session = PlayerSession.get()

local prompt = TutorialPromptBuilder.build()
prompt.screenGui.DisplayOrder = HudConstants.LAYERS.Hud
prompt.screenGui.Parent = player:WaitForChild("PlayerGui")
HudLayoutManager:attachScale(prompt.screenGui)
HudLayoutManager:growOnTouch(prompt.skip)
-- `Always`: the room runs no rounds, so the player's state stays InLobby.
HudGate.bindScreenGui(prompt.screenGui, HudGate.Policy.Always)

local highlights = TutorialHighlights.new()
local hubArrow = HubArrow.new()

local connections: { RBXScriptConnection } = {}
local roomConnections: { RBXScriptConnection } = {}
-- The tutorial arena the player is in; nil outside one.
local roomId: string? = nil
local hasCast = false
local shownLine = ""
local doneTimer: thread? = nil
local doneLineOver = false
local skipTimer: thread? = nil
-- Set on leaving a room, until the hub (or another arena) is reached.
local arrowOwed = false

local function cancelTimers()
	if doneTimer then
		task.cancel(doneTimer)
		doneTimer = nil
	end
	if skipTimer then
		task.cancel(skipTimer)
		skipTimer = nil
	end
end

local function showLine(text: string)
	if text == shownLine then
		return
	end
	shownLine = text
	prompt:setLine(text)
	prompt:setCardShown(true, not Settings.isReducedVfx())
end

local function lineFor(step: TutorialRules.Step): string
	local word = { TutorialRules.WORD }
	local absorb = { Locale.text(MemorizeButtonConfig.LABEL_DEFAULT) }
	if step == "Spell" then
		local touch = InputCategorizer.getLastInputCategory() == InputCategorizer.InputCategory.Touch
		return Locale.format(if touch then Config.TAP_LETTERS else Config.CLICK_LETTERS, word)
	elseif step == "Reorder" then
		return Locale.format(Config.DRAG_LETTERS, word)
	elseif step == "Retry" then
		return Locale.format(Config.RETRY, absorb)
	elseif step == "Absorb" then
		return Locale.format(Config.ABSORB, absorb)
	elseif step == "Cast" then
		return Locale.text(Config.CAST)
	end
	return Locale.text(if doneLineOver then Config.DOOR else Config.DONE)
end

local function refresh()
	if not roomId then
		return
	end
	local letters = session.wordBuffer:asWord()
	local step: TutorialRules.Step, nextLetter: string? = TutorialRules.derive({
		letters = letters,
		isValidWord = letters ~= "" and Dictionary.isSpellable(letters),
		mana = session.energyReservoirs:get(TutorialConstants.COLOR :: any),
		hasCast = hasCast,
	})

	showLine(lineFor(step))
	highlights:setLetter(roomId, nextLetter)
	highlights:setTarget(
		if step == "Retry" or step == "Absorb"
			then ABSORB_NAME
			elseif step == "Cast" then SPELL_PANEL_NAME
			else nil
	)
	prompt:setSkipShown(step ~= "Done")

	if step == "Done" and not doneTimer and not doneLineOver then
		doneTimer = task.delay(Config.DONE_LINE_SEC, function()
			doneTimer = nil
			doneLineOver = true
			refresh()
		end)
	end
end

local function enterRoom(arenaId: string)
	roomId = arenaId
	hasCast, doneLineOver, shownLine = false, false, ""
	arrowOwed = false
	hubArrow:hide()
	prompt:setSkipEnabled(true)

	table.insert(roomConnections, session.wordBuffer.changed:Connect(refresh))
	table.insert(roomConnections, session.energyReservoirs.changed:Connect(refresh))
	table.insert(roomConnections, InputCategorizer.lastInputCategoryChanged:Connect(refresh))
	table.insert(roomConnections, RunService.RenderStepped:Connect(function(dt: number)
		highlights:step(dt)
	end))
	refresh()
	log:info("in the tutorial room", arenaId)
end

local function leaveRoom()
	if not roomId then
		return
	end
	roomId = nil
	arrowOwed = true
	for _, connection in roomConnections do
		connection:Disconnect()
	end
	table.clear(roomConnections)
	cancelTimers()
	highlights:setLetter(nil, nil)
	highlights:setTarget(nil)
	prompt:setCardShown(false, false)
	prompt:setSkipShown(false)
end

-- Safe to call any number of times: the arena attribute and the streamed-in
-- slot arrive in either order.
local function evaluate()
	local arenaId = player:GetAttribute(Arena.ID_ATTRIBUTE)
	if roomId and arenaId ~= roomId then
		leaveRoom()
	end
	if type(arenaId) ~= "string" then
		return
	end

	if arenaId == Arena.LOBBY_ID then
		if arrowOwed then
			arrowOwed = false
			hubArrow:show()
		end
	elseif not roomId and Arena.slotModeOf(arenaId) == TutorialConstants.MODE_KEY then
		enterRoom(arenaId)
	elseif arenaId ~= roomId then
		-- Any other arena ends the pointing.
		arrowOwed = false
		hubArrow:hide()
	end
end

local function onSpellResolved(spec: any)
	if roomId and spec.color == TutorialConstants.COLOR then
		hasCast = true
		refresh()
	end
end

local function onSkip()
	if not roomId or skipTimer then
		return
	end
	prompt:setSkipEnabled(false)
	leaveRequestRemote:FireServer()
	skipTimer = task.delay(Config.SKIP_RETRY_SEC, function()
		skipTimer = nil
		prompt:setSkipEnabled(true)
	end)
end

local function destroy()
	leaveRoom()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	hubArrow:destroy()
	highlights:destroy()
	prompt:destroy()
end

table.insert(connections, prompt.skipActivated:Connect(onSkip))
table.insert(connections, CastAction.spellResolved:Connect(onSpellResolved))
table.insert(connections, player:GetAttributeChangedSignal(Arena.ID_ATTRIBUTE):Connect(evaluate))
table.insert(connections, CollectionService:GetInstanceAddedSignal(Arena.SLOT_TAG):Connect(evaluate))
script.Destroying:Connect(destroy)
evaluate()

log:info("ready")
