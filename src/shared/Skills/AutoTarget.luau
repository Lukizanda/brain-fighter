--!strict

----------------------------------------------------------------------
-- AutoTarget
----------------------------------------------------------------------
-- Which enemy an enemy-targeted spell locks. The client's cast path is the
-- caller; it lives here so a test can hand it stand-ins for other players.
--
-- Candidates: every model carrying a `SkillConstants.DAMAGEABLE_TAGS` tag
-- (NPCs, the lobby's TargetDummy, bosses) and every other player, each kept
-- only if `TargetRules` allows it: same arena, and for a player an arena whose
-- mode has `allowsPvP`. So never a player in the hub, never a boss-fight
-- teammate, never anything across arenas.
--
-- A turret plant is never a candidate. It is aimed at only when the player
-- chose it with a tap, and then the choice stands: a plant out of sight is
-- reported as hidden, never swapped for somebody else.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local LineOfSight = require(ReplicatedStorage.Shared.Skills.LineOfSight)
local Plants = require(ReplicatedStorage.Shared.Skills.Plants)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local TargetRules = require(ReplicatedStorage.Shared.Skills.TargetRules)

-- Another player, as the picker needs to know them.
export type Participant = {
	arenaId: string,
	character: Model?,
}

local AutoTarget = {}

-- A living Model within SpellRegistry.AUTO_TARGET_RANGE_STUDS of
-- `character`, or nil. With `needsSight`, the nearest one the caster can
-- see; when none is visible, the nearest hidden one with `seen = false`, so
-- the caller can say "Blocked". Otherwise simply the nearest.
--
-- `chosen` is a plant the player tapped. While it stands and may be aimed at
-- nobody else is the answer: seen, hidden, or nil when it is out of range.
function AutoTarget.find(
	character: Model,
	arenaId: string,
	others: { Participant },
	needsSight: boolean,
	chosen: Model?
): (Model?, boolean)
	local hrp = CharacterRefs.rootOf(character)
	if not hrp then
		return nil, false
	end
	local origin = hrp.Position

	if chosen and CharacterRefs.isAlive(chosen) and Plants.mayTarget(character, arenaId, chosen) then
		if (chosen:GetPivot().Position - origin).Magnitude >= SpellRegistry.AUTO_TARGET_RANGE_STUDS then
			return nil, false
		end
		return chosen, not needsSight or LineOfSight.canSee(character, chosen)
	end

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

	local pvp = Modes.allowsPvP(arenaId)
	for _, tag in SkillConstants.DAMAGEABLE_TAGS do
		for _, rig in CollectionService:GetTagged(tag) do
			if TargetRules.mayTarget(arenaId, Hittables.arenaOfSource(rig), false, pvp) then
				consider(rig)
			end
		end
	end

	for _, other in others do
		local model = other.character
		if model and TargetRules.mayTarget(arenaId, other.arenaId, true, pvp) then
			consider(model)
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
