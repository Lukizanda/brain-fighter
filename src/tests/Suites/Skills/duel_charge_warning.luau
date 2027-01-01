--!strict

----------------------------------------------------------------------
-- duel_charge_warning — when a player is warned of an Inferno
----------------------------------------------------------------------
-- A real bot duel: the bot rig charges through ChargeState as DuelBot does,
-- and the warning is read off the attribute the player's client draws from.
-- It runs on the server's own clock and checks, unaided.
--
-- NOT covered: the glow (the client suite charge_warning).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local ChargeWarningConstants = require(ReplicatedStorage.Shared.SpellCast.ChargeWarningConstants)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local EnergyLedger = require(ServerScriptService.Server.Economy.EnergyLedger)
local ChargeState = require(ServerScriptService.Server.SpellCast.ChargeState)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ARENA = "BotDuelTestWarn"
local BOSS_MODE = "PvEBoss"
local ATTRIBUTE = ChargeWarningConstants.ATTRIBUTE
local INFERNO = SpellRegistry.getSpell("red", 3)
-- Into the hold, with slack for the check's interval.
local WARNS_AT_SEC = SpellRegistry.chargeTimeFor(INFERNO.tier) - ChargeWarningConstants.LEAD_SEC
local EARLY_SLACK_SEC = 0.05
local LATE_SLACK_SEC = 0.4
-- Several checks.
local SETTLE_SEC = 0.4
-- Between the two pads, taller than either rig.
local WALL_SIZE = Vector3.new(2, 40, 60)
local WALL_AT = Vector3.new(0, 20, 0)

type Ctx = {
	player: Player?,
	duel: fixture.Duel?,
	problems: { string },
}

return {
	name = "duel_charge_warning",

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

		local duel = fixture.open(ARENA, player)
		ctx.duel = duel
		local rig: Model = duel.combatant.Character
		if not rig then
			table.insert(ctx.problems, "no rig")
			return
		end
		local botId = duel.combatant.UserId
		local function warned(): boolean
			return rig:GetAttribute(ATTRIBUTE) == player.UserId
		end
		local function charge(color: string, red: number)
			ChargeState.finish(rig)
			EnergyLedger.devSetCeiling(botId, "red", red)
			ChargeState.set(rig, color, 0)
		end
		-- A charge already past the warning's start.
		local function chargeLate(color: string, red: number)
			charge(color, red)
			ChargeState.devBackdate(rig, WARNS_AT_SEC)
			task.wait(SETTLE_SEC)
		end
		task.wait(SETTLE_SEC)

		local startedAt = os.clock()
		charge("red", INFERNO.cost)
		local came = fixture.waitUntil(warned, INFERNO.cost)
		local after = os.clock() - startedAt
		check(came and after >= WARNS_AT_SEC - EARLY_SLACK_SEC and after <= WARNS_AT_SEC + LATE_SLACK_SEC,
			string.format("warned %s after %.2f s", tostring(came), after))

		local wall = fixture.wall(duel, WALL_SIZE, WALL_AT)
		task.wait(SETTLE_SEC)
		check(not warned(), "still warned behind a wall")
		wall:Destroy()
		task.wait(SETTLE_SEC)
		check(warned(), "the warning did not come back with sight")

		ChargeState.finish(rig, INFERNO.tier)
		task.wait(SETTLE_SEC)
		check(not warned(), "warned after the release")

		chargeLate("red", INFERNO.cost)
		check(warned(), "no warning for a second charge")
		ChargeState.finish(rig, 0)
		task.wait(SETTLE_SEC)
		check(not warned(), "warned after a cancel")

		chargeLate("red", INFERNO.cost - 1)
		check(not warned(), "warned of a caster who cannot pay for Inferno")
		chargeLate("blue", INFERNO.cost)
		check(not warned(), "warned of a blue charge")

		chargeLate("red", INFERNO.cost)
		local slot = duel.parts[1]
		local mode = slot:GetAttribute(Arena.MODE_ATTRIBUTE)
		slot:SetAttribute(Arena.MODE_ATTRIBUTE, BOSS_MODE)
		task.wait(SETTLE_SEC)
		check(not warned(), "warned outside a duel")
		slot:SetAttribute(Arena.MODE_ATTRIBUTE, mode)
		task.wait(SETTLE_SEC)
		check(warned(), "no warning back in the duel")

		local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
		humanoid.Health = 0
		task.wait(SETTLE_SEC)
		check(not warned(), "warned of a dead caster")
	end,

	teardown = function(ctx: Ctx)
		local duel = ctx.duel
		if duel then
			EnergyLedger.forget(duel.combatant.UserId)
		end
		fixture.close(duel)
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
