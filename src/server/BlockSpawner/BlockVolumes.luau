--!strict

----------------------------------------------------------------------
-- BlockVolumes
----------------------------------------------------------------------
-- Reading the authored `BlockSpawnVolume` parts into the box lists a pool is
-- built from. Split out of BlockSpawnerService (a Script, which cannot be
-- required) so the boot scan and an arena opening at runtime read them the
-- same way, and so a test can run the scan.
--
-- The attributes read here are described in BlockSpawnerService.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local BlockSpawner = require(ReplicatedStorage.Shared.BlockSpawner)

local log = Logger.new("BlockSpawnerService")

local SPAWN_VOLUME_TAG = "BlockSpawnVolume"

local BlockVolumes = {}

BlockVolumes.TAG = SPAWN_VOLUME_TAG

-- Boxes grouped by the arena that owns them, keyed by arena id.
export type ArenaBoxes = { [string]: { BlockSpawner.BoxDef } }

-- Reads one optional attribute, requiring it to be `expected` type. A wrong
-- type is a mistake in the authored part, so it warns naming the part and
-- is ignored rather than being coerced into something surprising.
local function readAttribute(part: BasePart, attribute: string, expected: string): any?
	local value = part:GetAttribute(attribute)
	if value == nil then
		return nil
	end
	if typeof(value) ~= expected then
		log:warn(string.format(
			"%s: attribute %s must be a %s, got %s — ignoring it",
			part:GetFullName(), attribute, expected, typeof(value)
		))
		return nil
	end
	return value
end

-- The volume parts in the Workspace. A tagged part elsewhere (an arena
-- template in ServerStorage) is not part of the world and gets no pool.
function BlockVolumes.inWorkspace(): { BasePart }
	local parts: { BasePart } = {}
	for _, instance in ipairs(CollectionService:GetTagged(SPAWN_VOLUME_TAG)) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(workspace) then
			table.insert(parts, instance)
		end
	end
	return parts
end

-- The volume parts inside one arena's model.
function BlockVolumes.within(model: Instance): { BasePart }
	local parts: { BasePart } = {}
	for _, instance in ipairs(model:GetDescendants()) do
		if instance:IsA("BasePart") and CollectionService:HasTag(instance, SPAWN_VOLUME_TAG) then
			table.insert(parts, instance)
		end
	end
	return parts
end

-- Reads each part's position, size and attributes, once.
function BlockVolumes.byArena(parts: { BasePart }): ArenaBoxes
	local byArena: ArenaBoxes = {}

	for _, part in ipairs(parts) do
		local arenaId = Arena.idOf(part)
		local pos = part.Position
		local half = part.Size * 0.5

		log:info(string.format(
			"[%s] BlockSpawnVolume at (%.1f, %.1f, %.1f), size (%.1f, %.1f, %.1f)",
			arenaId, pos.X, pos.Y, pos.Z,
			part.Size.X, part.Size.Y, part.Size.Z
		))

		local boxes = byArena[arenaId]
		if not boxes then
			boxes = {}
			byArena[arenaId] = boxes
		end
		table.insert(boxes, {
			boxMin = pos - half,
			boxMax = pos + half,
			letterTable = readAttribute(part, BlockSpawner.LETTER_TABLE_ATTRIBUTE, "string"),
			colorOnly = readAttribute(part, BlockSpawner.COLOR_ONLY_ATTRIBUTE, "string"),
			quota = readAttribute(part, BlockSpawner.BLOCK_QUOTA_ATTRIBUTE, "number"),
			wordKit = readAttribute(part, BlockSpawner.WORD_KIT_ATTRIBUTE, "number"),
			kitGate = readAttribute(part, BlockSpawner.KIT_GATE_ATTRIBUTE, "string"),
			kitOpensGate = readAttribute(part, BlockSpawner.KIT_OPENS_GATE_ATTRIBUTE, "boolean"),
			popReach = readAttribute(part, BlockSpawner.POP_REACH_ATTRIBUTE, "number"),
			-- A kit is laid out along the part's own X axis, the one
			-- case where rotation counts; ordinary boxes stay the
			-- axis-aligned min/max above.
			cframe = part.CFrame,
			size = part.Size,
			label = part:GetFullName(),
		})
	end

	return byArena
end

-- Volumes are authoring geometry: invisible, and no raycast should hit one.
function BlockVolumes.hide(parts: { BasePart })
	for _, part in ipairs(parts) do
		part.Transparency = 1
		part.CanQuery = false
	end
end

return BlockVolumes
