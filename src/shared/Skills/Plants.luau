--!strict

----------------------------------------------------------------------
-- Plants
----------------------------------------------------------------------
-- The turret plants standing in the world, for everything that may hit or
-- aim at one: shots, storms and walls on the server, and on a client the
-- drawn shots and tap to target. A plant's life is Skills/Pootunia's.
--
-- A plant is a Model with a Humanoid, an invisible HumanoidRootPart and the
-- tagged marker its look is drawn from. It carries none of
-- `SkillConstants.DAMAGEABLE_TAGS`, so nothing meets one by accident: not the
-- automatic target, not an NPC's senses. Whoever wants plants asks here, and
-- gets only those `TargetRules` allows: a duel rival's, or for a boss every one
-- in its arena. A boss never aims at a plant; the plant is cover from what a
-- wall stops (shots, the eye laser, bomb seekers), and wears by `BOSS_HIT`.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillTypes = require(ReplicatedStorage.Shared.Skills.SkillTypes)
local TargetRules = require(ReplicatedStorage.Shared.Skills.TargetRules)

local Plants = {}

-- Owner of every plant whose caster is no player: the duel bot.
Plants.NO_PLAYER_ID = 0

-- What one boss hit does to the plant that stops it, whatever it would have
-- done to a player: one point, as a wall pays. Its 25 health outlasts a full
-- eye laser burn (20 hits) and not a second.
Plants.BOSS_HIT = { kind = "damage", amount = 1 } :: SkillTypes.EffectSpec

-- Who `source` is, as a plant's OWNER_ID writes it.
function Plants.ownerIdOf(source: Instance): number
	local player = if source:IsA("Model") then Players:GetPlayerFromCharacter(source) else nil
	return if player then player.UserId else Plants.NO_PLAYER_ID
end

-- The part a plant is drawn from; nil when `model` is no plant.
function Plants.markerOf(model: Instance?): BasePart?
	local marker = model and model:FindFirstChild(C.MARKER_NAME)
	return if marker and marker:IsA("BasePart") and CollectionService:HasTag(marker, C.TAG) then marker else nil
end

-- May `source`, standing in `arenaId`, aim at or hit this plant?
function Plants.mayTarget(source: Instance, arenaId: string?, plant: Instance): boolean
	local marker = Plants.markerOf(plant)
	if not marker or not arenaId then
		return false
	end
	return TargetRules.mayTargetPlant(
		arenaId,
		Hittables.arenaOfSource(plant),
		marker:GetAttribute(C.Attribute.OWNER_ID) == Plants.ownerIdOf(source),
		Modes.isDuelArena(arenaId)
	)
end

function Plants.isBoss(source: Instance?): boolean
	return source ~= nil and CollectionService:HasTag(source, SkillConstants.BOSS_TAG)
end

-- Every living plant `source`'s attacks meet.
function Plants.hostileTo(source: Instance?): { Hittables.Hittable }
	local found: { Hittables.Hittable } = {}
	if not source then
		return found
	end
	local arenaId = Hittables.arenaOfSource(source)
	local isBoss = Plants.isBoss(source)
	for _, marker in CollectionService:GetTagged(C.TAG) do
		local model = marker.Parent
		if not model or not model:IsA("Model") or not model:IsDescendantOf(workspace) then
			continue
		end
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local root = CharacterRefs.rootOf(model)
		if not humanoid or not root or humanoid.Health <= 0 then
			continue
		end
		if TargetRules.plantBlocks(arenaId, Hittables.arenaOfSource(model), isBoss)
			or Plants.mayTarget(source, arenaId, model)
		then
			table.insert(found, { model = model, hum = humanoid, hrp = root, isPlant = true })
		end
	end
	return found
end

-- The first plant a straight attack of `source` meets on its way from `from`
-- along `delta`, and how many studs along. The server's hit and a client's
-- picture of it both ask this.
function Plants.inTheWay(source: Instance?, from: Vector3, delta: Vector3): (Hittables.Hittable?, number?)
	local nearest: Hittables.Hittable? = nil
	local nearestEntry: number? = nil
	for _, plant in Plants.hostileTo(source) do
		local entry = Hittables.drumEntry(plant.hrp.Position, plant.hrp.Size, from, delta)
		if entry and (nearestEntry == nil or entry < nearestEntry) then
			nearest, nearestEntry = plant, entry
		end
	end
	return nearest, nearestEntry
end

return Plants
