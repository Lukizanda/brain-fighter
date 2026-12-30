--!strict

----------------------------------------------------------------------
-- bot_duel_rules — the rules of a duel against the bot
----------------------------------------------------------------------
-- As duel_win_condition: PvPBotDuel's win condition and time-out leader
-- are pure functions of a score table, checked against a hand-built one
-- with a fake human and a real `Combatant`. Also pins the config shape:
-- one human seat, a bot opponent, no PvP, nothing on leaderstats.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Combatant = require(ReplicatedStorage.Shared.GameMode.Combatant)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local PvPBotDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPBotDuel)
local PvPDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPDuel)

local RoundOutcome = GameModeConstants.RoundOutcome

local TEST_ARENA = "BotDuelTestRules"

local function entry(kills: number)
	return { kills = kills, deaths = 0, assists = 0 }
end

return {
	name = "bot_duel_rules",

	verify = function(_ctx): (boolean, string?)
		local failures: { string } = {}
		local function expect(label: string, ok: boolean)
			if not ok then
				table.insert(failures, label)
			end
		end

		local human: any = { UserId = 1001, Name = "Duellist1001" }
		local bot = Combatant.new()

		local config = PvPBotDuel.getConfig()
		local duel = PvPDuel.getConfig()
		local limit = config.scoreLimit

		expect("minPlayers is not BOT_DUEL_PLAYERS", config.minPlayers == GameModeConstants.BOT_DUEL_PLAYERS)
		expect("maxPlayers is not BOT_DUEL_PLAYERS", config.maxPlayers == GameModeConstants.BOT_DUEL_PLAYERS)
		expect("botOpponent is not true", config.botOpponent == true)
		expect("allowsPvP is not false", config.allowsPvP == false)
		expect("isDuel is not true", config.isDuel == true)
		expect("countsForLeaderstats is not false", config.countsForLeaderstats == false)
		expect("spawn tag is not PvPArena", config.spawnTag == Arena.SpawnTags.PvPArena)
		expect("kill limit is not BOT_DUEL_KILL_LIMIT", limit == GameModeConstants.BOT_DUEL_KILL_LIMIT)
		expect("clock differs from the duel's", config.timeLimit == duel.timeLimit)
		expect("countdown differs from the duel's", config.countdownSec == duel.countdownSec)
		expect("respawn differs from the duel's", config.respawnTime == duel.respawnTime)
		local after = PvPDuel.getConfig()
		expect("the duel's own config was changed",
			after.allowsPvP == true and after.botOpponent == nil and after.scoreLimit == duel.scoreLimit)

		PvPBotDuel.onRoundStart(TEST_ARENA)

		local function check(humanKills: number, botKills: number): (boolean, number?, string?)
			return PvPBotDuel.checkWinCondition({ [human] = entry(humanKills), [bot] = entry(botKills) }, TEST_ARENA)
		end

		local ended = check(0, 0)
		expect("a fresh bot duel ended on its first tick", ended == false)
		ended = check(limit - 1, limit - 1)
		expect("a bot duel one kill short of the limit ended", ended == false)

		local humanEnded, humanWinner, humanOutcome = check(limit, limit - 1)
		expect("the human reaching the limit did not win",
			humanEnded == true and humanWinner == human.UserId and humanOutcome == RoundOutcome.ScoreLimit)
		local botEnded, botWinner, botOutcome = check(limit - 1, limit)
		expect("the bot reaching the limit did not win",
			botEnded == true and botWinner == bot.UserId and botOutcome == RoundOutcome.ScoreLimit)

		-- Both fell between two checks: over, with nobody credited.
		local tradeEnded, tradeWinner, tradeOutcome = check(limit, limit)
		expect("a trade is not a finished duel without a winner",
			tradeEnded == true and tradeWinner == nil and tradeOutcome == RoundOutcome.ScoreLimit)

		-- No forfeit: one human row is the normal state, with or without the bot's.
		ended = PvPBotDuel.checkWinCondition({ [human] = entry(0) }, TEST_ARENA)
		expect("a roster of one was treated as a forfeit", ended == false)

		local gone, nobody, abandoned = PvPBotDuel.checkWinCondition({ [bot] = entry(limit) }, TEST_ARENA)
		expect("a duel with no human left is not Abandoned with no winner",
			gone == true and nobody == nil and abandoned == RoundOutcome.Abandoned)

		local leader, timeUp = PvPBotDuel.getRoundLeader({ [human] = entry(1), [bot] = entry(2) }, TEST_ARENA)
		expect("time-out leader is not the bot with more kills",
			leader == bot.UserId and timeUp == RoundOutcome.TimeUp)
		leader, timeUp = PvPBotDuel.getRoundLeader({ [human] = entry(2), [bot] = entry(1) }, TEST_ARENA)
		expect("time-out leader is not the human with more kills",
			leader == human.UserId and timeUp == RoundOutcome.TimeUp)
		local tied, draw = PvPBotDuel.getRoundLeader({ [human] = entry(1), [bot] = entry(1) }, TEST_ARENA)
		expect("level kills is not a draw", tied == nil and draw == RoundOutcome.Draw)

		PvPBotDuel.onRoundEnd(TEST_ARENA)

		if #failures > 0 then
			return false, table.concat(failures, "; ")
		end
		return true, nil
	end,
}
