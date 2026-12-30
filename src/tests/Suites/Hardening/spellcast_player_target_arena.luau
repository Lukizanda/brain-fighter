--!strict

----------------------------------------------------------------------
-- spellcast_player_target_arena — no casting at players you cannot fight
----------------------------------------------------------------------
-- A player's cast at another player passes only when both are in one
-- session whose mode allows PvP. Stand-in rigs play both players through
-- `SpellCastValidation.lookups`; the sessions are real ones.
----------------------------------------------------------------------

local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local SpellRegistry       = require(ReplicatedStorage.Shared.SpellRegistry)
local Arena               = require(ReplicatedStorage.Shared.GameMode.Arena)
local Modes               = require(ReplicatedStorage.Shared.GameMode.Modes)
local CastPipeline        = require(ServerScriptService.Server.SpellCast.CastPipeline)
local SpellCastValidation = require(ServerScriptService.Server.SpellCast.SpellCastValidation)
local SpellCastConstants  = require(ServerScriptService.Server.SpellCast.SpellCastConstants)
local EnergyLedger        = require(ServerScriptService.Server.Economy.EnergyLedger)
local SessionRegistry     = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local ACTOR_ID = -2000004
local START_HEALTH = 100
local ORIGIN = Vector3.new(0, 1000, 0)
local TARGET_OFFSET = Vector3.new(0, 0, 20)
-- Longer than a projectile's flight to the target.
local FLIGHT_SEC = 1

-- Frost Nip freezes without the damage path's gate; Firebolt is a projectile.
local SPELLS = { { color = "blue", tier = 2 }, { color = "red", tier = 1 } }

local DUEL = "TargetGateDuel"
local OTHER_DUEL = "TargetGateOtherDuel"
local BOSS = "TargetGateBoss"

type Outcome = {
	ok: boolean,
	reason: string?,
	banked: number,
	health: number,
	walkSpeed: number,
}

type Ctx = {
	rigs: { Model },
	lookups: any,
	-- label -> one outcome per spell in SPELLS
	outcomes: { [string]: { Outcome } },
}

local function makeRig(ctx: Ctx, name: string, at: Vector3): (Model, Humanoid)
	local model = Instance.new("Model")
	model.Name = name
	local hum = Instance.new("Humanoid")
	hum.MaxHealth = START_HEALTH
	hum.Health = START_HEALTH
	hum.Parent = model
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.CanCollide = false
	root.Position = at
	root.Parent = model
	model.PrimaryPart = root
	model.Parent = workspace
	table.insert(ctx.rigs, model)
	return model, hum
end

-- Cast each spell from one stand-in player at another, placed in the named
-- sessions.
local function castBetween(ctx: Ctx, casterArena: string, targetArena: string): { Outcome }
	local outcomes = {}
	for _, spell in SPELLS do
		local caster = makeRig(ctx, "TargetGateCaster", ORIGIN)
		local target, targetHum = makeRig(ctx, "TargetGateTarget", ORIGIN + TARGET_OFFSET)
		-- A projectile finds its victim by arena and tag.
		caster:SetAttribute(Arena.ID_ATTRIBUTE, casterArena)
		target:SetAttribute(Arena.ID_ATTRIBUTE, casterArena)
		game:GetService("CollectionService"):AddTag(target, "Damageable")
		task.wait(0.1)

		local arenas = { [caster] = casterArena, [target] = targetArena }
		SpellCastValidation.lookups.playerOf = function(model: Model): any
			return arenas[model]
		end
		SpellCastValidation.lookups.sessionOf = function(arenaId: any): any
			return SessionRegistry.forArena(arenaId)
		end

		local cost = SpellRegistry.getSpell(spell.color :: any, spell.tier).cost
		EnergyLedger.devSetCeiling(ACTOR_ID, spell.color :: any, cost)
		local walkBefore = targetHum.WalkSpeed
		local ok, reason = CastPipeline.cast(ACTOR_ID, caster, spell.color, spell.tier, target, nil)
		-- Read the freeze at once, the damage after the flight.
		local walkAfter = targetHum.WalkSpeed
		task.wait(FLIGHT_SEC)

		table.insert(outcomes, {
			ok = ok,
			reason = reason,
			banked = (EnergyLedger.snapshot(ACTOR_ID).ceiling :: any)[spell.color] or 0,
			health = targetHum.Health,
			walkSpeed = if walkAfter < walkBefore then walkAfter else walkBefore,
		})
		caster:Destroy()
		target:Destroy()
	end
	return outcomes
end

return {
	name = "spellcast_player_target_arena",

	setup = function(ctx: Ctx)
		ctx.rigs = {}
		ctx.outcomes = {}
		ctx.lookups = table.clone(SpellCastValidation.lookups)
		SessionRegistry.create(DUEL, Modes.find("PvPDuel"))
		SessionRegistry.create(OTHER_DUEL, Modes.find("PvPDuel"))
		SessionRegistry.create(BOSS, Modes.find("PvEBoss"))
		EnergyLedger.forget(ACTOR_ID)
		CastPipeline.forget(ACTOR_ID)
	end,

	run = function(ctx: Ctx)
		ctx.outcomes.otherArena = castBetween(ctx, DUEL, OTHER_DUEL)
		ctx.outcomes.hub = castBetween(ctx, Arena.LOBBY_ID, Arena.LOBBY_ID)
		ctx.outcomes.teammate = castBetween(ctx, BOSS, BOSS)
		ctx.outcomes.opponent = castBetween(ctx, DUEL, DUEL)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		for _, label in { "otherArena", "hub", "teammate", "opponent" } do
			local outcomes = ctx.outcomes[label]
			if not outcomes or #outcomes ~= #SPELLS then
				return false, label .. " did not run"
			end
			for index, outcome in outcomes do
				local spell = SPELLS[index]
				local what = string.format("%s %s t%d: ok=%s reason=%s banked=%d health=%d walk=%d",
					label, spell.color, spell.tier, tostring(outcome.ok), tostring(outcome.reason),
					outcome.banked, outcome.health, outcome.walkSpeed)
				if label == "opponent" then
					if not outcome.ok or outcome.banked ~= 0 or outcome.health >= START_HEALTH then
						return false, "duel opponent cast did not land: " .. what
					end
				else
					local cost = SpellRegistry.getSpell(spell.color :: any, spell.tier).cost
					if outcome.ok or outcome.reason ~= SpellCastConstants.PLAYER_TARGET_REFUSAL_REASON then
						return false, "not refused: " .. what
					end
					if outcome.banked ~= cost then
						return false, "refusal cost mana: " .. what
					end
					if outcome.health ~= START_HEALTH or outcome.walkSpeed == 0 then
						return false, "refused cast had an effect: " .. what
					end
				end
			end
		end
		return true, "other arena, hub and teammate refused unpaid; duel opponent hit"
	end,

	teardown = function(ctx: Ctx)
		for key, value in ctx.lookups or {} do
			(SpellCastValidation.lookups :: any)[key] = value
		end
		for _, rig in ctx.rigs or {} do
			rig:Destroy()
		end
		SessionRegistry.destroy(DUEL)
		SessionRegistry.destroy(OTHER_DUEL)
		SessionRegistry.destroy(BOSS)
		CastPipeline.forget(ACTOR_ID)
		EnergyLedger.forget(ACTOR_ID)
	end,
}
