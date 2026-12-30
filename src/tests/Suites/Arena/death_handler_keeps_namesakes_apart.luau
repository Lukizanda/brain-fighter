--!strict

----------------------------------------------------------------------
-- death_handler_keeps_namesakes_apart — a template per rig, not per name
----------------------------------------------------------------------
-- Two Damageable rigs share a name and differ in size. The second is killed
-- twice: each copy must have its own size and not the first one's. Once both are
-- destroyed no template of theirs is left in ServerStorage.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local DamageTypes = require(ReplicatedStorage.Shared.Health.DamageTypes)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local DeathHandlerConstants = require(ServerScriptService.Server.Health.Scripts.DeathHandlerConstants)
local applyDamage = require(ServerScriptService.Server.Health.Scripts.HealthService.applyDamage)

local RIG_NAME = "NamesakeTestRig"
local RESPAWN_SEC = 0.3
local RESPAWN_TIMEOUT_SEC = 3
-- DeathHandler works off deferred signals.
local SETTLE_SEC = 0.2
local KILLS = 2
-- Well clear of the arenas, and of each other.
local FIRST_POSITION = Vector3.new(60, 700, 0)
local SECOND_POSITION = Vector3.new(90, 700, 0)
local FIRST_SIZE = Vector3.new(2, 2, 1)
local SECOND_SIZE = Vector3.new(4, 6, 2)
local SIZE_TOLERANCE_STUDS = 0.01

type Ctx = { nsFirst: Folder?, nsSecond: Folder?, nsProblem: string? }

local function makeRig(position: Vector3, size: Vector3): Folder
	local container = Instance.new("Folder")
	container.Name = "NamesakeTest"
	container.Parent = workspace

	local rig = Instance.new("Model")
	rig.Name = RIG_NAME
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Size = size
	root.Position = position
	root.Parent = rig
	rig.PrimaryPart = root
	local humanoid = Instance.new("Humanoid")
	humanoid.RequiresNeck = false
	humanoid.Parent = rig
	rig:SetAttribute(HealthConstants.RESPAWN_TIME_ATTRIBUTE, RESPAWN_SEC)
	CollectionService:AddTag(rig, HealthConstants.DAMAGEABLE_TAG)
	rig.Parent = container
	return container
end

local function killAndAwaitCopy(container: Folder): string?
	local rig = container:FindFirstChild(RIG_NAME) :: Model?
	local humanoid = rig and rig:FindFirstChildOfClass("Humanoid")
	if not rig or not humanoid then
		return "no rig to kill"
	end
	applyDamage.process({
		sourcePlayer = nil,
		targetHumanoid = humanoid,
		baseDamage = HealthConstants.INSTANT_KILL_DAMAGE,
		damageType = DamageTypes.DamageType.Spell,
		hitZone = DamageTypes.HitZone.Torso,
		timestamp = os.clock(),
		cause = RIG_NAME,
	})

	local deadline = os.clock() + RESPAWN_TIMEOUT_SEC
	while rig.Parent ~= nil and os.clock() < deadline do
		task.wait()
	end
	local copy = container:FindFirstChild(RIG_NAME)
	if not copy or copy == rig then
		return "the rig did not come back"
	end
	local root = copy:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or (root.Size - SECOND_SIZE).Magnitude > SIZE_TOLERANCE_STUDS then
		return string.format("the copy is %s in size, expected %s", tostring(root and root.Size), tostring(SECOND_SIZE))
	end
	return nil
end

local function run(ctx: Ctx): string?
	task.wait(SETTLE_SEC)
	for kill = 1, KILLS do
		local problem = killAndAwaitCopy(ctx.nsSecond :: Folder)
		if problem then
			return string.format("kill %d: %s", kill, problem)
		end
		task.wait(SETTLE_SEC)
	end

	for _, container in { ctx.nsFirst :: Folder, ctx.nsSecond :: Folder } do
		container:Destroy()
	end
	task.wait(SETTLE_SEC)
	local templates = ServerStorage:FindFirstChild(DeathHandlerConstants.TEMPLATE_FOLDER_NAME)
	if templates and templates:FindFirstChild(RIG_NAME) then
		return "a template outlived its rig"
	end
	return nil
end

return {
	name = "death_handler_keeps_namesakes_apart",

	setup = function(ctx: Ctx)
		ctx.nsFirst = makeRig(FIRST_POSITION, FIRST_SIZE)
		ctx.nsSecond = makeRig(SECOND_POSITION, SECOND_SIZE)
	end,

	run = function(ctx: Ctx)
		ctx.nsProblem = run(ctx)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		return ctx.nsProblem == nil, ctx.nsProblem
	end,

	teardown = function(ctx: Ctx)
		for _, container in { ctx.nsFirst, ctx.nsSecond } do
			if container then
				container:Destroy()
			end
		end
	end,
}
