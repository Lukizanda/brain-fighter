--!strict

----------------------------------------------------------------------
-- StormTeardown
----------------------------------------------------------------------
-- Ends every storm in an arena when its round ends or the arena closes. The
-- storm itself (shared/Skills/Storm) watches its clock and its caster.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Storm = require(ReplicatedStorage.Shared.Skills.Storm)
local ArenaLifecycle = require(ServerScriptService.Server.Arena.ArenaLifecycle)

local roundEndedEvent = ServerScriptService.Server.GameMode.Events.RoundEnded :: BindableEvent

roundEndedEvent.Event:Connect(function(_winnerId: any, _winnerName: any, arenaId: any)
	if type(arenaId) == "string" then
		Storm.endArena(arenaId)
	end
end)
-- An instanced arena closed mid-round fires no RoundEnded.
ArenaLifecycle.onClosing(Storm.endArena)
