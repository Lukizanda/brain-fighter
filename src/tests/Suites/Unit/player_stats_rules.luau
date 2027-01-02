--!strict

----------------------------------------------------------------------
-- player_stats_rules — every row of leaderboards.md § What counts
----------------------------------------------------------------------
-- StatsRules over the real PlayerData, with a fake clock, rosters, fights and
-- store: no round, no DataStore, no second player.
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local server = ServerScriptService.Server
local PlayerData = require(server.PlayerData.PlayerData)
local PlayerStatsConstants = require(server.PlayerStats.PlayerStatsConstants)
local StatsCalendar = require(server.PlayerStats.StatsCalendar)
local StatsRules = require(server.PlayerStats.StatsRules)

local ARENA = "StatsTest"
local DAY = 86400
local WEEK = 7 * DAY
-- Monday 2027-01-04 00:00:00 UTC.
local MONDAY = 1799020800
local CAP = PlayerStatsConstants.MAX_DUEL_WINS_PER_OPPONENT_PER_DAY

local function check(condition: boolean, message: string)
	if not condition then
		error(message, 0)
	end
end

local function same(label: string, got: any, want: any)
	check(got == want, `{label}: {got}, expected {want}`)
end

local function fakePlayer(userId: number): any
	return { UserId = userId, Name = `Fake{userId}`, Parent = game }
end

-- The smallest store PlayerData accepts.
local function fakeStore(): any
	local store = {}
	function store.StartSessionAsync(_: any, _key: string, _params: any): any
		local profile: any = {
			Data = {
				schemaVersion = 1,
				tutorialSeen = false,
				stats = { bossKills = 0, duelsWon = 0, words = {}, week = { number = 0, duelsWon = 0, words = {} } },
			},
			OnSessionEnd = { Connect = function() end },
		}
		function profile.IsActive(): boolean
			return true
		end
		function profile.Reconcile() end
		function profile.AddUserId() end
		function profile.EndSession() end
		return profile
	end
	return store
end

