--!strict

----------------------------------------------------------------------
-- PvPBotDuel
----------------------------------------------------------------------
-- One human against the session's bot opponent. PvPDuel's kill limit,
-- clock, countdown, respawn and spawn tag, with these differences — see
-- `wiki/design/bot-duel.md`:
--
--   - `minPlayers = maxPlayers = BOT_DUEL_PLAYERS` (1). The bot is not on
--     the roster; `botOpponent` gives it a score row.
--   - No forfeit rule: a roster of one is this mode's normal state. A score
--     table with no human left ends as `Abandoned`.
--   - `allowsPvP = false`: no other player may damage the duellist. The
--     bot's hits have no source player, so the PvP gate never sees them.
--   - `countsForLeaderstats = false`.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combatant = require(ReplicatedStorage.Shared.GameMode.Combatant)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local PvPDuel = require(script.Parent.PvPDuel)

local RoundOutcome = GameModeConstants.RoundOutcome

-- The template each duellist's arena is cloned from, in
-- ServerStorage.ArenaTemplates (place-file content). Naming one is what makes
-- the portal instanced.
local ARENA_TEMPLATE = "BotDuel"

local PvPBotDuel = {}

PvPBotDuel.name = "Bot Duel"

local function hasHuman(scores: { [any]: any }): boolean
	for key in scores do
		if not Combatant.isBot(key) then
			return true
		end
	end
	return false
end

function PvPBotDuel.getConfig()
	local config: any = PvPDuel.getConfig()
	config.minPlayers = GameModeConstants.BOT_DUEL_PLAYERS
	config.maxPlayers = GameModeConstants.BOT_DUEL_PLAYERS
	config.allowsPvP = false
	config.botOpponent = true
	config.countsForLeaderstats = false
	config.arenaTemplate = ARENA_TEMPLATE
	return config
end

function PvPBotDuel.onPlayerJoin(player: Player)
	PvPDuel.onPlayerJoin(player)
end

function PvPBotDuel.onPlayerKill(_killer: any, _victim: any, _cause: string): number
	return 1
end

function PvPBotDuel.checkWinCondition(scores: { [any]: any }, arenaId: string): (boolean, number?, string?)
	if not hasHuman(scores) then
		return true, nil, RoundOutcome.Abandoned
	end
	-- Only the kill-limit half of the duel rule applies here; its forfeit
	-- and empty-table answers are dropped.
	local ended, winnerId, outcome = PvPDuel.checkWinCondition(scores :: any, arenaId)
	if outcome == RoundOutcome.ScoreLimit then
		return ended, winnerId, outcome
	end
	return false, nil, nil
end

function PvPBotDuel.getRoundLeader(scores: { [any]: any }, arenaId: string): (number?, string?)
	if not hasHuman(scores) then
		return nil, RoundOutcome.Abandoned
	end
	return PvPDuel.getRoundLeader(scores :: any, arenaId)
end

-- PvPDuel snapshots the kill limit per arena id, and an arena runs only one
-- of the two modes, so sharing its table is safe.
function PvPBotDuel.onRoundStart(arenaId: string)
	PvPDuel.onRoundStart(arenaId)
end

function PvPBotDuel.onRoundEnd(arenaId: string)
	PvPDuel.onRoundEnd(arenaId)
end

return PvPBotDuel
