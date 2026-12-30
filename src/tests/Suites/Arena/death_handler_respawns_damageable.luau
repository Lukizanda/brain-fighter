--!strict

----------------------------------------------------------------------
-- death_handler_respawns_damageable — a killed dummy comes back whole
----------------------------------------------------------------------
-- A stand-in tagged Damageable is killed through the real
-- `applyDamage.process`. DeathHandler must destroy the body after its
-- `respawnTime` and put exactly one fresh copy in the same parent, at the same
-- place, at full health and still tagged, so it can be killed again.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local DamageTypes = require(ReplicatedStorage.Shared.Health.DamageTypes)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local applyDamage = require(ServerScriptService.Server.Health.Scripts.HealthService.applyDamage)

local RIG_NAME = "DeathHandlerTestRig"
local TEMPLATE_FOLDER_NAME = "DamageableTemplates"
local MAX_HEALTH = 50
local RESPAWN_SEC = 0.5
local RESPAWN_TIMEOUT_SEC = 3
-- DeathHandler takes its template when the tag is announced (deferred).
local TEMPLATE_SETTLE_SEC = 0.2
-- Well clear of the arenas.
local RIG_POSITION = Vector3.new(60, 600, 0)
local POSITION_TOLERANCE_STUDS = 0.1

type Ctx = {
	dhContainer: Folder?,
	dhOriginal: Model?,
	dhProblem: string?,
}

local function check(container: Folder, original: Model): string?
	task.wait(TEMPLATE_SETTLE_SEC)
	local humanoid = original:FindFirstChildOfClass("Humanoid") :: Humanoid
	applyDamage.process({
		sourcePlayer = nil,
		targetHumanoid = humanoid,
		baseDamage = HealthConstants.INSTANT_KILL_DAMAGE,
		damageType = DamageTypes.DamageType.Spell,
		hitZone = DamageTypes.HitZone.Torso,
		timestamp = os.clock(),
		cause = RIG_NAME,
	})
	if humanoid.Health > 0 then
		return "the lethal hit did not kill the stand-in"
	end

	local deadline = os.clock() + RESPAWN_TIMEOUT_SEC
	while original.Parent ~= nil and os.clock() < deadline do
		task.wait()
	end
	if original.Parent ~= nil then
		return string.format("the body was still there %d s after the kill", RESPAWN_TIMEOUT_SEC)
	end

	local children = container:GetChildren()
	if #children ~= 1 then
		return string.format("%d model(s) in the body's parent after the respawn, expected 1", #children)
	end
	local copy = children[1] :: Model
	local copyHumanoid = copy:FindFirstChildOfClass("Humanoid")
	-- HealthService re-initialises every Damageable rig to its own max
	-- health when the tag is announced, so the copy's number is HealthService's
	-- to choose; what DeathHandler owes is a living copy at full health.
	if copy.Name ~= RIG_NAME or not copyHumanoid or copyHumanoid.Health <= 0
		or copyHumanoid.Health ~= copyHumanoid.MaxHealth then
		return string.format("%s came back with %s/%s health, expected %s alive and full",
			copy.Name, tostring(copyHumanoid and copyHumanoid.Health),
			tostring(copyHumanoid and copyHumanoid.MaxHealth), RIG_NAME)
	end
	if (copy:GetPivot().Position - RIG_POSITION).Magnitude > POSITION_TOLERANCE_STUDS then
		return "the copy is not where the body stood"
	end
	if not CollectionService:HasTag(copy, HealthConstants.DAMAGEABLE_TAG) then
		return "the copy lost its Damageable tag"
	end
	return nil
end

return {
	name = "death_handler_respawns_damageable",

	setup = function(ctx: Ctx)
		local container = Instance.new("Folder")
		container.Name = "DeathHandlerTest"
		container.Parent = workspace
		ctx.dhContainer = container

		local rig = Instance.new("Model")
		rig.Name = RIG_NAME
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Position = RIG_POSITION
		root.Parent = rig
		rig.PrimaryPart = root
		local humanoid = Instance.new("Humanoid")
		humanoid.RequiresNeck = false
		humanoid.MaxHealth = MAX_HEALTH
		humanoid.Health = MAX_HEALTH
		humanoid.Parent = rig
		rig:SetAttribute(HealthConstants.RESPAWN_TIME_ATTRIBUTE, RESPAWN_SEC)
		CollectionService:AddTag(rig, HealthConstants.DAMAGEABLE_TAG)
		rig.Parent = container
		ctx.dhOriginal = rig
	end,

	run = function(ctx: Ctx)
		ctx.dhProblem = check(ctx.dhContainer :: Folder, ctx.dhOriginal :: Model)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		return ctx.dhProblem == nil, ctx.dhProblem
	end,

	teardown = function(ctx: Ctx)
		if ctx.dhContainer then
			ctx.dhContainer:Destroy()
		end
		local templates = ServerStorage:FindFirstChild(TEMPLATE_FOLDER_NAME)
		local template = templates and templates:FindFirstChild(RIG_NAME)
		if template then
			template:Destroy()
		end
	end,
}
