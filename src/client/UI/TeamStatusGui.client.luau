--!strict

----------------------------------------------------------------------
-- TeamStatusGui
----------------------------------------------------------------------
-- The strip at the top of the hub while a team gathers: how many more are
-- needed or how long is left, with Cancel, for somebody who is ready; for
-- everybody else, who is looking for a team. A ready player can therefore
-- wander off and still see and stop it.
--
-- Everything comes from attributes LobbyService publishes on the door and on
-- the player. HudGate takes the strip away in an arena.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local TeamStatusBuilder = require(ReplicatedStorage.Shared.Hud.TeamStatusBuilder)
local TeamStatusRules = require(ReplicatedStorage.Shared.Hud.TeamStatusRules)
local Lobby = require(ReplicatedStorage.Shared.Lobby)
local WorldText = require(ReplicatedStorage.Shared.Localization.WorldText)

-- A countdown in whole seconds needs no more than this.
local REFRESH_SEC = 0.2

local ATTR = Lobby.Attributes
local player = Players.LocalPlayer
local portalRequestRemote = ReplicatedStorage.Shared.Lobby.Remotes.PortalRequest :: RemoteEvent

local handle = TeamStatusBuilder.build()
handle.screenGui.DisplayOrder = HudConstants.LAYERS.Overlay
handle.screenGui.Parent = player:WaitForChild("PlayerGui")
-- `Enabled` is the gate's from here on; this script toggles the panel.
HudGate.bindScreenGui(handle.screenGui, HudGate.Policy.LobbyOnly)
HudLayoutManager:attachScale(handle.screenGui)
HudLayoutManager:growOnTouch(handle.panel)

local connection: RBXScriptConnection? = nil
local refreshLoop: thread? = nil

-- Nil for a door that gathers no team.
local function doorOf(portal: Instance): TeamStatusRules.Door?
	local teamMin = portal:GetAttribute(ATTR.TeamMin)
	local key = portal:GetAttribute(ATTR.ModeLabel)
	if type(teamMin) ~= "number" or type(key) ~= "string" then
		return nil
	end
	local waiting = portal:GetAttribute(ATTR.Waiting)
	local startsAt = portal:GetAttribute(ATTR.StartsAt)
	local caller = portal:GetAttribute(ATTR.Caller)
	return {
		key = key,
		name = WorldText.textFor(key) or key,
		waiting = if type(waiting) == "number" then waiting else 0,
		teamMin = teamMin,
		startsAt = if type(startsAt) == "number" then startsAt else nil,
		caller = if type(caller) == "string" then caller else nil,
	}
end

local function refresh()
	local waitingAt = player:GetAttribute(Lobby.WAITING_AT_ATTRIBUTE)
	local own = if type(waitingAt) == "string" then waitingAt else nil
	local now = workspace:GetServerTimeNow()
	local shown: TeamStatusRules.Status? = nil
	for _, portal in CollectionService:GetTagged(Lobby.PORTAL_TAG) do
		local door = doorOf(portal)
		local status = door and TeamStatusRules.statusFor(door, own, now)
		-- The player's own door speaks over anybody else's.
		if door and status and (not shown or door.key == own) then
			shown = status
		end
	end
	handle:show(shown and shown.text, shown ~= nil and shown.canCancel)
end

local function enable()
	if refreshLoop then
		return
	end
	connection = handle.cancelled:Connect(function()
		portalRequestRemote:FireServer(nil, "cancel")
	end)
	refreshLoop = task.spawn(function()
		while true do
			refresh()
			task.wait(REFRESH_SEC)
		end
	end)
end

-- Reversible: the strip hides until `enable`.
local function disable()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	if refreshLoop then
		task.cancel(refreshLoop)
		refreshLoop = nil
	end
	handle:show(nil, false)
end

enable()
script.Destroying:Connect(function()
	disable()
	handle:destroy()
end)
