--!strict

----------------------------------------------------------------------
-- MeteorVisuals
----------------------------------------------------------------------
-- Sudden death's meteors on this client: what the server says falls
-- (`MeteorFalls`) and when it is over (`MeteorsCleared`). MeteorField draws.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local MeteorField = require(script.Parent.MeteorField)

local bossEvents = ReplicatedStorage.Shared.Boss.BossEvents
local meteorFallsRemote = bossEvents:WaitForChild("MeteorFalls") :: RemoteEvent
local meteorsClearedRemote = bossEvents:WaitForChild("MeteorsCleared") :: RemoteEvent

local connections = {
	meteorFallsRemote.OnClientEvent:Connect(MeteorField.fall),
	meteorsClearedRemote.OnClientEvent:Connect(MeteorField.clear),
}

script.Destroying:Connect(function()
	for _, connection in connections do
		connection:Disconnect()
	end
	MeteorField.clear()
end)

Logger.new("MeteorVisuals"):info("ready")
