--!strict

----------------------------------------------------------------------
-- PlayerDataService
----------------------------------------------------------------------
-- Gives PlayerData its store and follows players in and out. In Studio the
-- store is ProfileStore's in-memory mock, so a playtest never writes a real
-- player's data (and remembers nothing once it stops).
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local PlayerData = require(script.Parent.PlayerData)
local Constants = require(script.Parent.PlayerDataConstants)
local ProfileStore = require(script.Parent.ProfileStore)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local log = Logger.new("PlayerDataService")

local connections: { RBXScriptConnection } = {}
local destroyed = false

local function onPlayerAdded(player: Player)
	task.spawn(PlayerData.load, player)
end

local PlayerDataService = {}

function PlayerDataService.enable()
	if destroyed or #connections > 0 then
		return
	end
	table.insert(connections, Players.PlayerAdded:Connect(onPlayerAdded))
	table.insert(connections, Players.PlayerRemoving:Connect(PlayerData.release))
	-- After connecting, so nobody joins between the two; load ignores a repeat.
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

-- Reversible: every session is saved and ended, and enable() loads them again.
function PlayerDataService.disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	PlayerData.releaseAll()
end

function PlayerDataService.destroy()
	PlayerDataService.disable()
	destroyed = true
end

local profileStore: any = ProfileStore.New(Constants.STORE_NAME, Constants.TEMPLATE)
local isStudio = RunService:IsStudio()
PlayerData.start(if isStudio then profileStore.Mock else profileStore)

PlayerDataService.enable()
-- ProfileStore holds the server open until the ended sessions are written.
game:BindToClose(PlayerDataService.destroy)

log:info(`ready — store "{Constants.STORE_NAME}"{if isStudio then " (mock: nothing is saved)" else ""}`)
