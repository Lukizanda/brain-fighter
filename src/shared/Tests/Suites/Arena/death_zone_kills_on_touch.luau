--!strict

----------------------------------------------------------------------
-- death_zone_kills_on_touch — a fall into a DeathZone part is one death
----------------------------------------------------------------------
-- A part is tagged DeathZone at run time and a stand-in is dropped into it.
-- The real DeathZoneService must kill it through Health: one
-- `PlayerEliminated`, with the DeathZone cause and no source player. A second
-- stand-in dropped beside the zone is the control and must live.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local DamageTypes = require(ReplicatedStorage.Shared.Health.DamageTypes)

local playerEliminatedEvent = ServerScriptService.Server.Health.Events.PlayerEliminated :: BindableEvent

local ZONE_TAG = "DeathZone"
-- Well clear of the arenas and their own zones.
local ZONE_POSITION = Vector3.new(-120, 600, 0)
local ZONE_SIZE = Vector3.new(20, 6, 20)
local DROP_HEIGHT_STUDS = 12
local CONTROL_OFFSET = Vector3.new(40, 0, 0)
local FALL_TIMEOUT_SEC = 5
-- For a second, wrong elimination to arrive.
local SETTLE_SEC = 0.3

type Ctx = {
	dzContainer: Folder?,
	dzConnection: RBXScriptConnection?,
	dzProblem: string?,
}

local function drop(container: Folder, position: Vector3): Humanoid
	local rig = Instance.new("Model")
	rig.Name = "DeathZoneTestRig"
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Position = position
	root.Parent = rig
	rig.PrimaryPart = root
	local humanoid = Instance.new("Humanoid")
	humanoid.RequiresNeck = false
	humanoid.Parent = rig
	rig.Parent = container
	-- The server simulates the fall, wherever the harness player stands.
	root:SetNetworkOwner(nil)
	return humanoid
end

local function check(ctx: Ctx, container: Folder): string?
	local zone = Instance.new("Part")
	zone.Name = "DeathZoneTestZone"
	zone.Anchored = true
	zone.CanCollide = false
	zone.Transparency = 1
	zone.Size = ZONE_SIZE
	zone.Position = ZONE_POSITION
	CollectionService:AddTag(zone, ZONE_TAG)
	zone.Parent = container
	-- DeathZoneService starts watching when the tag is announced (deferred).
	task.wait()

	local start = ZONE_POSITION + Vector3.new(0, DROP_HEIGHT_STUDS, 0)
	local victim = drop(container, start)
	local eliminations = 0
	local cause: string? = nil
	local source: Player? = nil
	ctx.dzConnection = playerEliminatedEvent.Event:Connect(function(sourcePlayer: Player?, target: Humanoid, result: any)
		if target == victim then
			eliminations += 1
			cause = result.cause
			source = sourcePlayer
		end
	end)
	local control = drop(container, start + CONTROL_OFFSET)

	local deadline = os.clock() + FALL_TIMEOUT_SEC
	while victim.Health > 0 and os.clock() < deadline do
		task.wait()
	end
	if victim.Health > 0 then
		return string.format("the stand-in was alive %d s after it was dropped into the zone", FALL_TIMEOUT_SEC)
	end
	local controlHealth = control.Health
	task.wait(SETTLE_SEC)
	if eliminations ~= 1 then
		return string.format("PlayerEliminated fired %d time(s) for one fall, expected 1", eliminations)
	end
	if cause ~= DamageTypes.Cause.DeathZone or source ~= nil then
		return string.format("the death was reported as cause=%s, source=%s", tostring(cause), tostring(source))
	end
	if controlHealth <= 0 then
		return "the stand-in dropped beside the zone died too"
	end
	return nil
end

return {
	name = "death_zone_kills_on_touch",

	setup = function(ctx: Ctx)
		local container = Instance.new("Folder")
		container.Name = "DeathZoneTest"
		container.Parent = workspace
		ctx.dzContainer = container
	end,

	run = function(ctx: Ctx)
		ctx.dzProblem = check(ctx, ctx.dzContainer :: Folder)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		return ctx.dzProblem == nil, ctx.dzProblem
	end,

	teardown = function(ctx: Ctx)
		if ctx.dzConnection then
			ctx.dzConnection:Disconnect()
		end
		if ctx.dzContainer then
			ctx.dzContainer:Destroy()
		end
	end,
}
