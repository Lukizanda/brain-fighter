--!strict

----------------------------------------------------------------------
-- bot_spaces_frost_nips — the gaps between its slows and freezes
----------------------------------------------------------------------
-- Two Frost Nips are FROST_NIP_INTERVAL_SEC apart, any two slows or freezes
-- FREEZE_INTERVAL_SEC, and it does not stand waiting for a Frost Nip that
-- is further off than DECIDE_WAIT_SEC. A Frost Nip it chooses leaves the
-- blue for its Shield taps banked. Reach is stubbed; the clock is ours.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local brainFixture = require(ServerStorage.Tests.Helpers.botBrainFixture)

local ARENA = "BT_frostgap"
local START = 1000
local MARGIN_SEC = 0.5

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_spaces_frost_nips",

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
		brain._reaches = function()
			return true
		end
		brain._castThrough = function()
			return true
		end
		local nip = SpellRegistry.getSpell("blue", 2)
		local blizzard = SpellRegistry.getSpell("blue", 3)
		local nipGap, iceGap = C.FROST_NIP_INTERVAL_SEC, C.FREEZE_INTERVAL_SEC

		check(brain:cast(body, "blue", 2, START), "the first Frost Nip was refused")
		check(not brain:may(nip, body, START + nipGap - MARGIN_SEC), "second Frost Nip inside its gap")
		check(brain:may(nip, body, START + nipGap + MARGIN_SEC), "Frost Nip refused after its gap")
		check(not brain:may(blizzard, body, START + iceGap - MARGIN_SEC), "Blizzard on the heels of a Frost Nip")
		check(brain:may(blizzard, body, START + iceGap + MARGIN_SEC), "Blizzard held to the Frost Nip gap")

		local kept = C.SHIELD_TAPS * SpellRegistry.getSpell(C.SHIELD_SPELL.color, C.SHIELD_SPELL.tier).cost
		brainFixture.energy().devSetCeiling(opened.duel.combatant.UserId, "blue", nip.cost + kept)
		check(brain:choose(body, START + 1, true) == nil, "holds out for a Frost Nip that is far off")
		check(brain:choose(body, START + nipGap - C.DECIDE_WAIT_SEC + MARGIN_SEC, true) ~= nil,
			"will not wait for a Frost Nip that is nearly due")

		local later = START + nipGap + MARGIN_SEC
		check(brain:cast(body, "blue", 3, later), "Blizzard was refused")
		check(not brain:may(nip, body, later + iceGap - MARGIN_SEC), "Frost Nip on the heels of a Blizzard")
		check(brain:may(nip, body, later + iceGap + MARGIN_SEC), "Frost Nip refused after the Blizzard gap")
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
