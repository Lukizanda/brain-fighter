--!strict

----------------------------------------------------------------------
-- PlayerStatsService
----------------------------------------------------------------------
-- Connects the game's events to StatsRules and the rules to PlayerData.
-- Listens only: no gameplay system knows stats exist.
--
-- Fires Events.StatsChanged (player, kind, stats) after a player's saved stats
-- changed. `stats` is a copy of the new values: events arrive late, and by then
-- a player who left has no data to read.
--
-- Tells each player in the arena their Brain score as the boss dies
-- (Shared.PlayerStats.Remotes.BrainScored), for the victory screen.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BrainScoreTypes = require(ReplicatedStorage.Shared.PlayerStats.BrainScoreTypes)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local PvPDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPDuel)

local server = ServerScriptService.Server
local BossFights = require(server.Boss.Scripts.BossFights)
local PlayerData = require(server.PlayerData.PlayerData)
local SessionRegistry = require(server.GameMode.Scripts.SessionRegistry)

local BrainScore = require(script.Parent.BrainScore)
local PlayerStatsConstants = require(script.Parent.PlayerStatsConstants)
local StatsCalendar = require(script.Parent.StatsCalendar)
local StatsRules = require(script.Parent.StatsRules)

local log = Logger.new("PlayerStats")

local wordMemorizedEvent = server.Economy.Events.WordMemorized :: BindableEvent
local roundStartedEvent = server.GameMode.Events.RoundStarted :: BindableEvent
local roundEndedEvent = server.GameMode.Events.RoundEnded :: BindableEvent
local bossDefeatedEvent = ReplicatedStorage.Shared.Boss.BossEvents.BossDefeated :: BindableEvent
-- (player: Player, kind: PlayerStatsConstants.Kind, stats: StatFields.Summary)
local statsChangedEvent = script.Parent.Events.StatsChanged :: BindableEvent

-- (player: Player, total: number, week: number, mates: { number }): after the
-- StatsChanged of the same win. `mates` are user ids, which must not be saved
-- under the player's key (Leaderboards/TeamMates).
local teamScoredEvent = script.Parent.Events.TeamScored :: BindableEvent

local brainScoredRemote = ReplicatedStorage.Shared.PlayerStats.Remotes.BrainScored :: RemoteEvent

local function onChanged(player: Player, kind: PlayerStatsConstants.Kind)
	local stats = PlayerData.getStats(player, StatsCalendar.weekNumber(os.time()))
	if stats then
		local week = stats.week
		log:info(`{player.Name} {kind} — week {week.number}: {week.wordCount} words, {week.duelsWon} duels, `
			.. `solo {week.bestSoloMs or "none"} ms, `
			.. `score solo {week.bestSoloScore or "none"}, team {week.bestTeamScore or "none"}; ever: {stats.wordCount} words, {stats.duelsWon} duels, `
			.. `solo {stats.bestSoloMs or "none"} ms, `
			.. `score solo {stats.bestSoloScore or "none"}, team {stats.bestTeamScore or "none"}, `
			.. `{stats.bossKills} boss kills, `
			.. `best word {if stats.bestWord then `{stats.bestWord.word} ({stats.bestWord.energy})` else "none"}`)
	end
	statsChangedEvent:Fire(player, kind, stats)
end

local function fightOf(arenaId: string): StatsRules.Fight?
	local fight = BossFights.get(arenaId)
	if not fight then
		return nil
	end
	local joinedFractions: { [number]: number } = {}
	for _, fighter in fight.list do
		joinedFractions[fighter.userId] = fighter.joinedFraction
	end
	return {
		isSolo = fight.isSolo,
		lengthSec = fight.lengthSec,
		deedsOf = function(userId: number): BrainScore.Deeds
			local deeds = fight.deedsOf(userId)
			return {
				joinedFraction = joinedFractions[userId],
				deaths = deeds.deaths,
				words = deeds.words,
				damage = deeds.damage,
			}
		end,
	}
end

local function onScored(player: Player, message: BrainScoreTypes.Message)
	local score, refusal = message.score, message.refusal
	if score then
		log:info(`{player.Name} Brain score ({score.kind}) {score.total}{if score.isNewBest then ", new best" else ""}: `
			.. `{score.seconds} s = {score.speedPoints}, {score.deaths} deaths = {score.alivePoints}, `
			.. `{score.words} words = {score.wordPoints}`)
	elseif refusal then
		log:info(`{player.Name} gets no Brain score: {refusal.reason}`)
	end
	if player.Parent then
		brainScoredRemote:FireClient(player, message)
	end
end

local rules = StatsRules.new({
	now = os.time,
	rosterOf = function(arenaId: string): { Player }
		return SessionRegistry.rosterOf(arenaId) or {}
	end,
	fightOf = fightOf,
	isPlayerDuel = function(arenaId: string): boolean
		local session = SessionRegistry.forArena(arenaId)
		return session ~= nil and session:getMode() == PvPDuel
	end,
	recordWord = PlayerData.recordWord,
	recordBossKill = PlayerData.recordBossKill,
	recordDuelWin = PlayerData.recordDuelWin,
	onChanged = onChanged,
	onScored = onScored,
	onTeamScored = function(player: Player, total: number, week: number, mates: { number })
		teamScoredEvent:Fire(player, total, week, mates)
	end,
})

local connections: { RBXScriptConnection } = {}
local destroyed = false

local PlayerStatsService = {}

function PlayerStatsService.enable()
	if destroyed or #connections > 0 then
		return
	end
	table.insert(connections, wordMemorizedEvent.Event:Connect(
		function(player: Player, word: string, energyByColor: { [string]: number }?)
			rules:onWordMemorized(player, word, energyByColor)
		end))
	table.insert(connections, bossDefeatedEvent.Event:Connect(function(arenaId: string)
		rules:onBossDefeated(arenaId)
	end))
	table.insert(connections, roundStartedEvent.Event:Connect(function(roster: { Player }?, arenaId: string?)
		-- Older callers fire this with neither.
		if roster and arenaId then
			rules:onRoundStarted(roster, arenaId)
		end
	end))
	table.insert(connections, roundEndedEvent.Event:Connect(
		function(winnerId: number?, _winnerName: string?, arenaId: string?, _outcome: string?)
			if arenaId then
				rules:onRoundEnded(winnerId, arenaId)
			end
		end))
end

-- Reversible: nothing is counted until enable().
function PlayerStatsService.disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

function PlayerStatsService.destroy()
	PlayerStatsService.disable()
	destroyed = true
end

PlayerStatsService.enable()
game:BindToClose(PlayerStatsService.destroy)

log:info(`ready — week {StatsCalendar.weekNumber(os.time())}`)
