--!strict

----------------------------------------------------------------------
-- plantFixture
----------------------------------------------------------------------
-- Lanes for the Pootunia suites: each an arena of its own with a floor, a
-- caster and a rival, all bare rigs that cast through the real pipeline.
--
-- Two rigs have the same plant owner id, the one for "no player", so while a
-- stage is open `Plants.ownerIdOf` tells the stage's rigs apart.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local DamageBasis = require(ReplicatedStorage.Shared.Health.DamageBasis)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local Plants = require(ReplicatedStorage.Shared.Skills.Plants)
local Pootunia = require(ReplicatedStorage.Shared.Skills.Pootunia)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local CastPipeline = require(ServerScriptService.Server.SpellCast.CastPipeline)
local EnergyLedger = require(ServerScriptService.Server.Economy.EnergyLedger)

local ACTOR_ATTRIBUTE = "PlantTestActor"
local FIRST_ACTOR_ID = -2000100
local FLOOR_SIZE = Vector3.new(70, 1, 130)
local FULL_HEALTH = 100

local fixture = {}

fixture.LANE_STUDS = 80
-- From the caster, straight ahead of the plant's line.
fixture.RIVAL_OFFSET = Vector3.new(0, 0, 30)
fixture.ROOT_HEIGHT = 3
fixture.SETTLE_SEC = 0.2

export type Rig = { model: Model, humanoid: Humanoid, root: BasePart, actorId: number }
export type Lane = { name: string, arenaId: string, at: Vector3, caster: Rig, rival: Rig }

local Stage = {}
Stage.__index = Stage

type StageData = {
	origin: Vector3,
	made: { Instance },
	actors: { number },
	lanes: { [string]: Lane },
	laneCount: number,
	realOwnerIdOf: any,
}
export type Stage = typeof(setmetatable({} :: StageData, Stage))

function fixture.open(origin: Vector3): Stage
	local real = Plants.ownerIdOf;
	(Plants :: any).ownerIdOf = function(source: Instance): number
		local actorId = source:GetAttribute(ACTOR_ATTRIBUTE)
		return if type(actorId) == "number" then actorId else real(source)
	end
	return setmetatable({
		origin = origin,
		made = {},
		actors = {},
		lanes = {},
		laneCount = 0,
		realOwnerIdOf = real,
	}, Stage)
end

function Stage.keep(self: Stage, instance: Instance)
	instance.Parent = workspace
	table.insert(self.made, instance)
end

function Stage.block(self: Stage, size: Vector3, at: Vector3): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.Size = size
	part.Position = at
	self:keep(part)
	return part
end

function Stage.rig(self: Stage, at: Vector3, arenaId: string, tags: { string }): Rig
	local model = Instance.new("Model")
	model.Name = "PlantTestRig"
	model:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
	local actorId = FIRST_ACTOR_ID - #self.actors
	table.insert(self.actors, actorId)
	model:SetAttribute(ACTOR_ATTRIBUTE, actorId)
	local humanoid = Instance.new("Humanoid")
	humanoid.Parent = model
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.CanCollide = false
	root.Position = at
	root.Parent = model
	model.PrimaryPart = root
	model:SetAttribute(HealthConstants.MAX_HEALTH_ATTRIBUTE, FULL_HEALTH)
	DamageBasis.set(model, FULL_HEALTH)
	for _, tag in tags do
		CollectionService:AddTag(model, tag)
	end
	self:keep(model)
	return { model = model, humanoid = humanoid, root = root, actorId = actorId }
end

-- `mode` is a mode key; the rival also gets `rivalTag`.
function Stage.lane(self: Stage, name: string, mode: string, rivalTag: string?): Lane
	local arenaId = "Plant_" .. name
	local slot = Instance.new("Model")
	slot:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
	slot:SetAttribute(Arena.MODE_ATTRIBUTE, mode)
	CollectionService:AddTag(slot, Arena.SLOT_TAG)
	self:keep(slot)
	local at = self.origin + Vector3.new(self.laneCount * fixture.LANE_STUDS, 0, 0)
	self.laneCount += 1
	self:block(FLOOR_SIZE, at - Vector3.new(0, fixture.ROOT_HEIGHT + FLOOR_SIZE.Y / 2, 0))
	local rivalTags = { HealthConstants.DAMAGEABLE_TAG }
	if rivalTag then
		table.insert(rivalTags, rivalTag)
	end
	local lane: Lane = {
		name = name,
		arenaId = arenaId,
		at = at,
		caster = self:rig(at, arenaId, { HealthConstants.DAMAGEABLE_TAG }),
		rival = self:rig(at + fixture.RIVAL_OFFSET, arenaId, rivalTags),
	}
	self.lanes[name] = lane
	return lane
end

-- A real cast by this rig, given exactly what the spell costs.
function Stage.cast(_self: Stage, by: Rig, color: string, tier: number, target: Model?): (boolean, string?)
	EnergyLedger.devSetCeiling(by.actorId, color, SpellRegistry.getSpell(color :: any, tier).cost)
	local ok, reason = CastPipeline.cast(by.actorId, by.model, color, tier, target, nil)
	return ok, reason
end

function Stage.energyOf(_self: Stage, by: Rig, color: string): number
	return EnergyLedger.snapshot(by.actorId).ceiling[color] or 0
end

-- The caster's Pootunia, planted now.
function Stage.plant(self: Stage, by: Rig): Model
	local ok, reason = self:cast(by, "green", 3, nil)
	assert(ok, "Pootunia refused: " .. tostring(reason))
	local plant = Pootunia.plantOf(by.model)
	assert(plant, "no plant stands")
	return plant
end

function Stage.close(self: Stage)
	for _, lane in self.lanes do
		Pootunia.endArena(lane.arenaId)
	end
	for _, instance in self.made do
		instance:Destroy()
	end
	for _, actorId in self.actors do
		EnergyLedger.forget(actorId)
		CastPipeline.forget(actorId)
	end
	(Plants :: any).ownerIdOf = self.realOwnerIdOf
end

return fixture
