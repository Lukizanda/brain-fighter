--!strict

----------------------------------------------------------------------
-- duel_damage — what each damage spell does in a duel and in a boss arena
----------------------------------------------------------------------
-- Real casts through `CastPipeline`, one lane each, in a slot of every mode:
-- at a duelist, at the duel bot with its handicap, and in a boss arena, each
-- also with Blizzard's amplification and behind one Shield tap. The numbers
-- are the plan's (wiki/design/pvp-spells.md), written out here on purpose.
--
-- No spell may take a full-health duelist or bot to 0. One pair does, and is
-- named below so that a second one fails the test.
--
-- Flame Cloak, which has to be run into someone, is in `flame_cloak`.
--
-- Targets have the damage base of a duelist but ten times the health, so a
-- lethal hit is still measured whole.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local DamageBasis = require(ReplicatedStorage.Shared.Health.DamageBasis)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local SkillBuffs = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SkillEffects = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local Vulnerability = require(ReplicatedStorage.Shared.Health.Vulnerability)
local BotDuelConstants = require(ServerScriptService.Server.BotDuel.BotDuelConstants)
local CastPipeline = require(ServerScriptService.Server.SpellCast.CastPipeline)
local EnergyLedger = require(ServerScriptService.Server.Economy.EnergyLedger)

local ACTOR_ID = -2000021
-- Its own spot, well above the shipped arenas.
local ORIGIN = Vector3.new(400, 900, 0)
local TARGET_OFFSET = Vector3.new(0, 0, 40)
-- Wider than a shot can stray.
local LANE_STUDS = 30
local SETTLE_SEC = 0.2
-- Longer than any shot here flies.
local FLIGHT_SEC = 2
local FULL_HEALTH = 100
local HEALTH_SCALE = 10
local TOLERANCE = 0.01
-- One Shield tap.
local SHIELD_POOL = 25

type Spell = { name: string, color: string, tier: number, duel: number, boss: number }

local SPELLS: { Spell } = {
	{ name = "Firebolt", color = "red", tier = 1, duel = 17.5, boss = 7 },
	{ name = "Inferno", color = "red", tier = 3, duel = 50, boss = 32 },
	{ name = "Frost Nip", color = "blue", tier = 2, duel = 25, boss = 10 },
}

type Case = { label: string, mode: string?, bot: boolean, amped: boolean, shielded: boolean }

local CASES: { Case } = {
	{ label = "human duel", mode = "PvPDuel", bot = false, amped = false, shielded = false },
	{ label = "human duel, amped", mode = "PvPDuel", bot = false, amped = true, shielded = false },
	{ label = "human in a bot duel", mode = "PvPBotDuel", bot = false, amped = false, shielded = false },
	{ label = "human in a bot duel, amped", mode = "PvPBotDuel", bot = false, amped = true, shielded = false },
	{ label = "bot", mode = "PvPBotDuel", bot = true, amped = false, shielded = false },
	{ label = "bot, amped", mode = "PvPBotDuel", bot = true, amped = true, shielded = false },
	{ label = "boss arena", mode = "PvEBoss", bot = false, amped = false, shielded = false },
	{ label = "boss arena, amped", mode = "PvEBoss", bot = false, amped = true, shielded = false },
	-- An arena with no slot, as the hub and the Default arena are.
	{ label = "no slot", mode = nil, bot = false, amped = false, shielded = false },
	{ label = "human duel, shielded", mode = "PvPDuel", bot = false, amped = false, shielded = true },
	{ label = "bot, shielded", mode = "PvPBotDuel", bot = true, amped = false, shielded = true },
	{ label = "boss arena, shielded", mode = "PvEBoss", bot = false, amped = false, shielded = true },
}

-- Two spells, 40 mana. Possible only while a freeze outlasts Inferno's hold.
local KNOWN_LETHAL = { ["Inferno on bot, amped"] = true }

type Shot = { what: string, expected: number, shieldLeft: number, duel: boolean, humanoid: Humanoid, before: number }

type Ctx = {
	made: { Instance },
	problems: { string },
	table: { string },
}

