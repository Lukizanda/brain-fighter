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
local playerEliminatedEvent = healthEvents.PlayerEliminated :: BindableEvent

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
-- Each of those rigs' Destroying listener.
local templateConnections: { [Model]: RBXScriptConnection } = {}

-- A dead rig waiting to be cleared away: `finish` runs at `dueAt` (os.clock).
type Pending = { finish: () -> (), dueAt: number, thread: thread? }
-- Rigs whose death is being handled.
local dying: { [Model]: Pending } = {}

local connections: { RBXScriptConnection } = {}
local enabled = false
local destroyed = false

-- Unties a rig from its template and returns the template, still standing.
local function takeTemplate(model: Model): Model?
	local template = templates[model]
	templates[model] = nil
	local connection = templateConnections[model]
	if connection then
		connection:Disconnect()
		templateConnections[model] = nil
	end
	return template
end

-- Ties `template` to `model`: it goes when the model does. A respawn takes it
-- first, so destroying the body leaves it standing.
local function assignTemplate(model: Model, template: Model)
	templates[model] = template
	templateConnections[model] = model.Destroying:Once(function()
		local current = takeTemplate(model)
		if current then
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

local function schedule(pending: Pending)
	pending.thread = task.delay(math.max(0, pending.dueAt - os.clock()), pending.finish)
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
	local respawnAttribute = character:GetAttribute(HealthConstants.RESPAWN_TIME_ATTRIBUTE)
	local respawnTime = if type(respawnAttribute) == "number"
		then respawnAttribute
		else HealthConstants.NPC_RESPAWN_TIME

	if dying[character] then
		return
	end

	log:info(string.format("%s eliminated %s (respawn in %ds)", sourceName, targetName, respawnTime))

	-- Remember where to respawn
	local spawnCFrame = character:GetPivot()
	local parentInstance = character.Parent

	local function removeBody()
		dying[character] = nil
		character:Destroy()
	end

	local function respawn()
		dying[character] = nil
		-- Taken before the body goes, which would take the template with it.
		local template = takeTemplate(character)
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
	end

	-- With no respawn, the body still stays until the explosion has finished.
	local respawns = respawnTime > 0
	local pending: Pending = {
		finish = if respawns then respawn else removeBody,
		dueAt = os.clock() + (if respawns then respawnTime else C.FRAGMENT_LIFETIME_SEC),
		thread = nil,
	}
	dying[character] = pending

	-- Explosion effect then hide the model
	spawnExplosionEffect(character)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.Transparency = 1
			part.CanCollide = false
		end
	end

	schedule(pending)
end

local function onDamageableAdded(instance: Instance)
	if instance:IsA("Model") and not Players:GetPlayerFromCharacter(instance) then
		ensureTemplate(instance)
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local DeathHandler = {}

-- Reversible: no deaths handled, and a rig already dead stays gone until
-- enable(). Templates stay, each still going when its rig does.
function DeathHandler.disable()
	enabled = false
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for _, pending in dying do
		if pending.thread then
			task.cancel(pending.thread)
			pending.thread = nil
		end
	end
end

function DeathHandler.enable()
	if enabled or destroyed then
		return
	end
	enabled = true

	for _, instance in CollectionService:GetTagged(HealthConstants.DAMAGEABLE_TAG) do
		-- A body waiting to respawn is not something to copy.
		if not (instance:IsA("Model") and dying[instance]) then
			onDamageableAdded(instance)
		end
	end
	table.insert(connections,
		CollectionService:GetInstanceAddedSignal(HealthConstants.DAMAGEABLE_TAG):Connect(onDamageableAdded))
	table.insert(connections, playerEliminatedEvent.Event:Connect(handleDeath))

	-- Deaths a disable() interrupted.
	for _, pending in dying do
		schedule(pending)
	end
end

function DeathHandler.destroy()
	DeathHandler.disable()
	destroyed = true
	table.clear(dying)
	for _, connection in templateConnections do
		connection:Disconnect()
	end
	table.clear(templateConnections)
	for _, template in templates do
		template:Destroy()
	end
	table.clear(templates)
end

DeathHandler.enable()
game:BindToClose(DeathHandler.destroy)
log:info("Initialized")
