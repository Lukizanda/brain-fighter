--!strict

----------------------------------------------------------------------
-- DeathHandler
----------------------------------------------------------------------
-- Kills a Damageable rig visibly and puts a fresh copy back after its respawn
-- time. Each rig has its own template, taken when its tag is announced, so two
-- rigs that share a name come back as themselves; the copy inherits the
-- template, and the template goes when its rig is destroyed for good.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local C = require(script.Parent.DeathHandlerConstants)

local log = Logger.new("DeathHandler")

local healthEvents = ServerScriptService.Server.Health.Events
local playerEliminatedEvent = healthEvents.PlayerEliminated

local function findOrCreateTemplateFolder(): Instance
	local existing = ServerStorage:FindFirstChild(C.TEMPLATE_FOLDER_NAME)
	if existing then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = C.TEMPLATE_FOLDER_NAME
	created.Parent = ServerStorage
	return created
end

local templateFolder = findOrCreateTemplateFolder()

-- Each live rig's untouched copy.
local templates: { [Model]: Model } = {}
-- Rigs whose death is being handled.
local dying: { [Model]: true } = {}

-- Ties `template` to `model`: it goes when the model does. A respawn takes it
-- out of the table first, so destroying the body leaves it standing.
local function assignTemplate(model: Model, template: Model)
	templates[model] = template
	model.Destroying:Once(function()
		local current = templates[model]
		if current then
			templates[model] = nil
			current:Destroy()
		end
	end)
end

local function ensureTemplate(model: Model)
	-- The copies carry the tag too, so they are announced like any rig.
	if templates[model] or model:IsDescendantOf(templateFolder) then
		return
	end
	local template = model:Clone()
	template.Parent = templateFolder
	assignTemplate(model, template)
	log:info(string.format("Created template for '%s'", model:GetFullName()))
end

local function spawnExplosionEffect(model: Model)
	local pivot = model:GetPivot()

	-- Visual-only explosion (no damage, no destruction)
	local explosion = Instance.new("Explosion")
	explosion.Position = pivot.Position
	explosion.BlastRadius = C.EXPLOSION_RADIUS
	explosion.BlastPressure = 0
	explosion.DestroyJointRadiusPercent = 0
	explosion.Parent = workspace
	Debris:AddItem(explosion, C.EXPLOSION_LIFETIME_SEC)

	-- Scatter debris fragments from the model's position
	for _ = 1, C.FRAGMENT_COUNT do
		local fragment = Instance.new("Part")
		fragment.Size = C.FRAGMENT_SIZE
		fragment.CFrame = pivot * CFrame.new(
			(math.random() - 0.5) * C.FRAGMENT_SCATTER_STUDS.X,
			math.random() * C.FRAGMENT_SCATTER_STUDS.Y,
			(math.random() - 0.5) * C.FRAGMENT_SCATTER_STUDS.Z
		)
		fragment.Color = Color3.fromRGB(
			math.random(C.FRAGMENT_COLOR_MIN, C.FRAGMENT_COLOR_MAX),
			math.random(C.FRAGMENT_COLOR_MIN, C.FRAGMENT_COLOR_MAX),
			math.random(C.FRAGMENT_COLOR_MIN, C.FRAGMENT_COLOR_MAX)
		)
		fragment.Material = Enum.Material.Concrete
		fragment.Anchored = false
		fragment.CanCollide = true
		fragment.Parent = workspace

		-- Fling outward
		local direction = (fragment.Position - pivot.Position).Unit
			+ Vector3.new(0, C.FRAGMENT_UPWARD_BIAS, 0)
		fragment:ApplyImpulse(direction * C.FRAGMENT_IMPULSE)

		Debris:AddItem(fragment, C.FRAGMENT_LIFETIME_SEC)
	end
end

local function handleDeath(sourcePlayer: Player?, targetHumanoid: Humanoid)
	local character = targetHumanoid:FindFirstAncestorOfClass("Model")
	if not character then
		return
	end

	if Players:GetPlayerFromCharacter(character) then
		return
	end

	if not CollectionService:HasTag(character, HealthConstants.DAMAGEABLE_TAG) then
		return
	end

	local targetName = character.Name
	local sourceName = sourcePlayer and sourcePlayer.Name or "Environment"
	local respawnTime = character:GetAttribute(HealthConstants.RESPAWN_TIME_ATTRIBUTE) or HealthConstants.NPC_RESPAWN_TIME

	if dying[character] then
		return
	end
	dying[character] = true

	log:info(string.format("%s eliminated %s (respawn in %ds)", sourceName, targetName, respawnTime))

	-- Remember where to respawn
	local spawnCFrame = character:GetPivot()
	local parentInstance = character.Parent

	-- Explosion effect then hide the model
	spawnExplosionEffect(character)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.Transparency = 1
			part.CanCollide = false
		end
	end

	if respawnTime <= 0 then
		-- No respawn — destroy after explosion finishes
		task.delay(C.FRAGMENT_LIFETIME_SEC, function()
			dying[character] = nil
			character:Destroy()
		end)
		return
	end

	task.delay(respawnTime, function()
		dying[character] = nil
		-- Taken before the body goes, which would take the template with it.
		local template = templates[character]
		templates[character] = nil
		character:Destroy()

		if not template then
			-- Something else destroyed the rig meanwhile (its arena closed), or
			-- it died before its tag was announced.
			log:warn(string.format("No template for '%s'; not respawned", targetName))
			return
		end

		local newModel = template:Clone()
		-- Before parenting, so the tag's announcement finds it assigned.
		assignTemplate(newModel, template)
		newModel:PivotTo(spawnCFrame)
		newModel.Parent = parentInstance
		log:info(string.format("%s respawned (fresh clone)", targetName))
	end)
end

local function initialize()
	-- Create templates for all existing Damageable objects
	for _, instance in CollectionService:GetTagged(HealthConstants.DAMAGEABLE_TAG) do
		if instance:IsA("Model") and not Players:GetPlayerFromCharacter(instance) then
			ensureTemplate(instance)
		end
	end

	CollectionService:GetInstanceAddedSignal(HealthConstants.DAMAGEABLE_TAG):Connect(function(instance)
		if instance:IsA("Model") and not Players:GetPlayerFromCharacter(instance) then
			ensureTemplate(instance)
		end
	end)

	playerEliminatedEvent.Event:Connect(handleDeath)
	log:info("Initialized")
end

initialize()
