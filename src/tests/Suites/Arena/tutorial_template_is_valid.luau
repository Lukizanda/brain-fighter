--!strict

----------------------------------------------------------------------
-- tutorial_template_is_valid — the authored tutorial room
----------------------------------------------------------------------
-- The place's template passes validation for the tutorial's spawn tag, its
-- letters spell TutorialConstants.WORD in its colour, that word pays for the
-- first-tier spell of that colour, and a Damageable dummy and a way out are
-- inside. The template is place-file content, so a place without it is skipped.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BlockSpawner = require(ReplicatedStorage.Shared.BlockSpawner)
local EnergyEconomy = require(ReplicatedStorage.Shared.EnergyEconomy)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local LetterTables = require(ReplicatedStorage.Shared.BlockSpawner.LetterTables)
local Lobby = require(ReplicatedStorage.Shared.Lobby)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local TestConstants = require(ReplicatedStorage.TestHarness.TestConstants)
local TutorialConstants = require(ReplicatedStorage.Shared.Tutorial.TutorialConstants)
local TutorialMode = require(ReplicatedStorage.Shared.GameMode.Modes.Tutorial)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local ArenaInstancerConstants = require(ServerScriptService.Server.Arena.ArenaInstancerConstants)
local ArenaTemplate = require(ServerScriptService.Server.Arena.ArenaTemplate)

local FIRST_TIER = 1

local function sorted(letters: { string }): string
	table.sort(letters)
	return table.concat(letters)
end

return {
	name = "tutorial_template_is_valid",

	verify = function(_ctx: any): (boolean | "SKIP", string?)
		local config = TutorialMode.getConfig()
		local template = ArenaInstancer.findTemplate(TutorialConstants.ARENA_TEMPLATE)
		if not template then
			return TestConstants.SKIP, "no template " .. TutorialConstants.ARENA_TEMPLATE .. " in this place"
		end
		local valid, problems = ArenaTemplate.validate(template, config.spawnTag)
		if not valid then
			return false, table.concat(problems, "; ")
		end
		if template:GetAttribute(Arena.MODE_ATTRIBUTE) ~= TutorialConstants.MODE_KEY
			or not CollectionService:HasTag(template, Arena.SLOT_TAG) then
			return false, "the template is not an ArenaSlot naming the Tutorial mode"
		end

		local letters: { string } = {}
		local hasDummy, hasExit = false, false
		for _, instance in template:GetDescendants() do
			if CollectionService:HasTag(instance, ArenaInstancerConstants.VOLUME_TAG) then
				local letterTable = instance:GetAttribute(BlockSpawner.LETTER_TABLE_ATTRIBUTE)
				local members = if type(letterTable) == "string" then LetterTables.members(letterTable) else {}
				if #members ~= 1 or instance:GetAttribute(BlockSpawner.COLOR_ONLY_ATTRIBUTE) ~= TutorialConstants.COLOR
					or instance:GetAttribute(BlockSpawner.BLOCK_QUOTA_ATTRIBUTE) ~= 1 then
					return false, instance:GetFullName() .. " is not one letter in the lesson's colour"
				end
				table.insert(letters, members[1])
			elseif CollectionService:HasTag(instance, HealthConstants.DAMAGEABLE_TAG) then
				hasDummy = instance:GetAttribute(Arena.ID_ATTRIBUTE) ~= nil
			elseif CollectionService:HasTag(instance, Lobby.PORTAL_TAG) then
				hasExit = instance:GetAttribute(Lobby.Attributes.TargetArenaId) == Arena.LOBBY_ID
			end
		end
		if sorted(letters) ~= sorted(string.split(TutorialConstants.WORD, "")) then
			return false, "the letters do not spell " .. TutorialConstants.WORD .. ": " .. table.concat(letters)
		end
		if not hasDummy or not hasExit then
			return false, string.format("dummy with an ArenaId=%s, exit to the hub=%s", tostring(hasDummy), tostring(hasExit))
		end

		local energy = EnergyEconomy.computeWordEnergy(TutorialConstants.WORD)
		local cost = SpellRegistry.getSpell(TutorialConstants.COLOR :: any, FIRST_TIER).cost
		if energy < cost then
			return false, string.format("%s pays %d, the spell costs %d", TutorialConstants.WORD, energy, cost)
		end
		return true, nil
	end,
}
