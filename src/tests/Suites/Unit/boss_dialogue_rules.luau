--!strict

----------------------------------------------------------------------
-- boss_dialogue_rules — which line the boss says, and when
----------------------------------------------------------------------
-- The pure rules on a made-up clock: the lines themselves are fit to show,
-- two clients agree, no line twice running, quiet between lines, a warning
-- silences him, and a big moment beats a small one.
--
-- NOT covered: noticing the moments and drawing the bubble
-- (src/tests_client/Suites/Boss/boss_dialogue).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Hud.BossDialogueConfig)
local Rules = require(ReplicatedStorage.Shared.Hud.BossDialogueRules)

local ALWAYS = "wardUp"
local SMALL = "eating"
local SOMETIMES = "frozen"
local DRAWS = 1000
local NEAR = 0.05
local LATER_SEC = 1000
local DIALOGUE_KEY_PREFIX = "dialogue."

return {
	name = "boss_dialogue_rules",

	verify = function(): (boolean, string?)
		local problems: { string } = {}
		local function check(condition: any, message: string)
			if not condition then
				table.insert(problems, message)
			end
		end

		for name, trigger in C.TRIGGERS do
			check(#trigger.lines >= 2, name .. " has too few lines to avoid repeats")
			for _, line in trigger.lines do
				local chars = utf8.len(line.source) or math.huge
				check(chars > 0 and chars <= C.MAX_LINE_CHARS, `{name}: "{line.source}" is empty or too long`)
			end
		end

		-- Every language keeps the limit, not just English (wiki/design/localization.md).
		local strings = ReplicatedStorage.Shared.Localization:FindFirstChild("Strings")
		check(strings ~= nil and strings:IsA("LocalizationTable"), "Strings table missing")
		if strings and strings:IsA("LocalizationTable") then
			for _, entry in strings:GetEntries() do
				if string.sub(entry.Key, 1, #DIALOGUE_KEY_PREFIX) == DIALOGUE_KEY_PREFIX then
					for locale, value in entry.Values do
						local chars = utf8.len(value) or math.huge
						check(value == "" or chars <= C.MAX_LINE_CHARS, `{entry.Key} [{locale}]: "{value}" is too long`)
					end
				end
			end
		end

		-- Two machines, one fight.
		local mine, theirs = Rules.new(), Rules.new()
		local last: string? = nil
		for round = 1, DRAWS do
			local at = round * LATER_SEC
			Rules.offer(mine, ALWAYS, at, at)
			Rules.offer(theirs, ALWAYS, at, at)
			local due = at + C.TRIGGERS[ALWAYS].delaySec
			local here = Rules.step(mine, due, false)
			local there = Rules.step(theirs, due + NEAR, false)
			if not here or not there then
				check(false, "a line that is always said was not")
				break
			end
			check(here.text == there.text and here.startsAt == there.startsAt, "two clients say different things")
			check(here.text ~= last, "the same line twice running")
			last = here.text
		end

		-- A chance is a chance.
		local said = 0
		for stamp = 1, DRAWS do
			local state = Rules.new()
			Rules.offer(state, SOMETIMES, 0, stamp)
			said += #state.waiting
		end
		check(math.abs(said / DRAWS - C.TRIGGERS[SOMETIMES].chance) < NEAR, `said {said} times in {DRAWS}`)

		-- Quiet, then the gap, then the next.
		local state = Rules.new()
		local function offer(trigger: string, at: number)
			-- A small moment is not always remarked on: one that is.
			local before, stamp = #state.waiting, 0
			repeat
				stamp += 1
				Rules.offer(state, trigger, at - C.TRIGGERS[trigger].delaySec, stamp)
			until #state.waiting > before
		end
		offer(SMALL, 0)
		check(Rules.step(state, -NEAR, false) == nil, "a line before its time")
		local first = Rules.step(state, 0, false)
		check(first and first.trigger == SMALL, "a waiting line was not said")
		local endsAt = if first then first.endsAt else 0
		check(Rules.step(state, endsAt - NEAR, false) == first, "a line ended early")
		check(Rules.step(state, endsAt, false) == nil, "a line never ended")
		offer(SMALL, endsAt + NEAR)
		check(Rules.step(state, endsAt + NEAR, false) == nil, "no gap after a line")
		check(Rules.step(state, endsAt + C.GAP_SEC, false) == nil, "a stale line was said")
		offer(SMALL, endsAt + C.GAP_SEC)
		local second = Rules.step(state, endsAt + C.GAP_SEC, false)
		check(second and second.trigger == SMALL, "nothing said after the gap")

		-- A big moment cuts in on a small one, not the other way round.
		local at = endsAt + C.GAP_SEC + NEAR
		offer(ALWAYS, at)
		local big = Rules.step(state, at, false)
		check(big and big.trigger == ALWAYS, "a big moment waited for a small one")
		offer(SMALL, at)
		check(Rules.step(state, at + NEAR, false) == big, "a small moment cut in on a big one")

		-- A warning silences him, and what can wait for it does.
		check(Rules.step(state, at + NEAR, true) == nil, "he talks over a warning")
		local clear = at + LATER_SEC
		offer(ALWAYS, clear)
		check(Rules.step(state, clear, true) == nil, "a line began under a warning")
		local held = Rules.step(state, clear + C.SYNC_GRACE_SEC * 2, false)
		check(held and held.startsAt == clear + C.SYNC_GRACE_SEC * 2, "a held line was lost, or starts part-way")

		-- Two at once: the bigger one.
		state = Rules.new()
		offer(ALWAYS, 0)
		offer(SMALL, 0)
		local both = Rules.step(state, 0, false)
		check(both and both.trigger == ALWAYS, "the smaller of two was said")

		local box = { at = Vector2.new(50, 50), half = Vector2.one * 5, weight = 3 }
		check(Rules.costOf(Vector2.zero, Vector2.one * 46, { box }) == 3, "a covered letter costs nothing")
		check(Rules.costOf(Vector2.zero, Vector2.one * 44, { box }) == 0, "a clear letter costs")

		if #problems > 0 then
			return false, table.concat(problems, "; ")
		end
		return true, "same line for everyone, no repeats, gaps kept, warnings and big moments win"
	end,
}
