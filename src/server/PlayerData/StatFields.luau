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
--
-- Best Brain scores carry the scoring's version the same way: scores of an older
-- version read as none and the next one replaces them; a save from a newer
-- version is left alone.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BrainScoreConstants = require(ServerScriptService.Server.PlayerStats.BrainScoreConstants)
local BrainScoreTypes = require(ReplicatedStorage.Shared.PlayerStats.BrainScoreTypes)

local SCORE_VERSION = BrainScoreConstants.VERSION

-- Words are a set, `[word] = true`: a repeat is a lookup, not a search.
export type WordSet = { [string]: boolean }

export type BestWord = { word: string, energy: number }

-- The best of each kind, absent until there is one.
export type BrainScores = { version: number, solo: number?, team: number? }

-- A beaten boss. Either part may be missing.
export type BossKill = {
	soloMs: number?,
	score: { kind: BrainScoreTypes.Kind, total: number }?,
}

export type Weekly = {
	number: number,
	brainScores: BrainScores?,
	bestSoloMs: number?,
	duelsWon: number,
	words: WordSet,
}

-- bestSoloMs, bestWord and brainScores are absent until the player has one.
export type Stats = {
	brainScores: BrainScores?,
	bestSoloMs: number?,
	bestWord: BestWord?,
	bossKills: number,
	duelsWon: number,
	words: WordSet,
	week: Weekly,
}

-- A copy for readers: counts instead of the word sets.
export type Summary = {
	bestSoloScore: number?,
	bestTeamScore: number?,
	bestSoloMs: number?,
	bestWord: BestWord?,
	bossKills: number,
	duelsWon: number,
	wordCount: number,
	week: {
		number: number,
		bestSoloScore: number?,
		bestTeamScore: number?,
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

local function scoresOf(holder: { brainScores: BrainScores? }): BrainScores?
	local scores = holder.brainScores
	return if scores and scores.version == SCORE_VERSION then scores else nil
end

-- True when it is the best of its kind so far.
local function keepScore(holder: { brainScores: BrainScores? }, kind: BrainScoreTypes.Kind, total: number): boolean
	local saved = holder.brainScores
	if saved and saved.version > SCORE_VERSION then
		return false
	end
	local scores: BrainScores = if saved and saved.version == SCORE_VERSION then saved else { version = SCORE_VERSION }
	holder.brainScores = scores
	local best = if kind == "solo" then scores.solo else scores.team
	if best and total <= best then
		return false
	end
	if kind == "solo" then
		scores.solo = total
	else
		scores.team = total
	end
	return true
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

-- True when its score is the player's best ever of its kind.
function StatFields.addBossKill(stats: Stats, kill: BossKill, week: number): boolean
	stats.bossKills += 1
	local weekly = weekFor(stats, week)
	local soloMs, score = kill.soloMs, kill.score
	if soloMs then
		if isFaster(soloMs, stats.bestSoloMs) then
			stats.bestSoloMs = soloMs
		end
		if isFaster(soloMs, weekly.bestSoloMs) then
			weekly.bestSoloMs = soloMs
		end
	end
	if not score then
		return false
	end
	keepScore(weekly, score.kind, score.total)
	return keepScore(stats, score.kind, score.total)
end

function StatFields.addDuelWin(stats: Stats, week: number)
	stats.duelsWon += 1
	weekFor(stats, week).duelsWon += 1
end

function StatFields.summarize(stats: Stats, week: number): Summary
	local best = stats.bestWord
	local saved = stats.week
	local isOver = saved.number < week
	local scores = scoresOf(stats)
	local weekScores = if isOver then nil else scoresOf(saved)
	return {
		bestSoloScore = if scores then scores.solo else nil,
		bestTeamScore = if scores then scores.team else nil,
		bestSoloMs = stats.bestSoloMs,
		bestWord = if best then table.clone(best) else nil,
		bossKills = stats.bossKills,
		duelsWon = stats.duelsWon,
		wordCount = countOf(stats.words),
		week = {
			number = if isOver then week else saved.number,
			bestSoloScore = if weekScores then weekScores.solo else nil,
			bestTeamScore = if weekScores then weekScores.team else nil,
			bestSoloMs = if isOver then nil else saved.bestSoloMs,
			duelsWon = if isOver then 0 else saved.duelsWon,
			wordCount = if isOver then 0 else countOf(saved.words),
		},
	}
end

return StatFields
