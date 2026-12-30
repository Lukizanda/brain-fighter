--!strict

----------------------------------------------------------------------
-- chill_and_melt — who is slowed, who is frozen, and what red undoes
----------------------------------------------------------------------
--   * Frost Nip slows a duelist (player character, duel bot) and leaves
--     casting open; a boss or NPC it freezes.
--   * A frozen caster is refused blue and green unpaid; red goes out and
--     ends the freeze, the slow and a damage amplification that came with it. Blue and
--     green leave a slow alone.
--   * The slow and the freeze overlap in either order, extend, never
--     shorten, and give back the rig's current base speed.
--   * Death and despawn leave nothing behind.
----------------------------------------------------------------------

local CollectionService   = game:GetService("CollectionService")
local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BotDuelTags    = require(ReplicatedStorage.Shared.BotDuel.BotDuelTags)
local SkillBuffs     = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillEffects   = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local SkillInterrupt = require(ReplicatedStorage.Shared.Skills.SkillInterrupt)
local SpellExecutor  = require(ReplicatedStorage.Shared.SpellExecutor)
local SpellRegistry  = require(ReplicatedStorage.Shared.SpellRegistry)
local CastPipeline   = require(ServerScriptService.Server.SpellCast.CastPipeline)
local EnergyLedger   = require(ServerScriptService.Server.Economy.EnergyLedger)

local ACTOR_ID = -2000011
-- Its own spot, well above the shipped arenas.
local ORIGIN = Vector3.new(-400, 900, 0)
local TARGET_OFFSET = Vector3.new(0, 0, 40)
local BASE_SPEED = 16
local OTHER_BASE_SPEED = 10
local SLOWED = BASE_SPEED * SkillConstants.CHILL_WALK_SPEED_FACTOR
local HEALTH = 1000
local NPC_TAG = "NPC"
-- The overlap checks: a short and a long status, sampled between their ends
-- and after both.
local SHORT_SEC = 0.4
local LONG_SEC = 1.0
local BETWEEN_SEC = 0.7
local AFTER_SEC = 0.6
local PURGE_SEC = 0.3
local FAR_SEC = 30
local AMP = 1.5

type Ctx = {
	player: Player?,
	rigs: { Model },
	problems: { string },
}

