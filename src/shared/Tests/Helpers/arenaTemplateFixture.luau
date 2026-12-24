--!strict

----------------------------------------------------------------------
-- arenaTemplateFixture
----------------------------------------------------------------------
-- A small arena template built in code (no scene dependency), parked in
-- ServerStorage like the real ones, for the arena instancer tests: a floor, a
-- duel pad, a return portal and one quota spawn volume, every tagged part
-- carrying the template's sentinel ArenaId.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Lobby = require(ReplicatedStorage.Shared.Lobby)

local TEMPLATE_NAME = "InstancerFixture"
local SENTINEL = "Template:" .. TEMPLATE_NAME
local MODE_KEY = "PvPDuel"
local VOLUME_TAG = "BlockSpawnVolume"
local QUOTA_ATTRIBUTE = "BlockQuota"
local QUOTA = 5

local FLOOR_SIZE = Vector3.new(60, 1, 60)
local PAD_SIZE = Vector3.new(6, 1, 6)
local VOLUME_SIZE = Vector3.new(20, 6, 20)
local PAD_OFFSET = Vector3.new(0, 1, 0)
local PORTAL_OFFSET = Vector3.new(-25, 3, 0)
local VOLUME_OFFSET = Vector3.new(15, 6, 0)

local function part(model: Model, name: string, size: Vector3, position: Vector3, tag: string?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = tag == nil or name == "Pad"
	p.Size = size
	p.Position = position
	if tag then
		p:SetAttribute(Arena.ID_ATTRIBUTE, SENTINEL)
		CollectionService:AddTag(p, tag)
	end
	p.Parent = model
	return p
end

local fixture = {}

fixture.NAME = TEMPLATE_NAME
fixture.SENTINEL = SENTINEL
fixture.MODE_KEY = MODE_KEY
fixture.QUOTA = QUOTA
fixture.VOLUME_TAG = VOLUME_TAG
fixture.QUOTA_ATTRIBUTE = QUOTA_ATTRIBUTE

-- The caller destroys it.
function fixture.build(): Model
	local model = Instance.new("Model")
	model.Name = TEMPLATE_NAME
	model:SetAttribute(Arena.ID_ATTRIBUTE, SENTINEL)
	model:SetAttribute(Arena.MODE_ATTRIBUTE, MODE_KEY)
	CollectionService:AddTag(model, Arena.SLOT_TAG)

	part(model, "Floor", FLOOR_SIZE, Vector3.zero, nil)
	part(model, "Pad", PAD_SIZE, PAD_OFFSET, Arena.SpawnTags.PvPArena)
	local portal = part(model, "ReturnPad", PAD_SIZE, PORTAL_OFFSET, Lobby.PORTAL_TAG)
	portal:SetAttribute(Lobby.Attributes.TargetArenaId, Arena.LOBBY_ID)
	local volume = part(model, "Letters", VOLUME_SIZE, VOLUME_OFFSET, VOLUME_TAG)
	volume:SetAttribute(QUOTA_ATTRIBUTE, QUOTA)

	-- The pivot is what lands on the grid cell.
	model.WorldPivot = CFrame.new()
	model.Parent = ServerStorage
	return model
end

return fixture
