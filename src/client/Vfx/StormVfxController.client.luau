--!strict

----------------------------------------------------------------------
-- StormVfxController
----------------------------------------------------------------------
-- Draws every storm in the world (Blizzard) while its marker part is there.
-- The server tags the marker and writes its size and times on it
-- (shared/Skills/Storm); its removal, for whatever reason the storm ended, is
-- what clears the drawing. A late joiner finds the marker and joins mid-way.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local C = require(ReplicatedStorage.Shared.Skills.StormConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local StormVfx = require(script.Parent.StormVfx)

local log = Logger.new("StormVfx")

local drawings: { [Instance]: StormVfx.Drawing } = {}
local stepping: RBXScriptConnection? = nil

local function stepAll()
	local now = workspace:GetServerTimeNow()
	for _, drawing in drawings do
		drawing.step(now)
	end
end

local function onAdded(marker: Instance)
	if drawings[marker] or not marker:IsA("BasePart") or not marker:IsDescendantOf(workspace) then
		return
	end
	local drawing = StormVfx.draw(marker)
	if not drawing then
		log:warn("a storm marker without its attributes: not drawn")
		return
	end
	drawings[marker] = drawing
	drawing.step(workspace:GetServerTimeNow())
	if not stepping then
		stepping = RunService.RenderStepped:Connect(stepAll)
	end
end

local function onRemoved(marker: Instance)
	local drawing = drawings[marker]
	if not drawing then
		return
	end
	drawings[marker] = nil
	drawing.destroy()
	if stepping and next(drawings) == nil then
		stepping:Disconnect()
		stepping = nil
	end
end

CollectionService:GetInstanceAddedSignal(C.TAG):Connect(onAdded)
CollectionService:GetInstanceRemovedSignal(C.TAG):Connect(onRemoved)
for _, marker in CollectionService:GetTagged(C.TAG) do
	onAdded(marker)
end
