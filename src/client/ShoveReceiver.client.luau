--!strict

----------------------------------------------------------------------
-- ShoveReceiver
----------------------------------------------------------------------
-- Applies a push the server decided to this player's own character, which
-- only this client simulates (Skills/Shove).
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shove = require(ReplicatedStorage.Shared.Skills.Shove)
local ShoveConstants = require(ReplicatedStorage.Shared.Skills.ShoveConstants)

local player = Players.LocalPlayer
local remotes = ReplicatedStorage.Shared.Skills:WaitForChild("Remotes")
local remote = remotes:WaitForChild(ShoveConstants.REMOTE_NAME) :: RemoteEvent

remote.OnClientEvent:Connect(function(direction: any, studs: any)
	local character = player.Character
	if character and typeof(direction) == "Vector3" and typeof(studs) == "number" then
		Shove.apply(character, direction, studs)
	end
end)
