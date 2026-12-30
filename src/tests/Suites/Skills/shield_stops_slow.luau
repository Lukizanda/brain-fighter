--!strict

----------------------------------------------------------------------
-- shield_stops_slow — what a Shield does to Frost Nip's slow
----------------------------------------------------------------------
-- Real casts through `CastPipeline`. In a duel, a shield that takes all of
-- Frost Nip's damage stops the slow as well; if any damage gets through, the
-- slow lands in full. The bot's handicap is part of the damage. A boss arena
-- and Stasis are as they were.
--
-- The rule is the effect's (`stoppedByShield`), so it is also checked on a
-- shot that carries the same effects, and on a skill with no damage.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BotDuelTags = require(ReplicatedStorage.Shared.BotDuel.BotDuelTags)
local DamageBasis = require(ReplicatedStorage.Shared.Health.DamageBasis)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local SkillBuffs = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillDelivery = require(ReplicatedStorage.Shared.Skills.SkillDelivery)
local SkillEffects = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local SkillVisuals = require(ReplicatedStorage.Shared.Skills.SkillVisuals)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local Vulnerability = require(ReplicatedStorage.Shared.Health.Vulnerability)
local BotDuelConstants = require(ServerScriptService.Server.BotDuel.BotDuelConstants)
local CastPipeline = require(ServerScriptService.Server.SpellCast.CastPipeline)
local EnergyLedger = require(ServerScriptService.Server.Economy.EnergyLedger)

local ACTOR_ID = -2000031
-- Its own spot, well above the shipped arenas.
local ORIGIN = Vector3.new(800, 900, 0)
local TARGET_OFFSET = Vector3.new(0, 0, 30)
local LANE_STUDS = 30
local SETTLE_SEC = 0.2
local FLIGHT_SEC = 1
local FULL_HEALTH = 100
local WALK_SPEED = 16
local TOLERANCE = 0.01
local TAP = SpellRegistry.SHIELD_TAP_ABSORB
-- The slow's 3 s, sampled just before and just after its end.
local STILL_SLOW_SEC = 2.7
local OVER_SEC = 0.6
local SHOT_SPEED = 80
local BLOCK_EFFECT = "shield_block"

local DUEL, BOT_DUEL, BOSS = "PvPDuel", "PvPBotDuel", "PvEBoss"

type Case = {
	label: string,
	mode: string,
	pool: number,
	dealt: number,
	left: number,
	chilled: boolean,
	bot: boolean?,
	npc: boolean?,
	health: number?,
	frozen: boolean?,
	tier: number?,
}

local CASES: { Case } = {
	{ label = "no shield", mode = DUEL, pool = 0, dealt = 25, left = 0, chilled = true },
	{ label = "one tap", mode = DUEL, pool = TAP, dealt = 0, left = 0, chilled = false },
	{ label = "two taps", mode = DUEL, pool = TAP * 2, dealt = 0, left = TAP, chilled = false },
	{ label = "partly drained", mode = DUEL, pool = TAP - 1, dealt = 1, left = 0, chilled = true },
	{ label = "bot, one tap", mode = BOT_DUEL, pool = TAP, dealt = 12.5, left = 0, chilled = true, bot = true },
	{ label = "bot, two taps", mode = BOT_DUEL, pool = TAP * 2, dealt = 0, left = 12.5, chilled = false, bot = true },
	-- The damage lands first and kills: no slow is left on the body.
	{ label = "killed", mode = DUEL, pool = 0, dealt = 10, left = 0, chilled = false, health = 10 },
	{ label = "boss arena", mode = BOSS, pool = TAP, dealt = 0, left = 15, chilled = false, npc = true, frozen = true },
	{ label = "Stasis", mode = DUEL, pool = TAP * 2, dealt = 0, left = TAP * 2, chilled = false, frozen = true, tier = 3 },
}

type Ctx = { made: { Instance }, problems: { string }, realSpark: any }

