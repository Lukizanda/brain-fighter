--!strict

----------------------------------------------------------------------
-- arena_template_stamps_every_tagged_part — ArenaTemplate
----------------------------------------------------------------------
-- After `stamp` nothing holds the sentinel and every tagged instance has the
-- id; `validate` rejects a template with one unattributed tagged part, one
-- with no block volume, one with no pad, one with no pad of the mode's tag, and
-- one holding a word kit, a fossil wall or an unattributed gate zone.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BlockSpawner = require(ReplicatedStorage.Shared.BlockSpawner)
local BreakableWallConstants = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants)
local FossilConstants = require(ReplicatedStorage.Shared.BlockSpawner.FossilConstants)
local arenaTemplateFixture = require(ServerStorage.Tests.Helpers.arenaTemplateFixture)
local ArenaTemplate = require(ServerScriptService.Server.Arena.ArenaTemplate)

local ARENA_ID = "StampTest-1"

return {
	name = "arena_template_stamps_every_tagged_part",

	setup = function(ctx: any)
		ctx.template = arenaTemplateFixture.build()
	end,

	verify = function(ctx: any): (boolean, string?)
		local template: Model = ctx.template
		local ok, problems = ArenaTemplate.validate(template, Arena.SpawnTags.PvPArena)
		if not ok then
			return false, "the fixture template is rejected: " .. table.concat(problems, "; ")
		end

		local clone = template:Clone()
		ArenaTemplate.stamp(clone, ARENA_ID)
		local instances = clone:GetDescendants()
		table.insert(instances, clone)
		for _, instance in instances do
			local id = instance:GetAttribute(Arena.ID_ATTRIBUTE)
			if id == arenaTemplateFixture.SENTINEL then
				return false, instance.Name .. " still holds the sentinel"
			end
			if #CollectionService:GetTags(instance) > 0 and id ~= ARENA_ID then
				return false, string.format("%s is tagged but has ArenaId %s", instance.Name, tostring(id))
			end
		end

		local unstamped = template:Clone()
		local unstampedLetters = unstamped:FindFirstChild("Letters") :: Instance
		unstampedLetters:SetAttribute(Arena.ID_ATTRIBUTE, nil)
		if ArenaTemplate.validate(unstamped) then
			return false, "a tagged part with no ArenaId passed validation"
		end

		local letterless = template:Clone()
		local removedLetters = letterless:FindFirstChild("Letters") :: Instance
		removedLetters:Destroy()
		if ArenaTemplate.validate(letterless) then
			return false, "a template with no block volume passed validation"
		end

		local padless = template:Clone()
		local removedPad = padless:FindFirstChild("Pad") :: Instance
		removedPad:Destroy()
		if ArenaTemplate.validate(padless) then
			return false, "a template with no spawn pad passed validation"
		end

		local kitted = template:Clone()
		local kitLetters = kitted:FindFirstChild("Letters") :: Instance
		kitLetters:SetAttribute(BlockSpawner.WORD_KIT_ATTRIBUTE, 1)
		if ArenaTemplate.validate(kitted) then
			return false, "a template with a word kit passed validation"
		end

		local fossiled = template:Clone()
		local fossilFloor = fossiled:FindFirstChild("Floor") :: Instance
		fossilFloor:SetAttribute(FossilConstants.TABLE_ATTRIBUTE, "Any")
		if ArenaTemplate.validate(fossiled) then
			return false, "a template with a fossil wall passed validation"
		end

		local zoned = template:Clone()
		local zoneFloor = zoned:FindFirstChild("Floor") :: Instance
		CollectionService:AddTag(zoneFloor, BreakableWallConstants.ZONE_TAG)
		if ArenaTemplate.validate(zoned) then
			return false, "a gate zone with no ArenaId passed validation"
		end

		if ArenaTemplate.validate(template, Arena.SpawnTags.PvEArena) then
			return false, "a template with no pad of the mode's tag passed validation"
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.template then
			ctx.template:Destroy()
		end
	end,
}
