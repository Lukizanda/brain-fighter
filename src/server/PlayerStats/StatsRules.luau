--!strict

----------------------------------------------------------------------
-- StatsRules — what counts (wiki/design/leaderboards.md § What counts)
----------------------------------------------------------------------
-- Turns the game's events into saved stats. The clock, the rosters, the
-- fights and the saved data are injected, so a test needs no round and no
-- second player. PlayerStatsService connects the real ones.
--
-- A write that answers false (data not loaded, nothing new) is dropped: no
-- error, no StatsChanged, and no use of the daily duel limit.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BrainScoreTypes = require(ReplicatedStorage.Shared.PlayerStats.BrainScoreTypes)
local StatFields = require(ServerScriptService.Server.PlayerData.StatFields)

local BrainScore = require(script.Parent.BrainScore)
local Constants = require(script.Parent.PlayerStatsConstants)
local StatsCalendar = require(script.Parent.StatsCalendar)

export type Fight = {
	isSolo: boolean,
	-- Nil for a boss killed before it acted: no time and no score.
	lengthSec: number?,
	deedsOf: (userId: number) -> BrainScore.Deeds,
}

export type Dependencies = {
	-- Unix seconds.
	now: () -> number,
	rosterOf: (arenaId: string) -> { Player },
	fightOf: (arenaId: string) -> Fight?,
	-- A duel between two people: false for a bot duel.
	isPlayerDuel: (arenaId: string) -> boolean,
	recordWord: (player: Player, word: string, energy: number, week: number) -> boolean,
	-- Was it saved, and is its score the player's best ever?
	recordBossKill: (player: Player, kill: StatFields.BossKill, week: number) -> (boolean, boolean),
	recordDuelWin: (player: Player, week: number) -> boolean,
	onChanged: (player: Player, kind: Constants.Kind) -> (),
	-- A player's result for a beaten boss, saved or not.
	onScored: (player: Player, message: BrainScoreTypes.Message) -> (),
	-- A team score, best or not, and the others who got one in the same
	-- win. After onChanged.
	onTeamScored: (player: Player, total: number, week: number, mates: { number }) -> (),
}

local StatsRules = {}
StatsRules.__index = StatsRules

export type StatsRules = typeof(setmetatable(
	{} :: {
		_deps: Dependencies,
		-- Who started each arena's duel. Kept because a forfeiter is off the
		-- roster by the time the round ends.
		_duellists: { [string]: { Player } },
		-- Counted wins today: [winner][opponent]. Memory only: one player's id
		-- must not be saved inside another's data.
		_winsToday: { [number]: { [number]: number } },
		_winsDay: number,
	},
	StatsRules
))

function StatsRules.new(dependencies: Dependencies): StatsRules
	return setmetatable({
		_deps = dependencies,
		_duellists = {},
		_winsToday = {},
		_winsDay = StatsCalendar.dayNumber(dependencies.now()),
	}, StatsRules)
end

function StatsRules._week(self: StatsRules): number
	return StatsCalendar.weekNumber(self._deps.now())
end

-- Any arena, the hub included.
function StatsRules.onWordMemorized(self: StatsRules, player: Player, word: string, energyByColor: { [string]: number }?)
	if word == "" then
		return
	end
	local energy = 0
	if energyByColor then
		for _, amount in energyByColor do
			energy += amount
		end
	end
	if self._deps.recordWord(player, string.upper(word), energy, self:_week()) then
		self._deps.onChanged(player, Constants.KIND.Word)
	end
end

-- For everyone still in the arena. The kill goes to each fighter, the time and a
-- solo score to one who was the fight's only fighter, and a team score to each
-- who helped enough.
function StatsRules.onBossDefeated(self: StatsRules, arenaId: string)
	local fight = self._deps.fightOf(arenaId)
	if not fight then
		return
	end
	local lengthSec = fight.lengthSec
	local week = self:_week()
	local teamWins: { [Player]: number } = {}
	for _, player in self._deps.rosterOf(arenaId) do
		local deeds = fight.deedsOf(player.UserId)
		local isFighter = deeds.joinedFraction ~= nil
		local isSoloWin = fight.isSolo and isFighter
		local refusal = if isSoloWin then nil else BrainScore.refusalFor(deeds)
		local score: BrainScoreTypes.Score? = nil
		if lengthSec and not refusal then
			score = BrainScore.of(if isSoloWin then "solo" else "team", lengthSec, deeds)
		end

		if isFighter then
			local isSaved, isNewBest = self._deps.recordBossKill(player, {
				soloMs = if isSoloWin and lengthSec then math.round(lengthSec * Constants.MS_PER_SEC) else nil,
				score = if score then { kind = score.kind, total = score.total } else nil,
			}, week)
			if score then
				score.isNewBest = isNewBest
			end
			if isSaved then
				self._deps.onChanged(player, Constants.KIND.BossKill)
			end
		end
		if score and score.kind == "team" then
			teamWins[player] = score.total
		end
		if score or refusal then
			self._deps.onScored(player, { score = score, refusal = refusal })
		end
	end

	for player, total in teamWins do
		local mates: { number } = {}
		for other in teamWins do
			if other ~= player then
				table.insert(mates, other.UserId)
			end
		end
		table.sort(mates)
		self._deps.onTeamScored(player, total, week, mates)
	end
end

function StatsRules.onRoundStarted(self: StatsRules, roster: { Player }, arenaId: string)
	if self._deps.isPlayerDuel(arenaId) and #roster == Constants.DUELLISTS then
		self._duellists[arenaId] = table.clone(roster)
	else
		self._duellists[arenaId] = nil
	end
end

-- A draw and an abandoned round have no winner id.
function StatsRules.onRoundEnded(self: StatsRules, winnerId: number?, arenaId: string)
	local duellists = self._duellists[arenaId]
	self._duellists[arenaId] = nil
	if not duellists or not winnerId then
		return
	end

	local winner: Player? = nil
	local opponent: Player? = nil
	for _, player in duellists do
		if player.UserId == winnerId then
			winner = player
		else
			opponent = player
		end
	end
	if not winner or not opponent then
		return
	end

	local counted = self:_winsAgainst(winnerId)
	local wins = counted[opponent.UserId] or 0
	if wins >= Constants.MAX_DUEL_WINS_PER_OPPONENT_PER_DAY then
		return
	end
	if self._deps.recordDuelWin(winner, self:_week()) then
		counted[opponent.UserId] = wins + 1
		self._deps.onChanged(winner, Constants.KIND.DuelWin)
	end
end

-- Today's counted wins of one player, by opponent. Leaving and coming back to
-- this server does not clear them.
function StatsRules._winsAgainst(self: StatsRules, winnerId: number): { [number]: number }
	local day = StatsCalendar.dayNumber(self._deps.now())
	if day ~= self._winsDay then
		self._winsDay = day
		self._winsToday = {}
	end
	local counted = self._winsToday[winnerId]
	if not counted then
		counted = {}
		self._winsToday[winnerId] = counted
	end
	return counted
end

return StatsRules
