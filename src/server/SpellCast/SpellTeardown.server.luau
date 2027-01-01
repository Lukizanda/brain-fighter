--!strict

----------------------------------------------------------------------
-- SpellTeardown
----------------------------------------------------------------------
-- Ends every storm, every plant and every Flame Cloak in an arena when its round ends or the
-- arena closes. Each of them (shared/Skills/Storm, Pootunia and FlameCloak) watches its
-- own clock and its caster.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local FlameCloak = require(ReplicatedStorage.Shared.Skills.FlameCloak)
local Pootunia = require(ReplicatedStorage.Shared.Skills.Pootunia)
local Storm = require(ReplicatedStorage.Shared.Skills.Storm)
local ArenaLifecycle = require(ServerScriptService.Server.Arena.ArenaLifecycle)

local roundEndedEvent = ServerScriptService.Server.GameMode.Events.RoundEnded :: BindableEvent

local function endSpells(arenaId: string)
	Storm.endArena(arenaId)
	Pootunia.endArena(arenaId)
	FlameCloak.endArena(arenaId)
end

roundEndedEvent.Event:Connect(function(_winnerId: any, _winnerName: any, arenaId: any)
	if type(arenaId) == "string" then
		endSpells(arenaId)
	end
end)
-- An instanced arena closed mid-round fires no RoundEnded.
ArenaLifecycle.onClosing(endSpells)
