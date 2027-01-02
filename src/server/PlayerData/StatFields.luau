--!strict

----------------------------------------------------------------------
-- StatFields — the saved stats and the only ways they change
----------------------------------------------------------------------
-- Works on the `stats` table of a save. PlayerData hands it live data; what
-- counts is decided in PlayerStats, not here.
--
-- The weekly part belongs to the week number stored in it. A later week reads
-- as empty and the next write replaces it, so a player who stays online over
-- Monday needs no timer. An earlier week than the saved one (two servers'
-- clocks disagreeing around midnight) never wipes it.
----------------------------------------------------------------------

-- Words are a set, `[word] = true`: a repeat is a lookup, not a search.
export type WordSet = { [string]: boolean }

export type BestWord = { word: string, energy: number }

export type Weekly = {
	number: number,
	bestSoloMs: number?,
	duelsWon: number,
	words: WordSet,
}

-- bestSoloMs and bestWord are absent until the player has one.
export type Stats = {
	bestSoloMs: number?,
	bestWord: BestWord?,
	bossKills: number,
	duelsWon: number,
	words: WordSet,
	week: Weekly,
}

-- A copy for readers: counts instead of the word sets.
export type Summary = {
	bestSoloMs: number?,
	bestWord: BestWord?,
	bossKills: number,
	duelsWon: number,
	wordCount: number,
	week: {
		number: number,
		bestSoloMs: number?,
		duelsWon: number,
		wordCount: number,
	},
}

local StatFields = {}

local function countOf(words: WordSet): number
	local count = 0
	for _ in words do
		count += 1
	end
	return count
end

local function isFaster(ms: number, best: number?): boolean
	return best == nil or ms < best
end

local function weekFor(stats: Stats, week: number): Weekly
	if stats.week.number < week then
		stats.week = { number = week, duelsWon = 0, words = {} }
	end
	return stats.week
end

-- True when anything changed: a word new this week, new ever, or the best yet.
function StatFields.addWord(stats: Stats, word: string, energy: number, week: number): boolean
	local weekly = weekFor(stats, week)
	local changed = false
	if not stats.words[word] then
		stats.words[word] = true
		changed = true
	end
	if not weekly.words[word] then
		weekly.words[word] = true
		changed = true
	end
	local best = stats.bestWord
	if not best or energy > best.energy then
		stats.bestWord = { word = word, energy = energy }
		changed = true
	end
	return changed
end

-- `soloMs` is nil for a kill that sets no time.
function StatFields.addBossKill(stats: Stats, soloMs: number?, week: number)
	stats.bossKills += 1
	if not soloMs then
		return
	end
	local weekly = weekFor(stats, week)
	if isFaster(soloMs, stats.bestSoloMs) then
		stats.bestSoloMs = soloMs
	end
	if isFaster(soloMs, weekly.bestSoloMs) then
		weekly.bestSoloMs = soloMs
	end
end

function StatFields.addDuelWin(stats: Stats, week: number)
	stats.duelsWon += 1
	weekFor(stats, week).duelsWon += 1
end

function StatFields.summarize(stats: Stats, week: number): Summary
	local best = stats.bestWord
	local saved = stats.week
	local isOver = saved.number < week
	return {
		bestSoloMs = stats.bestSoloMs,
		bestWord = if best then table.clone(best) else nil,
		bossKills = stats.bossKills,
		duelsWon = stats.duelsWon,
		wordCount = countOf(stats.words),
		week = {
			number = if isOver then week else saved.number,
			bestSoloMs = if isOver then nil else saved.bestSoloMs,
			duelsWon = if isOver then 0 else saved.duelsWon,
			wordCount = if isOver then 0 else countOf(saved.words),
		},
	}
end

return StatFields
