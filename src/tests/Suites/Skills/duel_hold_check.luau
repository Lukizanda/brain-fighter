--!strict

----------------------------------------------------------------------
-- duel_hold_check — a duel spell is paid for with a hold
----------------------------------------------------------------------
-- A real bot duel, the player's casts through CastRequest as the remote runs
-- them. Holds are opened through ChargeState, as ChargeStateService does, and
-- backdated instead of waited out. A refusal must leave the ledger alone and
-- say so, for the client to refund itself.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local EnergyLedger = require(ServerScriptService.Server.Economy.EnergyLedger)
local CastPipeline = require(ServerScriptService.Server.SpellCast.CastPipeline)
local CastRequest = require(ServerScriptService.Server.SpellCast.CastRequest)
local ChargeState = require(ServerScriptService.Server.SpellCast.ChargeState)
local SpellCastConstants = require(ServerScriptService.Server.SpellCast.SpellCastConstants)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ARENA = "BotDuelTestHold"
local BOSS_MODE = "PvEBoss"
local INFERNO = SpellRegistry.getSpell("red", 3)
local FIREBOLT = SpellRegistry.getSpell("red", 1)
-- Placed: cast by a tap after the charge has ended.
local STONE_WALL = SpellRegistry.getSpell("green", 2)
-- Under the reservoir cap, which the ledger holds to.
local ENERGY = 40
-- How much short of its hold an honest cast may look, and one that is not.
local LATE_SEC = 0.2
local SHORT_SEC = 1
local SETTLE_SEC = 0.5

type Ctx = {
	player: Player?,
	duel: fixture.Duel?,
	problems: { string },
}

return {
	name = "duel_hold_check",

	setup = function(ctx: Ctx)
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local player = ctx.player
		if not player then
			return
		end
		local duel = fixture.open(ARENA, player)
		ctx.duel = duel
		local rig: Model = duel.combatant.Character
		local character = player.Character
		if not rig or not character then
			table.insert(ctx.problems, "no rig or no character")
			return
		end
		local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
		task.wait(SETTLE_SEC)

		local function hold(spec: SpellRegistry.Spec, shortBy: number)
			ChargeState.finish(character)
			ChargeState.set(character, spec.color, 0)
			ChargeState.devBackdate(character, SpellRegistry.chargeTimeFor(spec.tier) - shortBy)
		end

		-- Casts, and checks the answer and what the ledger kept.
		local function cast(label: string, spec: SpellRegistry.Spec, accepted: boolean)
			humanoid.Health = humanoid.MaxHealth
			EnergyLedger.devSetCeiling(player.UserId, spec.color, ENERGY)
			local reason: string? = nil
			local debited = false
			CastRequest.handle({
				actorId = player.UserId,
				character = character,
				color = spec.color,
				tier = spec.tier,
				target = if SpellRegistry.needsEnemyTarget(spec) then rig else nil,
				predictedBy = player,
			}, {
				allow = function(): boolean
					return true
				end,
				reply = function(_color: string, _tier: number, said: string, kept: boolean)
					reason, debited = said, kept
				end,
				report = function() end,
			})
			local left = EnergyLedger.snapshot(player.UserId).ceiling[spec.color]
			local wanted = if accepted then ENERGY - spec.cost else ENERGY
			local said = if accepted then nil else SkillConstants.HOLD_REFUSAL_REASON
			if reason ~= said or debited or left ~= wanted then
				table.insert(ctx.problems, string.format("%s: reason %s, debited %s, ledger %s",
					label, tostring(reason), tostring(debited), tostring(left)))
			end
		end

		ChargeState.finish(character)
		cast("no charge", INFERNO, false)
		cast("a tap spell", FIREBOLT, true)

		hold(INFERNO, SHORT_SEC)
		cast("early release", INFERNO, false)

		hold(INFERNO, LATE_SEC)
		cast("a little late to be measured", INFERNO, true)
		cast("a second cast on one hold", INFERNO, false)

		-- Mana that arrives late in a hold: the rival was never warned.
		ChargeState.finish(character)
		EnergyLedger.devSetCeiling(player.UserId, INFERNO.color, INFERNO.cost - 1)
		hold(INFERNO, 0)
		task.wait(SETTLE_SEC)
		cast("mana gained at the end of a hold", INFERNO, false)
		task.wait(SpellCastConstants.WARNED_PAID_SEC + SETTLE_SEC)
		cast("held on after gaining the mana", INFERNO, true)

		hold(INFERNO, 0)
		ChargeState.finish(character, 0)
		cast("end arriving before the cast", INFERNO, true)

		hold(INFERNO, 0)
		ChargeState.finish(character, 0)
		hold(STONE_WALL, 0)
		cast("a hold of another colour", INFERNO, false)

		hold(INFERNO, 0)
		ChargeState.finish(character, 0)
		task.wait(SpellCastConstants.HOLD_CARRY_SEC + SETTLE_SEC)
		cast("long after letting go", INFERNO, false)

		-- The bot waits its own hold: nothing more is asked of it.
		EnergyLedger.devSetCeiling(duel.combatant.UserId, INFERNO.color, ENERGY)
		local ok, reason = CastPipeline.cast(duel.combatant.UserId, rig, INFERNO.color, INFERNO.tier, character, nil)
		if not ok then
			table.insert(ctx.problems, "a server-owned caster was refused: " .. tostring(reason))
		end
		local own = character:FindFirstChildOfClass("Humanoid") :: Humanoid
		own.Health = own.MaxHealth

		local slot = duel.parts[1]
		local mode = slot:GetAttribute(Arena.MODE_ATTRIBUTE)
		slot:SetAttribute(Arena.MODE_ATTRIBUTE, BOSS_MODE)
		ChargeState.finish(character)
		-- Outside a duel the rig is still a target; only the hold is not asked.
		cast("outside a duel", INFERNO, true)
		slot:SetAttribute(Arena.MODE_ATTRIBUTE, mode)

		-- Last: the wall stands in the way of any shot after it.
		hold(STONE_WALL, 0)
		ChargeState.finish(character, 0)
		task.wait(SpellCastConstants.HOLD_CARRY_SEC + SETTLE_SEC)
		cast("a wall put down after a wait", STONE_WALL, true)
		cast("a second wall on one hold", STONE_WALL, false)
	end,

	teardown = function(ctx: Ctx)
		local player = ctx.player
		if player then
			if player.Character then
				ChargeState.finish(player.Character)
			end
			EnergyLedger.forget(player.UserId)
			CastPipeline.forget(player.UserId)
		end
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
