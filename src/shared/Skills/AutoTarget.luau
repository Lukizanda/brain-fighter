--!strict

----------------------------------------------------------------------
-- AutoTarget
----------------------------------------------------------------------
-- Which enemy an enemy-targeted spell locks. The client's cast path is the
-- caller; it lives here so a test can hand it stand-ins for other players.
--
-- Candidates: NPC-tagged models, Damageable-tagged models (the lobby's
-- TargetDummy), the Boss-system boss (tagged neither), and another player
-- only when they share the caster's arena and that arena's mode has
-- `allowsPvP`. So never in the hub, never a boss-fight teammate, never
-- across arenas.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local NPCConstants = require(ReplicatedStorage.Shared.NPC.NPCConstants)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local LineOfSight = require(ReplicatedStorage.Shared.Skills.LineOfSight)

-- The Boss-system boss is named this in workspace and is not tagged NPC.
local BOSS_MODEL_NAME = "Boss"

-- Another player, as the picker needs to know them.
export type Participant = {
	arenaId: string,
	character: Model?,
}

local AutoTarget = {}

local function allowsPvP(arenaId: string): boolean
	local mode = Modes.find(Arena.slotModeOf(arenaId))
	return mode ~= nil and mode.getConfig().allowsPvP == true
end

-- A living Model within SpellRegistry.AUTO_TARGET_RANGE_STUDS of
-- `character`, or nil. With `needsSight`, the nearest one the caster can
-- see; when none is visible, the nearest hidden one with `seen = false`, so
-- the caller can say "Blocked". Otherwise simply the nearest.
function AutoTarget.find(
	character: Model,
	arenaId: string,
	others: { Participant },
	needsSight: boolean
): (Model?, boolean)
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		return nil, false
	end
	local origin = (hrp :: BasePart).Position

	local candidates: { { model: Model, distance: number } } = {}
	local listed: { [Instance]: true } = {}

	local function consider(model: Instance)
		if listed[model] or not model:IsA("Model") or model == character then
			return
		end
		listed[model] = true
		-- Only what is in the world. On the server DeathHandler keeps tagged
		-- template copies in ServerStorage, and a character between lives
		-- has no parent.
		if not model:IsDescendantOf(workspace) then
			return
		end
		local h = model:FindFirstChildOfClass("Humanoid")
		if not h or h.Health <= 0 then
			return
		end
		local dist = (model:GetPivot().Position - origin).Magnitude
		if dist < SpellRegistry.AUTO_TARGET_RANGE_STUDS then
			table.insert(candidates, { model = model, distance = dist })
		end
	end

	for _, npc in CollectionService:GetTagged(NPCConstants.TAG_NPC) do
		consider(npc)
	end

	for _, damageable in CollectionService:GetTagged(HealthConstants.DAMAGEABLE_TAG) do
		consider(damageable)
	end

	local boss = workspace:FindFirstChild(BOSS_MODEL_NAME)
	if boss then
		consider(boss)
	end

	if allowsPvP(arenaId) then
		for _, other in others do
			local model = other.character
			if other.arenaId == arenaId and model then
				consider(model)
			end
		end
	end

	table.sort(candidates, function(a, b)
		return a.distance < b.distance
	end)
	local nearest = candidates[1]
	if not nearest then
		return nil, false
	end
	if not needsSight then
		return nearest.model, true
	end
	for _, candidate in candidates do
		if LineOfSight.canSee(character, candidate.model) then
			return candidate.model, true
		end
	end
	return nearest.model, false
end

return AutoTarget