return {
	name = "shield_stops_slow",

	setup = function(ctx: Ctx)
		ctx.made = {}
		ctx.problems = {}
		ctx.realSpark = SkillVisuals.spawnEffectAtPoint
	end,

	run = function(ctx: Ctx)
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end

		-- Only the duel Frost Nip carries the rule.
		for _, color in { "red", "green", "blue" } do
			for tier = 1, SpellRegistry.tierCount(color :: any) do
				local spec = SpellRegistry.getSpell(color :: any, tier)
				for which, skill in { shared = spec.skill, duel = spec.duelSkill } :: { [string]: any } do
					for _, effect in skill.onImpact do
						local expected = spec.name == "Frost Nip" and which == "duel" and effect.kind == "chill"
						check((effect.stoppedByShield == true) == expected,
							string.format("%s %s %s: wrong stoppedByShield", which, spec.name, effect.kind))
					end
				end
			end
		end

		local lanes = 0
		local function rig(name: string, at: Vector3, arenaId: string, health: number): (Model, Humanoid)
			local model = Instance.new("Model")
			model.Name = name
			model:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
			local humanoid = Instance.new("Humanoid")
			humanoid.MaxHealth = health
			humanoid.Health = health
			humanoid.WalkSpeed = WALK_SPEED
			humanoid.Parent = model
			local root = Instance.new("Part")
			root.Name = "HumanoidRootPart"
			root.Anchored = true
			root.CanCollide = false
			root.Position = at
			root.Parent = model
			model.PrimaryPart = root
			model:SetAttribute(HealthConstants.MAX_HEALTH_ATTRIBUTE, health)
			DamageBasis.set(model, FULL_HEALTH)
			model.Parent = workspace
			table.insert(ctx.made, model)
			return model, humanoid
		end
		local function pair(arenaId: string, health: number, tag: string): (Model, Model, Humanoid)
			local at = ORIGIN + Vector3.new(lanes * LANE_STUDS, 0, 0)
			lanes += 1
			local caster = rig("ShieldSlowCaster", at, arenaId, FULL_HEALTH)
			local target, humanoid = rig("ShieldSlowTarget", at + TARGET_OFFSET, arenaId, health)
			CollectionService:AddTag(target, HealthConstants.DAMAGEABLE_TAG)
			CollectionService:AddTag(target, tag)
			return caster, target, humanoid
		end

		for index, case in CASES do
			local slot = Instance.new("Model")
			slot.Name = "ShieldSlow" .. index
			slot:SetAttribute(Arena.ID_ATTRIBUTE, slot.Name)
			slot:SetAttribute(Arena.MODE_ATTRIBUTE, case.mode)
			CollectionService:AddTag(slot, Arena.SLOT_TAG)
			slot.Parent = workspace
			table.insert(ctx.made, slot)
		end

		-- What was drawn where, instead of broadcasting it.
		local sparks: { Vector3 } = {}
		SkillVisuals.spawnEffectAtPoint = function(position: Vector3, effectId: string)
			if effectId == BLOCK_EFFECT then
				table.insert(sparks, position)
			end
		end
		local function sparkedOn(target: Model): boolean
			local root = target.PrimaryPart :: BasePart
			for _, at in sparks do
				if (at - root.Position).Magnitude < LANE_STUDS / 2 then
					return true
				end
			end
			return false
		end

		for index, case in CASES do
			local tag = if case.npc then "NPC" else BotDuelTags.RIG_TAG
			local caster, target, humanoid = pair("ShieldSlow" .. index, case.health or FULL_HEALTH, tag)
			task.wait(SETTLE_SEC)
			if case.bot then
				Vulnerability.grant(target, BotDuelConstants.HANDICAP_WINDOW_SEC, BotDuelConstants.DAMAGE_TAKEN_MULTIPLIER)
			end
			if case.pool > 0 then
				SkillBuffs.grantShield(humanoid, case.pool)
			end
			local tier = case.tier or 2
			local before = humanoid.Health
			EnergyLedger.devSetCeiling(ACTOR_ID, "blue", SpellRegistry.getSpell("blue", tier).cost)
			local ok, reason = CastPipeline.cast(ACTOR_ID, caster, "blue", tier, target, nil)
			check(ok, case.label .. ": refused: " .. tostring(reason))

			local dealt, left = before - humanoid.Health, SkillBuffs.getShield(humanoid)
			check(math.abs(dealt - case.dealt) <= TOLERANCE, string.format("%s: dealt %.2f", case.label, dealt))
			check(math.abs(left - case.left) <= TOLERANCE, string.format("%s: %.2f shield left", case.label, left))
			check(SkillEffects.isChilled(target) == case.chilled, case.label .. ": wrong slow")
			check((target:GetAttribute(SkillConstants.CHILLED_ATTRIBUTE) == true) == case.chilled, case.label .. ": wrong slow flag")
			check(SkillEffects.isFrozen(target) == (case.frozen == true), case.label .. ": wrong freeze")
			local blocked = case.mode ~= BOSS and case.tier == nil and case.dealt == 0
			check(sparkedOn(target) == blocked, case.label .. ": wrong shield spark")
			if case.tier then
				check(SkillBuffs.hasBuff(target, "damageAmp"), case.label .. ": no amplification")
			end
			if case.chilled then
				check(humanoid.WalkSpeed == WALK_SPEED * SkillConstants.CHILL_WALK_SPEED_FACTOR, case.label .. ": wrong speed")
			end
			if case.label == "partly drained" then
				-- Full length even though one point of damage got through.
				task.wait(STILL_SLOW_SEC)
				check(SkillEffects.isChilled(humanoid), "partly drained: the slow was cut short")
				task.wait(OVER_SEC)
				check(not SkillEffects.isChilled(humanoid), "partly drained: the slow ran over")
			end
		end

		-- The same effects on a shot, and with no damage among them.
		local nip = (SpellRegistry.getSpell("blue", 2).duelSkill :: any).onImpact
		local shot: any = {
			name = "ShieldSlowShot",
			delivery = "projectile",
			deliveryParams = { speed = SHOT_SPEED, shellTakesDamage = true },
			onImpact = nip,
		}
		local slowOnly: any = { name = "SlowOnly", delivery = "instant", deliveryParams = {}, onImpact = {} }
		for _, effect in nip do
			if effect.kind == "chill" then
				table.insert(slowOnly.onImpact, effect)
			end
		end
		local function deliver(skill: any, pool: number): Model
			local caster, target, humanoid = pair("ShieldSlow1", FULL_HEALTH, BotDuelTags.RIG_TAG)
			task.wait(SETTLE_SEC)
			SkillBuffs.grantShield(humanoid, pool)
			SkillDelivery.deliver(skill, {
				origin = (caster.PrimaryPart :: BasePart).CFrame,
				target = target,
				source = caster,
				mode = "authoritative",
			})
			task.wait(if skill == shot then FLIGHT_SEC else 0)
			return target
		end
		local held = deliver(shot, TAP)
		check(not SkillEffects.isChilled(held) and SkillBuffs.getShield(held) == 0, "shot, one tap: wrong result")
		check(sparkedOn(held), "shot, one tap: no spark")
		check(SkillEffects.isChilled(deliver(shot, TAP - 1)), "shot, partly drained: no slow")
		check(SkillEffects.isChilled(deliver(slowOnly, TAP)), "a skill with no damage was stopped")
	end,

	teardown = function(ctx: Ctx)
		SkillVisuals.spawnEffectAtPoint = ctx.realSpark
		for _, instance in ctx.made or {} do
			instance:Destroy()
		end
		EnergyLedger.forget(ACTOR_ID)
		CastPipeline.forget(ACTOR_ID)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, "a full block stops the slow; anything less does not"
	end,
}
