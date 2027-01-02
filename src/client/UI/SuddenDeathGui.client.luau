--!strict

----------------------------------------------------------------------
-- SuddenDeathGui
----------------------------------------------------------------------
-- Announces sudden death once, as the boss fight's clock runs out. The timer
-- strip says it from then on (RoundTimerGui), and who is out is DeathScreenGui's.
-- A client that hears of it late does not announce it any more.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local InputCategorizer = require(ReplicatedStorage.Shared.Core.InputCategorizer)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local SuddenDeathBuilder = require(ReplicatedStorage.Shared.Hud.SuddenDeathBuilder)
local C = require(ReplicatedStorage.Shared.Hud.SuddenDeathConfig)

-- The fields of the GameStateChanged payload this script reads
-- (RoundManager._broadcastState).
type GameStatePayload = { roundState: string, suddenDeathAt: number? }

local log = Logger.new("SuddenDeathGui")
local gameStateChangedRemote = ReplicatedStorage.Shared.GameMode.Remotes.GameStateChanged :: RemoteEvent

local handle = SuddenDeathBuilder.build()
handle.screenGui.DisplayOrder = HudConstants.LAYERS.Overlay
handle.screenGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
HudGate.bindScreenGui(handle.screenGui, HudGate.Policy.ArenaOnly)
HudLayoutManager:attachScale(handle.screenGui)

-- Made once and kept: a new Sound is silent while it loads.
local sound = Instance.new("Sound")
sound.Name = C.SOUND_NAME
sound.SoundId = C.SOUND_ID
sound.Volume = C.SOUND_VOLUME
sound.Parent = SoundService

-- The one already announced, and the thread that takes the banner down.
local announced: number? = nil
local hiding: thread? = nil

local function hide()
	if hiding then
		task.cancel(hiding)
		hiding = nil
	end
	handle:hide()
end

local function announce(leftSec: number)
	hide()
	handle:setTouch(HudLayoutManager:isTouch())
	handle:show()
	sound:Play()
	hiding = task.delay(leftSec, function()
		hiding = nil
		handle:hide()
	end)
	log:info("announced")
end

local connections = {
	gameStateChangedRemote.OnClientEvent:Connect(function(state: GameStatePayload)
		local startedAt = if state.roundState == GameModeConstants.RoundState.Active then state.suddenDeathAt else nil
		if startedAt == announced then
			return
		end
		announced = startedAt
		local leftSec = if startedAt then startedAt + C.SHOW_SEC - workspace:GetServerTimeNow() else 0
		if leftSec > 0 then
			announce(leftSec)
		else
			hide()
		end
	end),
	InputCategorizer.lastInputCategoryChanged:Connect(function()
		handle:setTouch(HudLayoutManager:isTouch())
	end),
}

script.Destroying:Connect(function()
	for _, connection in connections do
		connection:Disconnect()
	end
	hide()
	sound:Destroy()
	handle:destroy()
end)

log:info("ready")
