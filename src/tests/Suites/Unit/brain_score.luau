--!strict

----------------------------------------------------------------------
-- brain_score — the points, who gets them, and what a fight remembers
----------------------------------------------------------------------
-- leaderboards.md § The Brain score, row by row, with no fight and no players:
-- BrainScore and FightTally alone. Solo, team, leavers and saving are in
-- player_stats_rules; the real events in player_stats_wired.
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local server = ServerScriptService.Server
local BrainScore = require(server.PlayerStats.BrainScore)
local FightTally = require(server.Boss.Scripts.FightTally)

local function same(label: string, got: any, want: any)
	if got ~= want then
		error(`{label}: {got}, expected {want}`, 0)
	end
end

local function deeds(deaths: number, words: number, damage: number?, joinedFraction: number?): BrainScore.Deeds
	return { deaths = deaths, words = words, damage = damage or 0, joinedFraction = joinedFraction or 1 }
end

local function reasonFor(words: number, damage: number, joinedFraction: number?): string?
	local refusal = BrainScore.refusalFor({ deaths = 0, words = words, damage = damage, joinedFraction = joinedFraction })
	return if refusal then refusal.reason else nil
end

type Case = { name: string, run: () -> ...any }

local cases: { Case } = {
	{ name = "the plan's example", run = function()
		local score = BrainScore.of("solo", 130, deeds(1, 14))
		same("parts", `{score.speedPoints} {score.alivePoints} {score.wordPoints}`, "2000 600 280")
		same("total", score.total, 2880)
		same("shown", `{score.seconds} {score.deaths} {score.words}`, "130 1 14")
	end },
	{ name = "speed", run = function()
		for lengthSec, points in { [0] = 3300, [1] = 3290, [130.99] = 2000, [329] = 10, [330] = 0, [331] = 0, [450] = 0 } do
			same(`{lengthSec} s`, BrainScore.of("solo", lengthSec, deeds(0, 0)).speedPoints, points)
		end
	end },
	{ name = "staying alive", run = function()
		for deaths, points in { [0] = 900, [1] = 600, [2] = 300, [3] = 0, [4] = 0, [12] = 0 } do
			same(`{deaths} deaths`, BrainScore.of("team", 100, deeds(deaths, 0)).alivePoints, points)
		end
	end },
	{ name = "different words, at most 25", run = function()
		for words, points in { [0] = 0, [1] = 20, [24] = 480, [25] = 500, [26] = 500, [60] = 500 } do
			local score = BrainScore.of("solo", 100, deeds(0, words))
			same(`{words} words`, score.wordPoints, points)
			same(`{words} words, shown`, score.words, words)
		end
	end },
	{ name = "helping enough", run = function()
		same("3 words", reasonFor(3, 0, 1), nil)
		same("2 words", reasonFor(2, 0, 1), "idle")
		same("150 damage", reasonFor(0, 150, 1), nil)
		same("149 damage", reasonFor(0, 149, 1), "idle")
		same("joined at 25%", reasonFor(3, 150, 0.25), nil)
		same("joined under 25%", reasonFor(20, 900, 0.249), "late")
		same("late and idle", reasonFor(0, 0, 0.1), "late")
		same("never a fighter", reasonFor(20, 900, nil), "idle")
	end },
	{ name = "what a fight remembers", run = function()
		local tally = FightTally.new()
		same("nobody yet", `{tally:of(1).deaths} {tally:of(1).words} {tally:of(1).damage}`, "0 0 0")
		tally:addWord(1, "CAT")
		tally:addWord(1, "cat")
		tally:addWord(1, "")
		tally:addWord(1, "DOG")
		tally:addWord(2, "CAT")
		tally:addDeath(1)
		tally:addDamage(1, 100)
		tally:addDamage(1, 50.5)
		same("repeats count once", tally:of(1).words, 2)
		same("words are each player's own", tally:of(2).words, 1)
		same("deaths are each player's own", tally:of(2).deaths, 0)
		same("damage adds up", tally:of(1).damage, 150.5)
	end },
	{ name = "the boss's death settles it", run = function()
		local tally = FightTally.new()
		tally:addDeath(1)
		tally:close()
		tally:addDeath(1)
		tally:addWord(1, "LATE")
		tally:addDamage(1, 480) -- the killing blow, reported after the death
		same("deaths", tally:of(1).deaths, 1)
		same("words", tally:of(1).words, 0)
		same("damage", tally:of(1).damage, 480)
	end },
}

return {
	name = "brain_score",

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
