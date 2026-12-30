--!strict

----------------------------------------------------------------------
-- bot_duel_template_is_valid — the authored bot duel template
----------------------------------------------------------------------
-- The place's `ServerStorage.ArenaTemplates` template passes validation for
-- the bot duel's spawn tag, has a bot pad, and got no pool of its own at
-- boot. The template is place-file content, not on disk, so a place without
-- it is skipped.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local PvPBotDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPBotDuel)
local TestConstants = require(ServerStorage.Tests.TestConstants)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local ArenaTemplate = require(ServerScriptService.Server.Arena.ArenaTemplate)
local BlockPoolRegistry = require(ServerScriptService.Server.BlockSpawner.BlockPoolRegistry)

return {
	name = "bot_duel_template_is_valid",

	verify = function(_ctx: any): (boolean | "SKIP", string?)
		local config = (PvPBotDuel :: any).getConfig()
		if type(config.arenaTemplate) ~= "string" then
			return false, "the bot duel names no arena template"
		end
		local template = ArenaInstancer.findTemplate(config.arenaTemplate)
		if not template then
			return TestConstants.SKIP, "no template " .. config.arenaTemplate .. " in this place"
		end

		local valid, problems = ArenaTemplate.validate(template, config.spawnTag)
		if not valid then
			return false, table.concat(problems, "; ")
		end
		local hasBotPad = false
		for _, instance in template:GetDescendants() do
			if CollectionService:HasTag(instance, Arena.SpawnTags.BotDuel) then
				hasBotPad = true
			end
		end
		if not hasBotPad then
			return false, "the template has no bot pad"
		end
		if BlockPoolRegistry.poolFor(Arena.idOf(template)) then
			return false, "the template got a block pool"
		end
		return true, nil
	end,
}