return {
	name = "duel_damage",

	setup = function(ctx: Ctx)
		ctx.made = {}
		ctx.problems = {}
		ctx.table = {}
	end,

	run = function(ctx: Ctx)
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end

		check(HealthConstants.DEFAULT_MAX_HEALTH == FULL_HEALTH, "a player no longer has 100 health")
		check(BotDuelConstants.MAX_HEALTH == FULL_HEALTH, "the bot no longer has 100 health")

		local ampEffect: any = nil
		for _, effect in SpellRegistry.getSpell("blue", 3).skill.onImpact do
			if effect.kind == "buff" then
				ampEffect = effect
			end
		end
		assert(ampEffect, "Blizzard has no amplification")

		local function rig(name: string, at: Vector3, arenaId: string): (Model, Humanoid)
			local model = Instance.new("Model")
			model.Name = name
			model:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
			local humanoid = Instance.new("Humanoid")
			humanoid.MaxHealth = FULL_HEALTH * HEALTH_SCALE
			humanoid.Health = humanoid.MaxHealth
			humanoid.Parent = model
			local root = Instance.new("Part")
			root.Name = "HumanoidRootPart"
			root.Anchored = true
			root.CanCollide = false
			root.Position = at
			root.Parent = model
			model.PrimaryPart = root
			-- HealthService sizes a Damageable rig from this.
			model:SetAttribute(HealthConstants.MAX_HEALTH_ATTRIBUTE, humanoid.MaxHealth)
			DamageBasis.set(model, FULL_HEALTH)
			model.Parent = workspace
			table.insert(ctx.made, model)
			return model, humanoid
		end

		type Lane = { case: Case, spell: Spell, caster: Model, target: Model, humanoid: Humanoid }
		local lanes: { Lane } = {}
		for caseIndex, case in CASES do
			local arenaId = "DuelDamage" .. caseIndex
			if case.mode then
				local slot = Instance.new("Model")
				slot.Name = arenaId
				slot:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
				slot:SetAttribute(Arena.MODE_ATTRIBUTE, case.mode)
				CollectionService:AddTag(slot, Arena.SLOT_TAG)
				slot.Parent = workspace
				table.insert(ctx.made, slot)
			end
			for _, spell in SPELLS do
				local at = ORIGIN + Vector3.new(#lanes * LANE_STUDS, 0, 0)
				local caster = rig("DuelDamageCaster", at, arenaId)
				local target, humanoid = rig("DuelDamageTarget", at + TARGET_OFFSET, arenaId)
				CollectionService:AddTag(target, HealthConstants.DAMAGEABLE_TAG)
				table.insert(lanes, { case = case, spell = spell, caster = caster, target = target, humanoid = humanoid })
			end
		end
		task.wait(SETTLE_SEC)

		local shots: { Shot } = {}
		for _, lane in lanes do
			local case, spell = lane.case, lane.spell
			local expected = if case.mode == "PvPDuel" or case.mode == "PvPBotDuel" then spell.duel else spell.boss
			local shieldLeft = 0
			if case.bot then
				Vulnerability.grant(lane.target, BotDuelConstants.HANDICAP_WINDOW_SEC, BotDuelConstants.DAMAGE_TAKEN_MULTIPLIER)
				expected *= BotDuelConstants.DAMAGE_TAKEN_MULTIPLIER
			end
			if case.amped then
				SkillEffects.apply(ampEffect, lane.target)
				expected *= ampEffect.magnitude
			end
			if case.shielded then
				SkillBuffs.grantShield(lane.humanoid, SHIELD_POOL)
				local isShot = SpellRegistry.getSpell(spell.color :: any, spell.tier).skill.delivery == "projectile"
				if isShot and case.mode == "PvEBoss" then
					-- Outside a duel the shell stops a shot whole, for a flat cost.
					shieldLeft = SHIELD_POOL - SkillBuffs.SHELL_BLOCK_COST
					expected = 0
				else
					-- In one, what the shield cannot hold gets through.
					shieldLeft = math.max(0, SHIELD_POOL - expected)
					expected = math.max(0, expected - SHIELD_POOL)
				end
			end
			local what = string.format("%s on %s", spell.name, case.label)
			local before = lane.humanoid.Health
			local cost = SpellRegistry.getSpell(spell.color :: any, spell.tier).cost
			EnergyLedger.devSetCeiling(ACTOR_ID, spell.color :: any, cost)
			local ok, reason = CastPipeline.cast(ACTOR_ID, lane.caster, spell.color, spell.tier, lane.target, nil)
			check(ok, what .. " refused: " .. tostring(reason))
			table.insert(shots, {
				what = what,
				expected = expected,
				shieldLeft = shieldLeft,
				duel = case.mode ~= nil and case.mode ~= "PvEBoss",
				humanoid = lane.humanoid,
				before = before,
			})
		end
		task.wait(FLIGHT_SEC)

		for _, shot in shots do
			local dealt = shot.before - shot.humanoid.Health
			table.insert(ctx.table, string.format("%s=%.2f", shot.what, dealt))
			check(math.abs(dealt - shot.expected) <= TOLERANCE,
				string.format("%s: expected %.2f, dealt %.2f", shot.what, shot.expected, dealt))
			local left = SkillBuffs.getShield(shot.humanoid)
			check(math.abs(left - shot.shieldLeft) <= TOLERANCE,
				string.format("%s: expected %.2f shield left, got %.2f", shot.what, shot.shieldLeft, left))
			if shot.duel then
				local lethal = dealt >= FULL_HEALTH
				check(lethal == (KNOWN_LETHAL[shot.what] == true),
					string.format("%s: %.2f of %d health, lethal=%s", shot.what, dealt, FULL_HEALTH, tostring(lethal)))
			end
		end
	end,

	teardown = function(ctx: Ctx)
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
		return true, table.concat(ctx.table, ", ")
	end,
}
