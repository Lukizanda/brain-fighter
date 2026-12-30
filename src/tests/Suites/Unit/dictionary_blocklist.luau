--!strict

----------------------------------------------------------------------
-- dictionary_blocklist — a blocked word is simply not a word
----------------------------------------------------------------------
-- Covers the lookups every caller goes through, the memorize fizzle
-- (shared by the client and the server's ledger) and the bot planner,
-- which reads the word files itself. Also that the list cannot rot: every
-- entry meant to match a word in the files still does.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Dictionary = require(Shared.Dictionary)
local EnergyReservoirs = require(Shared.EnergyReservoirs)
local MemorizeAction = require(Shared.MemorizeAction)
local BotVocabulary = require(Shared.Playtest.BotVocabulary)
local PlaytestPersonas = require(Shared.Playtest.PlaytestPersonas)
local Wildcard = require(Shared.Wildcard)
local WordBuffer = require(Shared.WordBuffer)

local Blocklist = require(Shared.Dictionary:FindFirstChild("Blocklist") :: ModuleScript) :: any

local BLOCKED = "SEX"
local ORDINARY = "CAT"
-- Each holds a blocked word inside it.
local CONTAINING = { "sextant", "sexton", "cockpit", "peacock", "therapist", "torpedo", "grape", "class", "assess" }
-- Above the corpus size, so the bot knows every word.
local WHOLE_CORPUS = 1000000
-- Draws from the three-letter bucket, enough that none is missed.
local CANDIDATES = 40000

local function rawWords(): { [string]: boolean }
	local raw: { [string]: boolean } = {}
	for _, module in Shared.Dictionary.words:GetChildren() do
		if module:IsA("ModuleScript") then
			for word in string.gmatch(require(module) :: string, "[^\n]+") do
				raw[word] = true
			end
		end
	end
	return raw
end

local function bufferOf(word: string): WordBuffer.WordBuffer
	local buffer = WordBuffer.new()
	for i = 1, #word do
		buffer:append(string.sub(word, i, i), "red")
	end
	return buffer
end

local function planFor(word: string): BotVocabulary.Plan?
	local persona = table.clone(PlaytestPersonas.byName("Novice") :: any)
	persona.vocabSize = WHOLE_CORPUS
	persona.minLen = #word
	persona.maxLen = #word
	persona.lengthWeights = { [#word] = 1 }
	persona.candidates = CANDIDATES
	persona.colorAware = 0

	local visible: { BotVocabulary.Visible } = {}
	for i = 1, #word do
		table.insert(visible, { model = Instance.new("Model"), letter = string.sub(word, i, i), color = "red" })
	end
	return BotVocabulary.plan(persona, visible, {}, Random.new(1), 1)
end

return {
	name = "dictionary_blocklist",

	run = function(_ctx: any)
		local raw = rawWords()
		for word in Blocklist.corpus do
			assert(raw[word], `blocklist entry "{word}" is not in Dictionary/words`)
		end
		for _, set in { Blocklist.corpus, Blocklist.reserve } do
			for word in set do
				assert(string.match(word, "^%l+$"), `blocklist entry "{word}" is not lower-case a-z`)
				assert(not Dictionary.isWord(word), `isWord accepts blocked "{word}"`)
				assert(not Dictionary.isWord(string.upper(word)), `isWord accepts blocked "{word}" in capitals`)
				assert(not Dictionary.isSpellable(word), `isSpellable accepts blocked "{word}"`)
			end
		end

		for _, word in CONTAINING do
			assert(raw[word], `test word "{word}" is not in the corpus`)
			assert(Dictionary.isWord(word), `"{word}" only contains a blocked word and must stay valid`)
		end

		-- A wildcard resolves to the best allowed word, never a blocked one.
		local function preferE(word: string): number
			return if string.find(word, "e", 1, true) then 1 else 0
		end
		local resolved = Dictionary.resolve(`s{Wildcard.CHAR}x`, preferE)
		assert(resolved ~= nil and resolved ~= BLOCKED, `s*x resolved to {resolved}`)

		-- The player path: the same fizzle as any non-word.
		local reservoirs = EnergyReservoirs.new()
		local buffer = bufferOf(BLOCKED)
		assert(MemorizeAction.scoreTiles(buffer:tiles()) == nil, "scoreTiles priced a blocked word")
		local result = MemorizeAction.tryMemorize(buffer, reservoirs) :: any
		assert(not result.ok and result.reason == "invalid", "a blocked word did not fizzle as invalid")
		assert(buffer:size() == 0, "the fizzle did not clear the buffer")
		assert(reservoirs:get("red") == 0, "a blocked word paid energy")

		-- The bot path. The control shows this setup does find a word.
		assert(planFor(ORDINARY) ~= nil, "control: no plan for an ordinary word")
		local plan = planFor(BLOCKED)
		assert(plan == nil, `the bot planned "{plan and plan.word}"`)
	end,
}
