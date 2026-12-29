--!strict

----------------------------------------------------------------------
-- BossLocator
----------------------------------------------------------------------
-- Where an arena's boss is, for code outside the Boss domain that must not
-- reach into BossService (SpawnManager keeps respawns out of its sight).
-- Pure lookups: reads the workspace, writes nothing.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)

local BossLocator = {}

-- The authored Part a boss spawns at. One per arena, carrying that
-- arena's ArenaId attribute (absent = Default, per Arena.idOf).
BossLocator.POINT_NAME = "BossPoint"

function BossLocator.pointFor(arenaId: string): BasePart?
	for _, inst in workspace:GetDescendants() do
		if inst.Name == BossLocator.POINT_NAME and inst:IsA("BasePart") and Arena.idOf(inst) == arenaId then
			return inst
		end
	end
	return nil
end

-- The arena's boss while it is in the workspace and alive.
function BossLocator.livingBossFor(arenaId: string): Model?
	for _, inst in CollectionService:GetTagged(SkillConstants.BOSS_TAG) do
		if inst:IsA("Model") and inst:IsDescendantOf(workspace) and Arena.idOf(inst) == arenaId then
			local humanoid = inst:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				return inst
			end
		end
	end
	return nil
end

return BossLocator
