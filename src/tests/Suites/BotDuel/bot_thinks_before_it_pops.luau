--!strict

----------------------------------------------------------------------
-- bot_thinks_before_it_pops — the human's opening survives tuning
----------------------------------------------------------------------
-- With a word in plain sight the bot still stands and thinks first, for as
-- long as its persona and the tuned scale say, and never less than the
-- fairness floor below. Driven with a clock of the test's own.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local PlaytestPersonas = require(ReplicatedStorage.Shared.Playtest.PlaytestPersonas)
local brainFixture = require(ServerStorage.Tests.Helpers.botBrainFixture)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ARENA = "BT_thinks"
-- Whatever the tuning, a player gets at least this long to act on.
local FAIR_THINK_SEC = 3
local MARGIN_SEC = 0.1
-- Letters that spell many short words, so a search always finds one.
local LETTERS = { "S", "E", "A", "T", "R", "I", "N", "O" }
local LETTER_GAP_STUDS = 7
-- Retries, should the persona's sampling miss every word in sight.
local MAX_REPLANS = 20

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_thinks_before_it_pops",

	setup = function(ctx: Ctx)
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local player = ctx.player
		if not player then
			return
		end
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end

		local C = require(ServerScriptService.Server.BotDuel.BotDuelConstants) :: any
		local opened = brainFixture.open(ARENA, player)
		ctx.opened = opened
		local brain, body = opened.brain, opened.body
		for index, letter in LETTERS do
			fixture.block(opened.duel, letter, "red", Vector3.new(10, 10, (index - #LETTERS / 2) * LETTER_GAP_STUDS))
		end

		local persona = PlaytestPersonas.byName(C.PERSONA_NAME) :: PlaytestPersonas.Persona
		local search = (persona.searchBaseSec + persona.searchPerLetterSec * persona.typicalLen) * C.SEARCH_TIME_SCALE
		check(search >= FAIR_THINK_SEC, string.format("the shipped bot thinks for only %.1f s", search))

		local now = os.clock()
		brain:tick(body, now)
		brain:tick(body, now + search - MARGIN_SEC)
		check(brain.state == "think", "popped before its search time was up")

		now += search + MARGIN_SEC
		brain:tick(body, now)
		for _ = 1, MAX_REPLANS do
			if brain.state ~= "think" then
				break
			end
			now += C.REPLAN_SEC + MARGIN_SEC
			brain:tick(body, now)
		end
		check(brain.state == "pop", "found no word in plain sight, state " .. tostring(brain.state))
	end,

	teardown = function(ctx: Ctx)
		brainFixture.close(ctx.opened)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if not ctx.player then
			return false, "no player on the server"
		end
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, nil
	end,
}
