--!strict

----------------------------------------------------------------------
-- bot_state_is_forgotten_on_removal — and the service's brain runs
----------------------------------------------------------------------
-- With an arena Model the service gives the bot its own brain: handed
-- energy, it casts unprompted. Closing the duel drops its ledger row.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ARENA = "BT_forgotten"
local ENERGY = 30
-- One think and a windup, with room.
local ACT_TIMEOUT_SEC = 30

type Ctx = {
	player: Player?,
	duel: fixture.Duel?,
	problems: { string },
}

return {
	name = "bot_state_is_forgotten_on_removal",
	-- Two waits of ACT_TIMEOUT_SEC, plus the fixture's wait for a rig.
	timeoutSec = ACT_TIMEOUT_SEC * 2 + 15,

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
		local ledger = require(ServerScriptService.Server.Economy.EnergyLedger) :: any
		local C = require(ServerScriptService.Server.BotDuel.BotDuelConstants) :: any

		local duel = fixture.open(ARENA, player, { arenaModel = true })
		ctx.duel = duel
		local id = duel.combatant.UserId
		local rig: Model = duel.combatant.Character
		if not rig then
			check(false, "no rig")
			return
		end
		check(rig:GetAttribute(HealthConstants.VULNERABLE_MULTIPLIER_ATTRIBUTE) == C.DAMAGE_TAKEN_MULTIPLIER, "no handicap on the rig")

		ledger.devSetCeiling(id, "red", ENERGY)
		ledger.creditBlock(id, "A", "red")
		check(fixture.waitUntil(function()
			return (ledger.snapshot(id).ceiling.red or 0) < ENERGY
		end, ACT_TIMEOUT_SEC), "the service's brain never cast")

		fixture.close(duel)
		ctx.duel = nil
		-- Wait on the thing checked, not on `rig`: the bot may have respawned
		-- since `rig` was read, and a dead body's Parent is already nil, so
		-- that wait returned before the service had ended the duel.
		fixture.waitUntil(function()
			local row = ledger.snapshot(id)
			return row.heldCount == 0 and next(row.ceiling) == nil
		end, ACT_TIMEOUT_SEC)
		local snapshot = ledger.snapshot(id)
		check(snapshot.heldCount == 0 and next(snapshot.ceiling) == nil, "the bot's ledger row survived")
	end,

	teardown = function(ctx: Ctx)
		fixture.close(ctx.duel)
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
