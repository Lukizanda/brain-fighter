--!strict

----------------------------------------------------------------------
-- bot_is_hittable_and_freezable — a player's spells land on the bot
----------------------------------------------------------------------
-- Through `CastPipeline`, the path a cast remote takes: a projectile damage
-- spell (which has to find the rig through `Hittables`), a slow, and Blizzard.
-- No spell freezes a duelist, so the freeze is applied directly. Energy is set
-- through the ledger's dev seam.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillEffects = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ARENA = "BotDuelTestHit"
local TIMEOUT_SEC = 5
local ENERGY = 100
local FREEZE_SEC = 5
-- Lets the pivoted human and the fresh rig settle before the shot.
local SETTLE_SEC = 1
local COLORS = { "red", "green", "blue" }

type Ctx = {
	player: Player?,
	duel: fixture.Duel?,
	problems: { string },
}

-- The first spell with an effect of `kind` and that delivery.
local function findSpell(kind: string, delivery: string): any
	for _, color in COLORS do
		for tier = 1, SpellRegistry.tierCount(color :: any) do
			local spec = SpellRegistry.getSpell(color :: any, tier) :: any
			if spec.skill.delivery ~= delivery then
				continue
			end
			for _, effect in spec.skill.onImpact do
				if effect.kind == kind then
					return spec
				end
			end
		end
	end
	return nil
end

return {
	name = "bot_is_hittable_and_freezable",

	setup = function(ctx: Ctx)
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local player = ctx.player
		if not player then
			return
		end
		local CastPipeline = require(ServerScriptService.Server.SpellCast.CastPipeline) :: any
		local EnergyLedger = require(ServerScriptService.Server.Economy.EnergyLedger) :: any

		local duel = fixture.open(ARENA, player)
		ctx.duel = duel
		local rig: Model = duel.combatant.Character
		if not rig then
			table.insert(ctx.problems, "no rig")
			return
		end
		local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
		task.wait(SETTLE_SEC)

		local function cast(spec: any): boolean
			EnergyLedger.devSetCeiling(player.UserId, spec.color, ENERGY)
			-- A duel cast is paid for with a hold.
			local ChargeState = require(ServerScriptService.Server.SpellCast.ChargeState) :: any
			local caster = player.Character :: Model
			ChargeState.set(caster, spec.color, spec.tier)
			ChargeState.devBackdate(caster, SpellRegistry.chargeTimeFor(spec.tier))
			local ok, reason = CastPipeline.cast(player.UserId, player.Character, spec.color, spec.tier, rig, player)
			ChargeState.finish(caster)
			if not ok then
				table.insert(ctx.problems, string.format("%s refused: %s", spec.name, tostring(reason)))
			end
			return ok
		end

		local shot = findSpell("damage", "projectile")
		local healthBefore = humanoid.Health
		if cast(shot) then
			local hit = fixture.waitUntil(function()
				return humanoid.Health < healthBefore
			end, TIMEOUT_SEC)
			if not hit then
				table.insert(ctx.problems, shot.name .. " did no damage")
			end
		end

		local chill = findSpell("chill", "instant")
		local walkBefore = humanoid.WalkSpeed
		if cast(chill) then
			if rig:GetAttribute(SkillConstants.FROZEN_ATTRIBUTE) == true
				or humanoid.WalkSpeed ~= walkBefore * SkillConstants.CHILL_WALK_SPEED_FACTOR then
				table.insert(ctx.problems, chill.name .. " did not just slow the rig")
			end
		end

		local storm = findSpell("freeze", "storm")
		healthBefore = humanoid.Health
		if cast(storm) then
			local hit = fixture.waitUntil(function()
				return humanoid.Health < healthBefore
			end, TIMEOUT_SEC)
			if not hit or rig:GetAttribute(SkillConstants.FROZEN_ATTRIBUTE) == true then
				table.insert(ctx.problems, storm.name .. " did not just hurt and slow the rig")
			end
		end

		SkillEffects.apply({ kind = "freeze", durationSec = FREEZE_SEC } :: any, humanoid)
		if rig:GetAttribute(SkillConstants.FROZEN_ATTRIBUTE) ~= true or humanoid.WalkSpeed ~= 0 then
			table.insert(ctx.problems, "a freeze did not stop the rig")
		end
	end,

	teardown = function(ctx: Ctx)
		if ctx.player then
			local EnergyLedger = require(ServerScriptService.Server.Economy.EnergyLedger) :: any
			EnergyLedger.forget(ctx.player.UserId)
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
