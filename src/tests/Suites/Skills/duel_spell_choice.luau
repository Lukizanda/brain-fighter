--!strict

----------------------------------------------------------------------
-- duel_spell_choice — who casts the duel version of a spell
----------------------------------------------------------------------
-- `SpellRegistry.forCaster` is the one chooser: the client's prediction asks
-- it about the player's character, the server about the same character, the
-- bot about its rig. In a real bot-duel session all three get `duelSkill`;
-- in the hub, a boss arena or an arena with no slot, the Spec comes back
-- untouched. The numbers themselves are `duel_damage`'s.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local BOT_ARENA = "DuelChoiceBot"
local COLORS = { "red", "green", "blue" }
-- Which modes are duels; every other registered mode must not be.
local DUEL_MODES = { PvPDuel = true, PvPBotDuel = true }

type Ctx = {
	player: Player?,
	duel: fixture.Duel?,
	made: { Instance },
	problems: { string },
}

local function eachSpell(visit: (spec: SpellRegistry.Spec) -> ())
	for _, color in COLORS do
		for tier = 1, SpellRegistry.tierCount(color :: any) do
			visit(SpellRegistry.getSpell(color :: any, tier))
		end
	end
end

return {
	name = "duel_spell_choice",

	setup = function(ctx: Ctx)
		ctx.made = {}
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
		local function expectDuel(caster: Humanoid | Model, who: string)
			eachSpell(function(spec)
				local chosen = SpellRegistry.forCaster(spec, caster)
				check(chosen.skill == (spec.duelSkill or spec.skill), who .. " did not get the duel " .. spec.name)
				check(SpellRegistry.forCaster(chosen, caster) == chosen, who .. ": choosing twice changed " .. spec.name)
				check(chosen.name == spec.name and chosen.cost == spec.cost and chosen.tier == spec.tier,
					who .. ": the duel " .. spec.name .. " changed more than its skill")
			end)
		end
		local function expectShared(caster: Humanoid | Model, who: string)
			eachSpell(function(spec)
				check(SpellRegistry.forCaster(spec, caster) == spec, who .. " got a changed " .. spec.name)
			end)
		end

		-- A rig in a slot of each registered mode, and in no slot.
		local function rigIn(arenaId: string, mode: string?): Model
			if mode then
				local slot = Instance.new("Model")
				slot:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
				slot:SetAttribute(Arena.MODE_ATTRIBUTE, mode)
				CollectionService:AddTag(slot, Arena.SLOT_TAG)
				slot.Parent = workspace
				table.insert(ctx.made, slot)
			end
			local rig = Instance.new("Model")
			rig:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
			Instance.new("Humanoid").Parent = rig
			rig.Parent = workspace
			table.insert(ctx.made, rig)
			return rig
		end
		for _, mode in Modes.list() do
			local rig = rigIn("DuelChoice" .. mode, mode)
			local expect = if (DUEL_MODES :: any)[mode] then expectDuel else expectShared
			expect(rig, mode)
			expect(rig:FindFirstChildOfClass("Humanoid") :: Humanoid, mode .. " humanoid")
		end
		expectShared(rigIn("DuelChoiceNoSlot", nil), "an arena with no slot")
		expectShared(rigIn(Arena.LOBBY_ID, nil), "the hub")

		-- The real thing: the player's character, and the bot's rig.
		check(player.Character ~= nil, "no character")
		expectShared(player.Character :: Model, "the player before the duel")
		local duel = fixture.open(BOT_ARENA, player)
		ctx.duel = duel
		expectDuel(player.Character :: Model, "the player in a bot duel")
		check(duel.combatant.Character ~= nil, "no bot rig")
		if duel.combatant.Character then
			expectDuel(duel.combatant.Character, "the bot")
		end
		fixture.close(duel)
		ctx.duel = nil
		expectShared(player.Character :: Model, "the player after the duel")
	end,

	teardown = function(ctx: Ctx)
		fixture.close(ctx.duel)
		for _, instance in ctx.made or {} do
			instance:Destroy()
		end
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if not ctx.player then
			return false, "no player on the server"
		end
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, "one answer for client, server and bot in every mode"
	end,
}