local function newWorld(): any
	local data = PlayerData.new(fakeStore())
	local world: any = {
		time = MONDAY,
		roster = {} :: { any },
		fight = nil :: any,
		isPlayerDuel = true,
		changes = {} :: { string },
		data = data,
	}
	world.rules = StatsRules.new({
		now = function(): number
			return world.time
		end,
		rosterOf = function(): { Player }
			return world.roster
		end,
		fightOf = function(): any
			return world.fight
		end,
		isPlayerDuel = function(): boolean
			return world.isPlayerDuel
		end,
		recordWord = function(player: Player, word: string, energy: number, week: number): boolean
			return data:recordWord(player, word, energy, week)
		end,
		recordBossKill = function(player: Player, soloMs: number?, week: number): boolean
			return data:recordBossKill(player, soloMs, week)
		end,
		recordDuelWin = function(player: Player, week: number): boolean
			return data:recordDuelWin(player, week)
		end,
		onChanged = function(player: Player, kind: any)
			table.insert(world.changes, `{player.UserId} {kind}`)
		end,
	})
	function world.join(userId: number): any
		local player = fakePlayer(userId)
		data:load(player)
		return player
	end
	function world.stats(player: any): any
		return data:getStats(player, StatsCalendar.weekNumber(world.time))
	end
	function world.kill(players: { any }, lengthSec: number?)
		local ids: { number } = {}
		for _, player in players do
			table.insert(ids, player.UserId)
		end
		world.fight = { fighterIds = ids, isSolo = #ids == 1, lengthSec = lengthSec }
		world.rules:onBossDefeated(ARENA)
	end
	function world.duel(a: any, b: any, winnerId: number?)
		world.rules:onRoundStarted({ a, b }, ARENA)
		world.rules:onRoundEnded(winnerId, ARENA)
	end
	return world
end

type Case = { name: string, run: () -> ...any }

local cases: { Case } = {
	{ name = "week number", run = function()
		local week = StatsCalendar.weekNumber(MONDAY)
		same("the second before Monday", StatsCalendar.weekNumber(MONDAY - 1), week - 1)
		same("the last second of Sunday", StatsCalendar.weekNumber(MONDAY + WEEK - 1), week)
		same("the next Monday", StatsCalendar.weekNumber(MONDAY + WEEK), week + 1)
		-- Not derived from MONDAY: the engine's own calendar names the day.
		local utc = os.date("!*t", MONDAY) :: any
		check(utc.wday == 2 and utc.hour == 0 and utc.min == 0, "the test's Monday is not a Monday")
	end },
	{ name = "solo time", run = function()
		local world = newWorld()
		local player = world.join(1)
		world.roster = { player }
		world.kill({ player }, 92.3456)
		same("best ever", world.stats(player).bestSoloMs, 92346)
		same("best this week", world.stats(player).week.bestSoloMs, 92346)
		world.kill({ player }, 120)
		same("after a slower kill", world.stats(player).bestSoloMs, 92346)
		world.kill({ player }, 80)
		same("after a faster kill", world.stats(player).bestSoloMs, 80000)
		same("weekly after a faster kill", world.stats(player).week.bestSoloMs, 80000)
		same("kills", world.stats(player).bossKills, 3)
	end },
	{ name = "two fighters set no time", run = function()
		local world = newWorld()
		local first, second, watcher = world.join(1), world.join(2), world.join(3)
		world.roster = { first, second, watcher }
		world.kill({ first, second }, 60)
		same("first's time", world.stats(first).bestSoloMs, nil)
		same("second's time", world.stats(second).bestSoloMs, nil)
		same("first's kills", world.stats(first).bossKills, 1)
		same("second's kills", world.stats(second).bossKills, 1)
		same("a watcher's kills", world.stats(watcher).bossKills, 0)
		-- The helper left before the end: still not solo.
		world.roster = { first }
		world.kill({ first, second }, 60)
		same("time after the helper left", world.stats(first).bestSoloMs, nil)
		same("kills of the one who left", world.stats(second).bossKills, 1)
	end },
	{ name = "kills with no time", run = function()
		local world = newWorld()
		local player = world.join(1)
		world.roster = { player }
		world.kill({ player }, nil)
		same("time of a boss that never acted", world.stats(player).bestSoloMs, nil)
		same("its kill", world.stats(player).bossKills, 1)
		world.fight = nil
		world.rules:onBossDefeated(ARENA)
		same("kills with no fight", world.stats(player).bossKills, 1)
	end },
	{ name = "different words", run = function()
		local world = newWorld()
		local player = world.join(1)
		local rules = world.rules
		rules:onWordMemorized(player, "CAT", { red = 3, blue = 2 })
		rules:onWordMemorized(player, "cat", { red = 5 })
		rules:onWordMemorized(player, "", { red = 50 })
		same("one word twice", world.stats(player).wordCount, 1)
		same("changes announced", #world.changes, 1)
		rules:onWordMemorized(player, "HOUSE", { green = 9 })
		same("two words this week", world.stats(player).week.wordCount, 2)
		same("best word", world.stats(player).bestWord.word, "HOUSE")
		same("best energy", world.stats(player).bestWord.energy, 9)
		-- A known word worth more than before is a new best, not a new word.
		rules:onWordMemorized(player, "CAT", { gold = 12 })
		same("best word again", world.stats(player).bestWord.word, "CAT")
		same("words after a richer repeat", world.stats(player).wordCount, 2)
		same("richer repeat announced", #world.changes, 3)
	end },
	{ name = "duel wins and the daily limit", run = function()
		local world = newWorld()
		local winner, rival, other = world.join(1), world.join(2), world.join(3)
		for _ = 1, CAP + 2 do
			world.duel(winner, rival, 1)
		end
		same("wins against one rival", world.stats(winner).duelsWon, CAP)
		same("weekly wins", world.stats(winner).week.duelsWon, CAP)
		same("the loser's wins", world.stats(rival).duelsWon, 0)
		world.duel(winner, other, 1)
		same("a win against someone else", world.stats(winner).duelsWon, CAP + 1)
		world.duel(winner, rival, 2)
		same("the rival's own win", world.stats(rival).duelsWon, 1)
		-- Rejoining the server is no way round it.
		world.data:release(winner)
		winner = world.join(1)
		world.duel(winner, rival, 1)
		same("wins after rejoining", world.stats(winner).duelsWon, 0)
		world.time += DAY
		world.duel(winner, rival, 1)
		same("the next day", world.stats(winner).duelsWon, 1)
	end },
	{ name = "duels that do not count", run = function()
		local world = newWorld()
		local winner, rival = world.join(1), world.join(2)
		world.duel(winner, rival, nil)
		same("a draw", world.stats(winner).duelsWon, 0)
		world.rules:onRoundEnded(1, ARENA)
		same("an end with no start", world.stats(winner).duelsWon, 0)
		world.isPlayerDuel = false
		world.duel(winner, rival, 1)
		world.rules:onRoundStarted({ winner }, ARENA)
		world.rules:onRoundEnded(1, ARENA)
		same("a bot duel", world.stats(winner).duelsWon, 0)
		same("changes announced", #world.changes, 0)
	end },
	{ name = "forfeit", run = function()
		local world = newWorld()
		local winner, rival = world.join(1), world.join(2)
		local roster = { winner, rival }
		world.rules:onRoundStarted(roster, ARENA)
		table.remove(roster, 2)
		world.data:release(rival)
		rival.Parent = nil
		world.rules:onRoundEnded(1, ARENA)
		same("a forfeit win", world.stats(winner).duelsWon, 1)
	end },
	{ name = "week change while online", run = function()
		local world = newWorld()
		local player, rival = world.join(1), world.join(2)
		world.roster = { player }
		world.time = MONDAY + WEEK - 1
		world.rules:onWordMemorized(player, "CAT", { red = 3 })
		world.kill({ player }, 50)
		world.duel(player, rival, 1)

		world.time = MONDAY + WEEK
		local stats = world.stats(player)
		same("words on Monday", stats.week.wordCount, 0)
		same("time on Monday", stats.week.bestSoloMs, nil)
		same("duels on Monday", stats.week.duelsWon, 0)
		same("week shown", stats.week.number, StatsCalendar.weekNumber(world.time))
		same("words ever", stats.wordCount, 1)

		world.rules:onWordMemorized(player, "CAT", { red = 3 })
		world.kill({ player }, 70)
		stats = world.stats(player)
		same("the same word in a new week", stats.week.wordCount, 1)
		same("words ever, still", stats.wordCount, 1)
		same("a slower time in a new week", stats.week.bestSoloMs, 70000)
		same("best ever, still", stats.bestSoloMs, 50000)
		same("duels in the new week", stats.week.duelsWon, 0)
		same("duels ever", stats.duelsWon, 1)

		-- A server whose clock is a moment behind must not wipe the new week.
		world.time = MONDAY + WEEK - 1
		world.rules:onWordMemorized(player, "DOG", { red = 3 })
		world.time = MONDAY + WEEK
		same("after a late clock", world.stats(player).week.wordCount, 2)
	end },
	{ name = "data not loaded", run = function()
		local world = newWorld()
		local player, rival = fakePlayer(1), world.join(2)
		world.roster = { player }
		world.rules:onWordMemorized(player, "CAT", { red = 3 })
		world.kill({ player }, 50)
		for _ = 1, CAP do
			world.duel(player, rival, 1)
		end
		same("stats", world.stats(player), nil)
		same("changes announced", #world.changes, 0)
		-- Dropped wins must not have used up the day.
		world.data:load(player)
		world.duel(player, rival, 1)
		same("a win once loaded", world.stats(player).duelsWon, 1)
	end },
	{ name = "readers get a copy", run = function()
		local world = newWorld()
		local player = world.join(1)
		world.rules:onWordMemorized(player, "CAT", { red = 3 })
		world.stats(player).bestWord.word = "DOG"
		same("best word", world.stats(player).bestWord.word, "CAT")
	end },
}

return {
	name = "player_stats_rules",

	verify = function(): (boolean, string?)
		local problems: { string } = {}
		for _, case in cases do
			local ok, err = pcall(case.run)
			if not ok then
				table.insert(problems, `{case.name}: {err}`)
			end
		end
		if #problems > 0 then
			return false, table.concat(problems, "; ")
		end
		return true, `{#cases} cases`
	end,
}
