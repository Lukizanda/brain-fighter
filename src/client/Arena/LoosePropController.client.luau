--!strict

----------------------------------------------------------------------
-- LoosePropController
----------------------------------------------------------------------
-- What kicks and blows the level's loose props about on this client
-- (LooseProps does the moving):
--
--   bodies     every rig in the player's arena, the boss and the bot too
--   blasts     the world effects the server announces (WorldVfxEvent), the
--              same message the drawing comes from
--   Blizzard   its marker, while the wind blows
--   Pootunia   each bomb's marker, when it lands
--
-- A new spell that sends a shockwave pushes props by itself. One with only an
-- effect needs a row in LoosePropConstants.EFFECTS.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local PootuniaConstants = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local StormConstants = require(ReplicatedStorage.Shared.Skills.StormConstants)

local C = require(script.Parent.LoosePropConstants)
local LooseProps = require(script.Parent.LooseProps)

local log = Logger.new("LooseProps")

local localPlayer = Players.LocalPlayer
local worldVfxEvent = ReplicatedStorage.Shared.Vfx.Remotes:WaitForChild("WorldVfxEvent") :: RemoteEvent

local connections: { RBXScriptConnection } = {}
local sinceGust = 0

local function onEffect(effectId: any, position: Vector3)
	local push = C.EFFECTS[effectId]
	if push then
		LooseProps.blast(position, push.radius, push.speed)
	end
end

-- `drawnLocallyBy` does not matter here: a caster who drew the effect early
-- has still not pushed anything.
local function onWorldVfx(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	if payload.kind == "shockwave" then
		if typeof(payload.center) == "Vector3" and typeof(payload.radius) == "number" and payload.radius > 0 then
			LooseProps.blast(payload.center, payload.radius, C.SHOCKWAVE_SPEED)
		end
	elseif payload.kind == "point" then
		if typeof(payload.position) == "Vector3" then
			onEffect(payload.effectId, payload.position)
		end
	elseif payload.kind == "attached" then
		local target = payload.target
		if typeof(target) == "Instance" and target:IsA("BasePart") then
			onEffect(payload.effectId, target.Position)
		end
	end
end

local function onBomb(marker: Instance)
	local landsAt = marker:GetAttribute(PootuniaConstants.BombAttribute.LANDS_AT)
	local radius = marker:GetAttribute(PootuniaConstants.BombAttribute.RADIUS)
	if not marker:IsA("BasePart") or type(landsAt) ~= "number" or type(radius) ~= "number" then
		return
	end
	local wait = landsAt - workspace:GetServerTimeNow()
	-- One met after it landed has nothing left to push.
	if wait <= 0 then
		return
	end
	task.delay(wait, function()
		if marker:IsDescendantOf(workspace) then
			LooseProps.blast(marker.Position, radius, C.BOMB_SPEED)
		end
	end)
end

local function blowStorms()
	local now = workspace:GetServerTimeNow()
	for _, marker in CollectionService:GetTagged(StormConstants.TAG) do
		local radius = marker:GetAttribute(StormConstants.Attribute.RADIUS)
		local armsAt = marker:GetAttribute(StormConstants.Attribute.ARMS_AT)
		local endsAt = marker:GetAttribute(StormConstants.Attribute.ENDS_AT)
		if
			marker:IsA("BasePart")
			and marker:IsDescendantOf(workspace)
			and type(radius) == "number"
			and type(armsAt) == "number"
			and type(endsAt) == "number"
			and now >= armsAt
			and now < endsAt
		then
			LooseProps.gust(marker.Position, radius)
		end
	end
end

local function onHeartbeat(dt: number)
	for _, rig in Hittables.collect(Players:GetPlayers(), Arena.idOf(localPlayer)) do
		local root = rig.hrp
		local feet = root.Position - Vector3.yAxis * (root.Size.Y / 2 + rig.hum.HipHeight)
		LooseProps.walkInto(feet, math.max(root.Size.X, root.Size.Z) / 2, root.AssemblyLinearVelocity)
	end
	sinceGust += dt
	if sinceGust >= C.GUST_EVERY_SEC then
		sinceGust = 0
		blowStorms()
	end
	LooseProps.step(dt)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local function enable()
	if #connections > 0 then
		return
	end
	connections = {
		CollectionService:GetInstanceAddedSignal(C.TAG):Connect(LooseProps.add),
		CollectionService:GetInstanceRemovedSignal(C.TAG):Connect(LooseProps.remove),
		CollectionService:GetInstanceAddedSignal(PootuniaConstants.BOMB_TAG):Connect(onBomb),
		worldVfxEvent.OnClientEvent:Connect(onWorldVfx),
		RunService.Heartbeat:Connect(onHeartbeat),
	}
	LooseProps.start()
end

-- Reversible. Every prop goes back to its place.
local function disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	LooseProps.clear()
end

enable()
script.Destroying:Connect(disable)

log:info("ready")
