--!strict

----------------------------------------------------------------------
-- PvPBotDuel
----------------------------------------------------------------------
-- One human against the session's bot opponent. PvPDuel's clock,
-- countdown, respawn, spawn tag and `isDuel`, with these differences — see
-- `wiki/design/bot-duel.md`:
--
--   - The first defeat ends it: `BOT_DUEL_KILL_LIMIT`, which the duel's
--     Workspace attribute does not touch.
--   - A trade has no winner. The win check runs once a second, so both
--     sides can have reached the limit by the time it looks, and the score
--     table does not say who fell first.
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
	config.scoreLimit = GameModeConstants.BOT_DUEL_KILL_LIMIT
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

function PvPBotDuel.checkWinCondition(scores: { [any]: any }, _arenaId: string): (boolean, number?, string?)
	if not hasHuman(scores) then
		return true, nil, RoundOutcome.Abandoned
	end
	local reached = 0
	local winnerId: number? = nil
	for combatant, score in scores do
		if score.kills >= GameModeConstants.BOT_DUEL_KILL_LIMIT then
			reached += 1
			winnerId = combatant.UserId
		end
	end
	if reached == 0 then
		return false, nil, nil
	end
	return true, if reached == 1 then winnerId else nil, RoundOutcome.ScoreLimit
end

function PvPBotDuel.getRoundLeader(scores: { [any]: any }, arenaId: string): (number?, string?)
	if not hasHuman(scores) then
		return nil, RoundOutcome.Abandoned
	end
	return PvPDuel.getRoundLeader(scores :: any, arenaId)
end

function PvPBotDuel.onRoundStart(_arenaId: string)
end

function PvPBotDuel.onRoundEnd(_arenaId: string)
end

return PvPBotDuel
