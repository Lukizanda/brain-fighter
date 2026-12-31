--!strict

----------------------------------------------------------------------
-- PootuniaVfxController
----------------------------------------------------------------------
-- Draws every Pootunia in the world, and every bomb they have in the air,
-- while its marker part is there, and its farewell after. The contract is at the top of PootuniaVfx.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)

local PootuniaBombVfx = require(script.Parent.PootuniaBombVfx)
local PootuniaVfx = require(script.Parent.PootuniaVfx)

local log = Logger.new("PootuniaVfx")

local localPlayer = Players.LocalPlayer

type Drawing = {
	step: (now: number, dt: number) -> boolean,
	leave: (now: number) -> (),
	destroy: () -> (),
}

local byMarker: { [Instance]: Drawing } = {}
-- Every drawing still on screen, its marker there or not.
local live: { [Drawing]: true } = {}
local stepping: RBXScriptConnection? = nil

-- Someone else's plant or bomb where players fight each other. In a boss fight every
-- plant is a friend's.
local function isRivals(marker: Instance, ownerAttribute: string): boolean
	if marker:GetAttribute(ownerAttribute) == localPlayer.UserId then
		return false
	end
	local arenaId = localPlayer:GetAttribute(Arena.ID_ATTRIBUTE)
	return type(arenaId) == "string" and Modes.allowsPvP(arenaId)
end

local function stepAll(dt: number)
	local now = workspace:GetServerTimeNow()
	for drawing in live do
		if not drawing.step(now, dt) then
			live[drawing] = nil
			drawing.destroy()
		end
	end
	if stepping and next(live) == nil then
		stepping:Disconnect()
		stepping = nil
	end
end

local function onAdded(marker: Instance, draw: (marker: BasePart, isRival: boolean) -> Drawing?, ownerAttribute: string)
	if byMarker[marker] or not marker:IsA("BasePart") or not marker:IsDescendantOf(workspace) then
		return
	end
	local drawing = draw(marker, isRivals(marker, ownerAttribute))
	if not drawing then
		log:warn(marker.Name .. ": attributes missing or out of date, not drawn")
		return
	end
	byMarker[marker] = drawing
	live[drawing] = true
	drawing.step(workspace:GetServerTimeNow(), 0)
	if not stepping then
		stepping = RunService.RenderStepped:Connect(stepAll)
	end
end

local function onRemoved(marker: Instance)
	local drawing = byMarker[marker]
	if not drawing then
		return
	end
	byMarker[marker] = nil
	drawing.leave(workspace:GetServerTimeNow())
end

local function watch(tag: string, draw: (marker: BasePart, isRival: boolean) -> Drawing?, ownerAttribute: string)
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(marker)
		onAdded(marker, draw, ownerAttribute)
	end)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(onRemoved)
	for _, marker in CollectionService:GetTagged(tag) do
		onAdded(marker, draw, ownerAttribute)
	end
end

watch(C.TAG, PootuniaVfx.draw, C.Attribute.OWNER_ID)
watch(C.BOMB_TAG, PootuniaBombVfx.draw :: any, C.BombAttribute.OWNER_ID)
