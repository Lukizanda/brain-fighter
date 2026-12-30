--!strict

----------------------------------------------------------------------
-- ArenaTemplate
----------------------------------------------------------------------
-- Validating an arena template and stamping a clone of it with its arena id.
-- Pure over a Model: it reads tags and attributes and writes `ArenaId` on
-- what it is given.
--
-- `Arena.idOf` reads the instance itself and answers "Default" when the
-- attribute is missing, without walking ancestors. So a clone needs the id on
-- EVERY tagged part; a template carries a sentinel ("Template:<name>") on
-- each, and `stamp` rewrites them before the clone is parented.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local ArenaInstancerConstants = require(script.Parent.ArenaInstancerConstants)

local ArenaTemplate = {}

local function withRoot(model: Model): { Instance }
	local instances = model:GetDescendants()
	table.insert(instances, 1, model)
	return instances
end

-- Returns false and every problem found. A problem is an arena-tagged
-- instance with no ArenaId, a word kit or fossil wall (UNSUPPORTED_ATTRIBUTES),
-- or a model with no block spawn volume or no spawn pad. With `spawnTag` (the
-- mode's), the pad has to carry that tag: SpawnManager would otherwise fall
-- back to any SpawnLocation in the place.
function ArenaTemplate.validate(model: Model, spawnTag: string?): (boolean, { string })
	local problems: { string } = {}
	local hasPad = false
	local hasModePad = false
	local hasVolume = false

	for _, instance in withRoot(model) do
		for _, tag in ArenaInstancerConstants.ARENA_TAGS do
			if CollectionService:HasTag(instance, tag) then
				local id = instance:GetAttribute(Arena.ID_ATTRIBUTE)
				if type(id) ~= "string" or id == "" then
					table.insert(problems, string.format(
						"%s is tagged %s but has no %s", instance:GetFullName(), tag, Arena.ID_ATTRIBUTE
					))
					break
				end
			end
		end
		for _, unsupported in ArenaInstancerConstants.UNSUPPORTED_ATTRIBUTES do
			if instance:GetAttribute(unsupported.attribute) ~= nil then
				table.insert(problems, string.format(
					"%s asks for %s (%s), which instanced arenas do not support",
					instance:GetFullName(), unsupported.feature, unsupported.attribute
				))
			end
		end
		for _, tag in ArenaInstancerConstants.PAD_TAGS do
			if CollectionService:HasTag(instance, tag) then
				hasPad = true
			end
		end
		if instance:IsA("BasePart") and CollectionService:HasTag(instance, ArenaInstancerConstants.VOLUME_TAG) then
			hasVolume = true
		end
		if spawnTag ~= nil and CollectionService:HasTag(instance, spawnTag) then
			hasModePad = true
		end
	end

	if not hasVolume then
		table.insert(problems, string.format(
			"%s has no %s part", model:GetFullName(), ArenaInstancerConstants.VOLUME_TAG
		))
	end

	if not hasPad then
		table.insert(problems, string.format("%s has no spawn pad", model:GetFullName()))
	elseif spawnTag ~= nil and not hasModePad then
		table.insert(problems, string.format("%s has no pad tagged %s", model:GetFullName(), spawnTag))
	end

	return #problems == 0, problems
end

-- Rewrites `ArenaId` to `arenaId` on the root and on every descendant that has
-- the attribute. Call before parenting, so no listener ever sees the sentinel.
function ArenaTemplate.stamp(model: Model, arenaId: string)
	for _, instance in withRoot(model) do
		if instance:GetAttribute(Arena.ID_ATTRIBUTE) ~= nil then
			instance:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
		end
	end
end

return ArenaTemplate
