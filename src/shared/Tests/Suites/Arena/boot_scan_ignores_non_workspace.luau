--!strict

----------------------------------------------------------------------
-- boot_scan_ignores_non_workspace — the block volume boot scan
----------------------------------------------------------------------
-- A tagged volume in ServerStorage (an arena template) gives no pool and adds
-- nothing to Default. The boot itself runs once, so this runs the scan function
-- BlockSpawnerService built its pools from and registered.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BlockPoolRegistry = require(ServerScriptService.Server.BlockSpawner.BlockPoolRegistry)
local BlockVolumes = require(ServerScriptService.Server.BlockSpawner.BlockVolumes)

local OWN_ARENA = "BootScanTest"
local VOLUME_SIZE = Vector3.new(10, 4, 10)

local function volume(arenaId: string?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.Size = VOLUME_SIZE
	if arenaId then
		part:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
	end
	CollectionService:AddTag(part, BlockVolumes.TAG)
	part.Parent = ServerStorage
	return part
end

local function scan()
	local boxes = BlockPoolRegistry.runBootScan()
	assert(boxes, "BlockSpawnerService registered no boot scan")
	return boxes
end

return {
	name = "boot_scan_ignores_non_workspace",

	setup = function(ctx: any)
		ctx.defaultBefore = #(scan()[Arena.DEFAULT_ID] or {})
		ctx.parts = { volume(nil), volume(OWN_ARENA) }
	end,

	verify = function(ctx: any): (boolean, string?)
		local after = scan()
		if after[OWN_ARENA] then
			return false, "a volume in ServerStorage got a box list of its own"
		end
		local defaultAfter = #(after[Arena.DEFAULT_ID] or {})
		if defaultAfter ~= ctx.defaultBefore then
			return false, string.format("Default went from %d to %d volumes", ctx.defaultBefore, defaultAfter)
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		for _, part in ctx.parts or {} do
			part:Destroy()
		end
	end,
}
