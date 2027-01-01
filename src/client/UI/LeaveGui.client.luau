--!strict

----------------------------------------------------------------------
-- LeaveGui
----------------------------------------------------------------------
-- The way out of an arena: a small door button in the TopRight stack and
-- a confirm panel. Nothing opens by itself; going home is offered only to a
-- player who asks for it. LobbyService decides and does the move.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local LeaveButtonBuilder = require(ReplicatedStorage.Shared.Hud.LeaveButtonBuilder)
local LeaveButtonConfig = require(ReplicatedStorage.Shared.Hud.LeaveButtonConfig)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local PortalPanelBuilder = require(ReplicatedStorage.Shared.Hud.PortalPanelBuilder)

local log = Logger.new("LeaveGui")

local leaveRequestRemote = ReplicatedStorage.Shared.Lobby.Remotes.LeaveRequest :: RemoteEvent

local button = LeaveButtonBuilder.build()
HudLayoutManager:register("TopRight", button.gui, HudGate.Policy.ArenaOnly)
HudLayoutManager:growOnTouch(button.gui)

local panel = PortalPanelBuilder.build()
panel.gui.Name = "LeavePanel"
panel:setTitle(LeaveButtonConfig.CONFIRM_TITLE)
panel:setStatus(LeaveButtonConfig.CONFIRM_STATUS)
panel:setPrimaryText(LeaveButtonConfig.CONFIRM_PRIMARY)
panel:setCancelText(LeaveButtonConfig.CONFIRM_CANCEL)
-- `Always`, and closed below on every state change: this script owns when
-- the panel shows, as PortalGui does.
HudLayoutManager:register("Center", panel.gui, HudGate.Policy.Always)

local open = false

local function setOpen(value: boolean)
	if open ~= value then
		open = value
		panel:setShown(value)
	end
end

button.activated:Connect(function()
	setOpen(not open)
end)

panel.cancelled:Connect(function()
	setOpen(false)
end)

panel.confirmed:Connect(function()
	setOpen(false)
	leaveRequestRemote:FireServer()
end)

HudGate.stateChanged:Connect(function()
	setOpen(false)
end)

log:info("ready")
