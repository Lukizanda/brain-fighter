--!strict

----------------------------------------------------------------------
-- victory_score — the Brain score on the victory card
----------------------------------------------------------------------
-- A card of its own, off any round: the count's order and length, every line in
-- this client's language fitting its box at desktop and touch size, the line
-- for somebody without a score, and every other round's card untouched.
--
-- NOT covered: the real remote and the death cutscene (seen in a playtest).
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage.Shared
local BossDeathConstants = require(shared.Boss.BossDeathConstants)
local GameModeConstants = require(shared.GameMode.GameModeConstants)
local BrainScoreBuilder = require(shared.Hud.BrainScoreBuilder)
local Config = require(shared.Hud.BrainScoreConfig)
local GameStateBuilder = require(shared.Hud.GameStateBuilder)
local GameStateConfig = require(shared.Hud.GameStateConfig)
local HudConstants = require(shared.Hud.HudConstants)
local Locale = require(shared.Localization.Locale)

local SETTLE_SEC = 0.1
-- The round's clock ticks in whole seconds, so a skipped scene's card can be this
-- much shorter than it says; and the finished card has to be up for a while.
local TICK_SEC = 1
local READ_SEC = 3.5
local PHONE_HEIGHT = 390

local function scoreOf(kind: string, deaths: number, words: number, isNewBest: boolean): any
	return {
		kind = kind, seconds = 130, deaths = deaths, words = words,
		speedPoints = 2000, alivePoints = 600, wordPoints = 280, total = 2880, isNewBest = isNewBest,
	}
end

local function same(label: string, got: any, want: any)
	assert(got == want, `{label}: got {got}, expected {want}`)
end

return {
	name = "victory_score",

	run = function(ctx: any)
		-- The count, by the clock alone.
		local score = scoreOf("solo", 1, 14, true)
		local lengthSec = BrainScoreBuilder.lengthSec()
		assert(lengthSec + READ_SEC <= BossDeathConstants.SKIPPED_CARD_SEC - TICK_SEC, `the count takes {lengthSec} s`)
		assert(BossDeathConstants.END_SEC + lengthSec + READ_SEC <= GameModeConstants.PVE_VICTORY_INTERMISSION_SEC,
			`{lengthSec} s of counting after the whole scene leaves too little to read it`)
		same("at first", BrainScoreBuilder.at(score, 0).landed, 0)
		local firstSec = Config.FIRST_COUNT_AT_SEC + Config.COUNT_SEC
		local first = BrainScoreBuilder.at(score, firstSec + 0.01)
		same("speed first", `{first.points[1]} {first.landed} {first.total}`, "2000 1 0")
		assert(first.points[2] < 600 and first.points[3] == 0, "the parts do not take turns")
		local last = BrainScoreBuilder.at(score, lengthSec)
		same("at the end", `{table.concat(last.points, " ")} {last.total} {last.isBestShown} {last.landed}`, "2000 600 280 2880 true 5")
		same("no new best", BrainScoreBuilder.at(scoreOf("solo", 1, 14, false), lengthSec).landed, 4)

		local beats: { string } = {}
		local card = GameStateBuilder.build(function(beat: string, _index: number)
			table.insert(beats, beat)
		end)
		ctx.card = card
		local gui = card.screenGui
		gui.Name = "VictoryScoreTest"
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		local hudScale = Instance.new("UIScale")
		hudScale.Parent = gui
		local function find(name: string): any
			local found = gui:FindFirstChild(name, true)
			assert(found, `no {name}`)
			return found
		end
		local centre = find("CenterFrame") :: Frame

		-- Held back by a cutscene, then shown: it counts once, and not behind the scene.
		gui.Enabled = false
		card:setOutcome("BossDefeated", nil)
		card:setScore({ score = score })
		card:show()
		task.wait(SETTLE_SEC)
		same("beats while hidden", #beats, 0)
		gui.Enabled = true
		card:show()
		same("points at 0 first", find("Total"):FindFirstChild("Points", true).Text, "0")
		task.wait(lengthSec + SETTLE_SEC)
		same("beats", table.concat(beats, " "), "part part part total best")
		same("total shown", find("Total"):FindFirstChild("Points", true).Text, "2880")
		card:show()
		task.wait(lengthSec)
		same("beats after showing it again", #beats, 5)
		assert(not find("TopPlayers").Visible and find("NewBest").Visible, "the breakdown is not in place of the players")

		-- Every line fits, on a desktop and on a phone.
		for _, isPhone in { false, true } do
			hudScale.Scale = if isPhone then PHONE_HEIGHT / HudConstants.REFERENCE_HEIGHT else 1
			card:setTouch(isPhone)
			for _, message in {
				{ score = scoreOf("solo", 0, 1, true) },
				{ score = scoreOf("team", 1, 25, true) },
				{ score = scoreOf("team", 12, 120, true) },
				{ refusal = { reason = "late", minBossPercent = 25, minWords = 3 } },
				{ refusal = { reason = "idle", minBossPercent = 25, minWords = 3 } },
			} :: { any } do
				card:setScore(message)
				task.wait(SETTLE_SEC)
				for _, label in gui:GetDescendants() do
					if label:IsA("TextLabel") and label.Text ~= "" and label.Visible then
						assert(label.TextFits, `does not fit (phone: {isPhone}): {label.Text}`)
					end
				end
			end
			if isPhone then
				assert(centre.AbsoluteSize.Y < PHONE_HEIGHT, `the card is {centre.AbsoluteSize.Y} px high on a phone`)
			end
		end

		-- Too little help: one line, no breakdown.
		card:setScore({ refusal = { reason = "late", minBossPercent = 25, minWords = 3 } })
		same("the line", find("ScoreNote").Text, Locale.format(Config.TOO_LATE, { 25 }))
		assert(find("ScoreNote").Visible and not find("BrainScore").Visible, "a refusal shows a breakdown")

		-- Any other round: the card as it was, on a phone too.
		card:setScore(nil)
		same("size", centre.Size, GameStateConfig.CENTER_SIZE)
		same("scale", (find("Stage"):FindFirstChildOfClass("UIScale") :: UIScale).Scale, 1)
		assert(find("TopPlayers").Visible and not find("BrainScore").Visible and not find("ScoreNote").Visible,
			"another round's card has parts of a score on it")
	end,

	teardown = function(ctx: any)
		if ctx.card then
			ctx.card:destroy()
		end
	end,
}
