--!strict

----------------------------------------------------------------------
-- bot_shields_only_what_it_sees — sight, one roll, and no hoard
----------------------------------------------------------------------
-- It answers no charge from behind a wall. A charge it does not notice stays
-- unnoticed. Held past the life of its taps it taps again, but not at an orb
-- that never grew. The clock reads from the charge's start; casts are only
-- recorded.
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local brainFixture = require(ServerStorage.Tests.Helpers.botBrainFixture)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ARENA = "BT_shieldsight"
-- Between the two pads, wider than either can see round.
local WALL_SIZE = Vector3.new(2, 40, 140)
local WALL_OFFSET = Vector3.new(0, 20, 0)
local BLUE = 20
-- One Shield tap's life.
local TAP_SEC = 4
local MARGIN_SEC = 0.05

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_shields_only_what_it_sees",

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
		local BotShield = require(ServerScriptService.Server.BotDuel.BotShield) :: any
		local ChargeState = require(ServerScriptService.Server.SpellCast.ChargeState) :: any
		local opened = brainFixture.open(ARENA, player)
		ctx.opened = opened
		local brain, body = opened.brain, opened.body
		brainFixture.waitUnprotected(player)
		local character = player.Character
		if not character then
			check(false, "no character")
			return
		end
		local eager = setmetatable({ reactChance = 1 }, { __index = brain._persona })
		local blind = setmetatable({ reactChance = 0 }, { __index = brain._persona })
		local taps = 0
		brain._castThrough = function()
			taps += 1
			return true
		end
		brainFixture.energy().devSetCeiling(opened.duel.combatant.UserId, "blue", BLUE)

		local startedAt = 0
		local function charge()
			ChargeState.finish(character, 0)
			task.wait()
			ChargeState.set(character, "red", 0)
			startedAt = ChargeState.current(character).startedAt
			brain._shield = BotShield.new(Random.new(1))
			taps = 0
		end
		local function at(seconds: number)
			brain:_watchShield(body, startedAt + seconds)
		end
		local due = 3 - C.SHIELD_LEAD_SEC + MARGIN_SEC

		local wall = fixture.wall(opened.duel, WALL_SIZE, WALL_OFFSET)
		brain._persona = eager
		charge()
		at(C.SHIELD_NOTICE_SEC + MARGIN_SEC)
		at(due)
		check(taps == 0, "answered a charge it could not see")
		wall:Destroy()

		-- One roll: missed once is missed, however long it goes on.
		brain._persona = blind
		charge()
		at(C.SHIELD_NOTICE_SEC + MARGIN_SEC)
		brain._persona = eager
		at(due)
		at(due + TAP_SEC)
		check(taps == 0, "rolled again for the same charge")

		-- The recorded taps raise no pool, so this reads only the clock.
		charge()
		at(C.SHIELD_NOTICE_SEC + MARGIN_SEC)
		at(due)
		check(taps == 2, "no taps at a charge it noticed")
		ChargeState.set(character, "red", 3)
		at(due + TAP_SEC)
		check(taps == 4, "let its taps run out under a held Inferno")

		charge()
		ChargeState.set(character, "red", 2)
		at(C.SHIELD_NOTICE_SEC + MARGIN_SEC)
		at(3 + C.SHIELD_TIER_GRACE_SEC + MARGIN_SEC)
		check(taps == 0, "spent blue on an orb that never grew")
		ChargeState.finish(character, 0)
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
