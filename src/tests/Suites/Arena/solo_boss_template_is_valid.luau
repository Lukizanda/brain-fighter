--!strict

----------------------------------------------------------------------
-- solo_boss_template_is_valid — the boss island copied for the solo fight
----------------------------------------------------------------------
-- The template copied from the scene island passes validation, runs the solo
-- mode, has one boss point and as many letter volumes and walls as the original,
-- and brings its art; its cells keep copies out of each other's streaming radius;
-- the solo mode differs from PvEBoss only in its seat and its arena.
-- A place without the island is skipped.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossLocator = require(ReplicatedStorage.Shared.Boss.BossLocator)
local BreakableWallConstants = require(ReplicatedStorage.Shared.Arena.BreakableWallConstants)
local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)
local TestConstants = require(ReplicatedStorage.TestHarness.TestConstants)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local ArenaInstancerConstants = require(ServerScriptService.Server.Arena.ArenaInstancerConstants)
local ArenaTemplate = require(ServerScriptService.Server.Arena.ArenaTemplate)
local BlockPoolRegistry = require(ServerScriptService.Server.BlockSpawner.BlockPoolRegistry)

-- Workspace.StreamingTargetRadius of the place; a script may not read it.
local STREAMING_TARGET_RADIUS = 1024

local ALLOWED_DIFFERENCES = { minPlayers = true, maxPlayers = true, arenaTemplate = true, soloMode = true }

local function countTagged(root: Instance, tag: string): number
	local count = 0
	for _, instance in root:GetDescendants() do
		if CollectionService:HasTag(instance, tag) then
			count += 1
		end
	end
	return count
end

return {
	name = "solo_boss_template_is_valid",

	verify = function(_ctx: any): (boolean | "SKIP", string?)
		local shared = (Modes.find("PvEBoss") :: any).getConfig()
		local solo = (Modes.find(shared.soloMode) :: any).getConfig()
		for _, pair in { { shared, solo }, { solo, shared } } do
			for key, value in pair[1] do
				if not ALLOWED_DIFFERENCES[key] and type(value) ~= "table" and pair[2][key] ~= value then
					return false, string.format("the two boss fights differ in %s", tostring(key))
				end
			end
		end

		local name = solo.arenaTemplate
		local source = ArenaInstancerConstants.SCENE_TEMPLATES[name]
		local original: Instance? = nil
		for _, slot in CollectionService:GetTagged(Arena.SLOT_TAG) do
			if slot:IsDescendantOf(workspace) and Arena.idOf(slot) == source.arenaId then
				original = slot
			end
		end
		if not original then
			return TestConstants.SKIP, "no boss island in this place"
		end
		local template = ArenaInstancer.findTemplate(name)
		if not template then
			return false, "no template was copied from the island"
		end
		local valid, problems = ArenaTemplate.validate(template, solo.spawnTag)
		if not valid then
			return false, table.concat(problems, "; ")
		end
		if template:GetAttribute(Arena.MODE_ATTRIBUTE) ~= shared.soloMode then
			return false, "the template does not run the solo mode"
		end
		if not template:FindFirstChild(BossLocator.POINT_NAME, true) then
			return false, "the template has no boss point"
		end
		for _, tag in { ArenaInstancerConstants.VOLUME_TAG, BreakableWallConstants.TAG, Arena.SpawnTags.BossOpening } do
			if countTagged(template, tag) ~= countTagged(original, tag) then
				return false, "the template and the island differ in " .. tag
			end
		end
		for _, artName in source.art do
			if not template:FindFirstChild(artName) then
				return false, "the template has no " .. artName
			end
		end
		if BlockPoolRegistry.poolFor(Arena.idOf(template)) then
			return false, "the template got a block pool"
		end

		local layout = ArenaInstancerConstants.TEMPLATE_GRIDS[name]
		local size = template:GetExtentsSize()
		-- From one rim to the facing rim: half an island at each end.
		local gap = layout.stride - math.max(size.X, size.Z)
		if gap < STREAMING_TARGET_RADIUS then
			return false, string.format("a neighbour's edge is %.0f studs from a player on the rim (size %s)", gap, tostring(size))
		end
		return true, nil
	end,
}
