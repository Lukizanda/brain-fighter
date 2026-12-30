--!strict

----------------------------------------------------------------------
-- bot_duel_has_two_rows — the bot is scored but not seated
----------------------------------------------------------------------
-- A PvPBotDuel session with one human (roster only, as in
-- duel_waits_for_two) starts, has a score row for each side, offers no
-- further seat, and keeps the roster human-only. The bot is then handed
-- the kill limit so the REAL round loop resolves a bot win: winner id,
-- winner name, outcome. A human kill is recorded too. Neither the round
-- start, the deaths nor the kill may move the human's leaderstats, which
-- are seeded with a value no score here can produce.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local PvPBotDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPBotDuel)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local roundEndedEvent = ServerScriptService.Server.GameMode.Events.RoundEnded :: BindableEvent

local TEST_ARENA = "BotDuelTestRows"
local ROUND_START_TIMEOUT_SEC = GameModeConstants.DUEL_COUNTDOWN_SEC + 3
-- The win condition is checked once a second.
local ROUND_END_TIMEOUT_SEC = 3
local POLL_SEC = 0.1
local SEED_CAUSE = "bot_duel_test"
-- A mirrored score would overwrite this with a single-digit number.
local LEADERSTAT_SENTINEL = 777

type Ctx = {
	player: Player?,
	botSession: SessionRegistry.Session?,
	botConnection: RBXScriptConnection?,
	botEnded: { { winnerId: number?, winnerName: string?, outcome: string? } },
	botSeats: number?,
	botRosterSize: number?,
	botCombatants: number?,
	botRows: boolean?,
	botWentActive: boolean?,
	botUserId: number?,
	botHumanKills: number?,
	botStats: { IntValue }?,
	botStatsOriginal: { number }?,
}

-- The player's Kills and Deaths values, or nil if either is missing.
local function leaderstatsOf(player: Player): { IntValue }?
	local folder = player:FindFirstChild("leaderstats")
	local kills = folder and folder:FindFirstChild("Kills")
	local deaths = folder and folder:FindFirstChild("Deaths")
	if not (kills and kills:IsA("IntValue") and deaths and deaths:IsA("IntValue")) then
		return nil
	end
	return { kills, deaths }
end

local function waitUntil(timeoutSec: number, done: () -> boolean)
	local deadline = os.clock() + timeoutSec
	while not done() and os.clock() < deadline do
		task.wait(POLL_SEC)
	end
end

return {
	name = "bot_duel_has_two_rows",

	setup = function(ctx: Ctx)
		ctx.botEnded = {}
		ctx.botSession = SessionRegistry.create(TEST_ARENA, PvPBotDuel)
		ctx.botConnection = roundEndedEvent.Event:Connect(
			function(winnerId: number?, winnerName: string?, arenaId: string, outcome: string?)
				if arenaId == TEST_ARENA then
					table.insert(ctx.botEnded, { winnerId = winnerId, winnerName = winnerName, outcome = outcome })
				end
			end
		)
	end,

	run = function(ctx: Ctx)
		local session = ctx.botSession
		local player = ctx.player
		if not session or not player then
			return
		end
		local opponent = session:getOpponent()
		if not opponent then
			return
		end

		local stats = leaderstatsOf(player)
		if not stats then
			return
		end
		ctx.botStats = stats
		ctx.botStatsOriginal = { stats[1].Value, stats[2].Value }
		for _, value in stats do
			value.Value = LEADERSTAT_SENTINEL
		end
		ctx.botUserId = opponent.UserId

		session:addPlayer(player)
		ctx.botSeats = session:freeSeats()
		ctx.botRosterSize = #session:getPlayers()
		ctx.botCombatants = #session:getCombatants()

		session:start()
		waitUntil(ROUND_START_TIMEOUT_SEC, function()
			return session:isActive()
		end)
		ctx.botWentActive = session:isActive()

		local tracker = session:getScoreTracker()
		ctx.botRows = tracker:getScore(player) ~= nil
			and tracker:getScore(opponent) ~= nil
			and #tracker:getMembers() == 2

		for _ = 1, PvPBotDuel.getConfig().scoreLimit do
			session:recordKill(opponent, player, SEED_CAUSE)
		end
		waitUntil(ROUND_END_TIMEOUT_SEC, function()
			return #ctx.botEnded > 0
		end)

		-- After the round has resolved, so it cannot decide the winner.
		session:recordKill(player, opponent, SEED_CAUSE)
		local score = tracker:getScore(player)
		ctx.botHumanKills = score and score.kills
	end,

	teardown = function(ctx: Ctx)
		if ctx.botConnection then
			ctx.botConnection:Disconnect()
		end
		SessionRegistry.destroy(TEST_ARENA)
		if ctx.botStats and ctx.botStatsOriginal then
			for index, value in ctx.botStats do
				value.Value = ctx.botStatsOriginal[index]
			end
		end
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if not ctx.player or not ctx.botSession then
			return false, "no player on the server — nothing to seat"
		end
		if not ctx.botSession:getOpponent() then
			return false, "a PvPBotDuel session has no opponent"
		end
		if not ctx.botStats then
			return false, "the player has no leaderstats Kills/Deaths — the mirror check would be vacuous"
		end
		if ctx.botSeats ~= 0 then
			return false, string.format("a seated bot duel still offers %s seats", tostring(ctx.botSeats))
		end
		if ctx.botRosterSize ~= 1 or ctx.botCombatants ~= 2 then
			return false, string.format("expected 1 on the roster and 2 combatants, got %s and %s",
				tostring(ctx.botRosterSize), tostring(ctx.botCombatants))
		end
		if not ctx.botWentActive then
			return false, "a bot duel with one human never reached Active"
		end
		if not ctx.botRows then
			return false, "the session does not have exactly two score rows"
		end
		local ended = ctx.botEnded[1]
		if not ended then
			return false, "the bot reaching the kill limit did not end the round"
		end
		if ended.winnerId ~= ctx.botUserId
			or ended.winnerName ~= GameModeConstants.BOT_OPPONENT_NAME
			or ended.outcome ~= GameModeConstants.RoundOutcome.ScoreLimit
		then
			return false, string.format("bot win reported as id=%s name=%s outcome=%s",
				tostring(ended.winnerId), tostring(ended.winnerName), tostring(ended.outcome))
		end
		if ctx.botHumanKills ~= 1 then
			return false, string.format("the human's kill was not scored (kills=%s)", tostring(ctx.botHumanKills))
		end
		local kills, deaths = ctx.botStats[1].Value, ctx.botStats[2].Value
		-- Teardown has not run yet, so these are what the session left.
		if kills ~= LEADERSTAT_SENTINEL or deaths ~= LEADERSTAT_SENTINEL then
			return false, string.format("bot-duel scores reached leaderstats: kills=%d deaths=%d", kills, deaths)
		end
		return true, nil
	end,
}