return {
	name = "chill_and_melt",

	setup = function(ctx: Ctx)
		ctx.rigs = {}
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end

		local function rig(tag: string, at: Vector3?): (Model, Humanoid)
			local model = Instance.new("Model")
			model.Name = "ChillRig" .. tag
			local hum = Instance.new("Humanoid")
			hum.MaxHealth = HEALTH
			hum.Health = HEALTH
			hum.WalkSpeed = BASE_SPEED
			hum.Parent = model
			local root = Instance.new("Part")
			root.Name = "HumanoidRootPart"
			root.Anchored = true
			root.CanCollide = false
			root.Position = at or ORIGIN
			root.Parent = model
			model.PrimaryPart = root
			CollectionService:AddTag(model, tag)
			model.Parent = workspace
			table.insert(ctx.rigs, model)
			return model, hum
		end

		local function castOn(color: string, tier: number, caster: Model, target: Model?)
			SpellExecutor.cast(SpellRegistry.getSpell(color :: any, tier), caster, target, { mode = "authoritative" })
		end
		local function cast(color: string, tier: number, caster: Model, target: Model?): (boolean, string?, number)
			local cost = SpellRegistry.getSpell(color :: any, tier).cost
			EnergyLedger.devSetCeiling(ACTOR_ID, color, cost)
			local ok, reason = CastPipeline.cast(ACTOR_ID, caster, color, tier, target, nil)
			return ok, reason, EnergyLedger.snapshot(ACTOR_ID).ceiling[color] or 0
		end
		local function apply(kind: string, hum: Humanoid, seconds: number)
			SkillEffects.apply({ kind = kind, durationSec = seconds } :: any, hum)
		end
		local function flag(model: Model, name: string): boolean
			return model:GetAttribute(name) == true
		end
		local FROZEN, CHILLED = SkillConstants.FROZEN_ATTRIBUTE, SkillConstants.CHILLED_ATTRIBUTE

		-- Who is slowed and who is frozen.
		local enemy = rig(NPC_TAG, ORIGIN + TARGET_OFFSET)
		do
			local model, hum = rig(BotDuelTags.RIG_TAG)
			CollectionService:AddTag(model, NPC_TAG)
			local pending = SkillInterrupt.begin(hum)
			castOn("blue", 2, enemy, model)
			check(hum.WalkSpeed == SLOWED, "Frost Nip on the bot: speed " .. hum.WalkSpeed)
			check(flag(model, CHILLED) and not flag(model, FROZEN), "Frost Nip on the bot: wrong flags")
			check(not pending.cancelled, "Frost Nip cancelled a pending cast")
			check(not SkillInterrupt.begin(hum).cancelled, "Frost Nip silenced the target")

			-- Casting while chilled: blue and green neither blocked nor a melt.
			for _, color in { "blue", "green" } do
				local ok, reason = cast(color, 1, model, nil)
				check(ok, color .. " refused while chilled: " .. tostring(reason))
				check(SkillEffects.isChilled(model), color .. " melted the slow")
			end
			local ok, reason = cast("red", 1, model, enemy)
			check(ok, "red refused while chilled: " .. tostring(reason))
			check(not SkillEffects.isChilled(model) and not flag(model, CHILLED), "red left the slow")
			check(hum.WalkSpeed == BASE_SPEED, "speed after melting a slow: " .. hum.WalkSpeed)
			check(model:GetAttribute(SkillConstants.MELTED_AT_ATTRIBUTE) ~= nil, "no melt stamp")
		end
		for _, tag in { SkillConstants.BOSS_TAG, NPC_TAG } do
			local model, hum = rig(tag)
			castOn("blue", 2, enemy, model)
			check(hum.WalkSpeed == 0 and flag(model, FROZEN), "Frost Nip did not freeze a " .. tag)
			check(not flag(model, CHILLED), "Frost Nip chilled a " .. tag)
			check(SkillInterrupt.begin(hum).cancelled, "Frost Nip did not silence a " .. tag)
		end
		local character = ctx.player and ctx.player.Character
		local human = character and character:FindFirstChildOfClass("Humanoid")
		if character and human then
			local before = human.WalkSpeed
			castOn("blue", 2, enemy, character)
			check(human.WalkSpeed == before * SkillConstants.CHILL_WALK_SPEED_FACTOR,
				"Frost Nip on a player: speed " .. human.WalkSpeed)
			check(not flag(character, FROZEN), "Frost Nip froze a player")
			SkillEffects.melt(character)
			check(human.WalkSpeed == before, "player speed after the melt: " .. human.WalkSpeed)
		else
			check(false, "no player character")
		end

		-- A freeze with an amplification, which no roster spell puts on a
		-- duelist: only red goes out, and it ends all of it.
		do
			local model, hum = rig(BotDuelTags.RIG_TAG)
			castOn("blue", 2, enemy, model)
			apply("freeze", hum, FAR_SEC)
			SkillBuffs.applyBuff(hum, "damageAmp", AMP, FAR_SEC)
			check(hum.WalkSpeed == 0 and flag(model, FROZEN), "a freeze did not stop the bot")
			for _, spell in { { "blue", 1 }, { "green", 1 } } do
				local color, tier = spell[1] :: any, spell[2] :: any
				local spec = SpellRegistry.getSpell(color, tier)
				local ok, reason, banked = cast(color, tier, model, nil)
				check(not ok and reason == SkillConstants.FROZEN_REFUSAL_REASON, spec.name .. " went out while frozen")
				check(banked == spec.cost, spec.name .. " refused but paid")
				check(not SpellExecutor.canCast(spec, model, nil).ok, "client check allows " .. spec.name)
			end
			check(SkillEffects.isFrozen(model), "a refused cast melted the freeze")

			local launched = 0
			local watch = workspace.ChildAdded:Connect(function(child: Instance)
				if child.Name == "SkillProjectile" then
					launched += 1
				end
			end)
			check(SpellExecutor.canCast(SpellRegistry.getSpell("red", 1), model, enemy).ok, "client check blocks red")
			local ok, reason = cast("red", 1, model, enemy)
			check(ok, "red refused while frozen: " .. tostring(reason))
			check(not SkillEffects.isFrozen(model) and not flag(model, FROZEN), "red left the freeze")
			check(not SkillEffects.isChilled(model), "red left the slow under the freeze")
			check(not SkillBuffs.hasBuff(model, "damageAmp"), "red left the amplification")
			check(hum.WalkSpeed == BASE_SPEED, "speed after melting a freeze: " .. hum.WalkSpeed)
			task.wait(PURGE_SEC)
			watch:Disconnect()
			check(launched > 0, "the melting Firebolt never launched")
		end

		-- Overlap, both ways round.
		do
			local freezeFirst, freezeFirstHum = rig(BotDuelTags.RIG_TAG)
			local chillFirst, chillFirstHum = rig(BotDuelTags.RIG_TAG)
			local extended, extendedHum = rig(BotDuelTags.RIG_TAG)
			freezeFirst:SetAttribute(SkillConstants.BASE_WALK_SPEED_ATTRIBUTE, BASE_SPEED)
			apply("freeze", freezeFirstHum, SHORT_SEC)
			apply("chill", freezeFirstHum, LONG_SEC)
			apply("chill", chillFirstHum, SHORT_SEC)
			apply("freeze", chillFirstHum, LONG_SEC)
			apply("chill", extendedHum, SHORT_SEC)
			apply("chill", extendedHum, LONG_SEC)
			apply("chill", extendedHum, SHORT_SEC)
			check(freezeFirstHum.WalkSpeed == 0 and chillFirstHum.WalkSpeed == 0, "a freeze must beat a slow")
			-- What the rig's owner says its speed is now, not at the first hit.
			freezeFirst:SetAttribute(SkillConstants.BASE_WALK_SPEED_ATTRIBUTE, OTHER_BASE_SPEED)

			task.wait(BETWEEN_SEC)
			check(freezeFirstHum.WalkSpeed == OTHER_BASE_SPEED * SkillConstants.CHILL_WALK_SPEED_FACTOR,
				"freeze over, slow left: speed " .. freezeFirstHum.WalkSpeed)
			check(not SkillInterrupt.begin(freezeFirstHum).cancelled, "still silenced once only slowed")
			check(chillFirstHum.WalkSpeed == 0 and not SkillEffects.isChilled(chillFirst),
				"slow over, freeze left: speed " .. chillFirstHum.WalkSpeed)
			check(SkillEffects.isChilled(extended), "a longer slow did not extend")

			task.wait(AFTER_SEC)
			check(freezeFirstHum.WalkSpeed == OTHER_BASE_SPEED, "freeze then slow: ends at " .. freezeFirstHum.WalkSpeed)
			check(chillFirstHum.WalkSpeed == BASE_SPEED, "slow then freeze: ends at " .. chillFirstHum.WalkSpeed)
			check(extendedHum.WalkSpeed == BASE_SPEED, "extended slow: ends at " .. extendedHum.WalkSpeed)
			for _, model in { freezeFirst, chillFirst, extended } do
				check(not flag(model, FROZEN) and not flag(model, CHILLED), "a flag outlived its status")
			end
		end

		-- Death and despawn mid-slow.
		do
			local dying, dyingHum = rig(BotDuelTags.RIG_TAG)
			local leaving, leavingHum = rig(BotDuelTags.RIG_TAG)
			for _, hum in { dyingHum, leavingHum } do
				apply("chill", hum, FAR_SEC)
				apply("freeze", hum, FAR_SEC)
			end
			dyingHum.Health = 0
			leaving:Destroy()
			task.wait(PURGE_SEC)
			for _, hum in { dyingHum, leavingHum } do
				check(not SkillEffects.isChilled(hum) and not SkillEffects.isFrozen(hum), "a hold outlived its rig")
			end
			check(not flag(dying, CHILLED) and not flag(dying, FROZEN), "flags left on a dead rig")
		end
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, "slow, freeze, melt, overlap and cleanup as designed"
	end,

	teardown = function(ctx: Ctx)
		for _, model in ctx.rigs do
			model:Destroy()
		end
		if ctx.player and ctx.player.Character then
			SkillEffects.melt(ctx.player.Character)
		end
		EnergyLedger.forget(ACTOR_ID)
		CastPipeline.forget(ACTOR_ID)
	end,
}
