--!strict

----------------------------------------------------------------------
-- stored_template_is_not_hittable — only rigs in the world can be hit
----------------------------------------------------------------------
-- DeathHandler clones every Damageable into ServerStorage, tag and
-- position included. A tag scan returns that copy, so neither the hit list
-- (`Hittables`) nor the picker (`AutoTarget`) may take it.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage     = game:GetService("ServerStorage")

local Arena           = require(ReplicatedStorage.Shared.GameMode.Arena)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local Hittables       = require(ReplicatedStorage.Shared.Skills.Hittables)
local AutoTarget      = require(ReplicatedStorage.Shared.Skills.AutoTarget)

local RIG_NAME = "StoredCopyProbe"
local TEMPLATE_FOLDER = "DamageableTemplates"
-- Its own arena id, so the frame cache holds nothing from another caller.
local ARENA = "StoredCopyArena"
local ORIGIN = Vector3.new(0, 1200, 0)
local TARGET_OFFSET = Vector3.new(0, 0, 20)
local SETTLE_SEC = 0.15

type Ctx = {
	made: { Instance },
	live: Model?,
	template: Instance?,
	withLive: { Model },
	afterLive: { Model },
	picked: Model?,
}

local function makeRig(ctx: Ctx, name: string, at: Vector3): Model
	local model = Instance.new("Model")
	model.Name = name
	Instance.new("Humanoid").Parent = model
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.CanCollide = false
	root.Position = at
	root.Parent = model
	model.PrimaryPart = root
	model:SetAttribute(Arena.ID_ATTRIBUTE, ARENA)
	model.Parent = workspace
	table.insert(ctx.made, model)
	return model
end

local function collected(): { Model }
	local models = {}
	for _, hittable in Hittables.collect({}, ARENA) do
		table.insert(models, hittable.model)
	end
	return models
end

return {
	name = "stored_template_is_not_hittable",

	setup = function(ctx: Ctx)
		ctx.made = {}
		ctx.withLive = {}
		ctx.afterLive = {}
	end,

	run = function(ctx: Ctx)
		local caster = makeRig(ctx, "StoredCopyCaster", ORIGIN)
		local live = makeRig(ctx, RIG_NAME, ORIGIN + TARGET_OFFSET)
		ctx.live = live
		CollectionService:AddTag(live, HealthConstants.DAMAGEABLE_TAG)
		task.wait(SETTLE_SEC)

		local folder = ServerStorage:FindFirstChild(TEMPLATE_FOLDER)
		ctx.template = folder and folder:FindFirstChild(RIG_NAME)
		ctx.withLive = collected()

		live.Parent = nil
		task.wait(SETTLE_SEC)
		ctx.afterLive = collected()
		ctx.picked = (AutoTarget.find(caster, ARENA, {}, false))
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		local template = ctx.template
		if not template or not CollectionService:HasTag(template, HealthConstants.DAMAGEABLE_TAG) then
			return false, "no tagged stored copy was made; the case under test did not happen"
		end
		if #ctx.withLive ~= 1 or ctx.withLive[1] ~= ctx.live then
			return false, string.format("hit list holds %d rigs, expected only the live one", #ctx.withLive)
		end
		if #ctx.afterLive ~= 0 then
			return false, "a stored copy can be hit: " .. ctx.afterLive[1]:GetFullName()
		end
		if ctx.picked then
			return false, "a stored copy can be picked: " .. ctx.picked:GetFullName()
		end
		return true, "stored copy neither hit nor picked"
	end,

	teardown = function(ctx: Ctx)
		if ctx.template then
			ctx.template:Destroy()
		end
		if ctx.live then
			ctx.live:Destroy()
		end
		for _, instance in ctx.made or {} do
			instance:Destroy()
		end
	end,
}
