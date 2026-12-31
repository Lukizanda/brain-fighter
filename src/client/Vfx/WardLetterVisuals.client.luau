--!strict

----------------------------------------------------------------------
-- WardLetterVisuals
----------------------------------------------------------------------
-- Makes the boss's ward letters glow, so they read as "pop these" and not as
-- letters of the field. A ward letter carries WardConstants.ATTRIBUTE,
-- written by the block pool. The glow shows through walls: the fight stands
-- still until every one of them is found.
--
-- Client-only and cosmetic: the Highlight is created here, under the block,
-- and goes with it. The words ("SHIELDED! ...") are on the boss bar
-- (UI/BossHudGui).
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local C = require(ReplicatedStorage.Shared.BlockSpawner.WardConstants)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local log = Logger.new("WardLetterVisuals")

local TAU = math.pi * 2
local FILL_MIDDLE = (C.FILL_TRANSPARENCY_MIN + C.FILL_TRANSPARENCY_MAX) / 2
local FILL_SWING = (C.FILL_TRANSPARENCY_MAX - C.FILL_TRANSPARENCY_MIN) / 2

-- Marked blocks and their highlights.
local marks: { [Instance]: Highlight } = {}
-- Every block, watched for the mark: the pool stamps it just after the tag.
local watched: { [Instance]: RBXScriptConnection } = {}
local connections: { RBXScriptConnection } = {}

local function unwatch(block: Instance)
	local highlight = marks[block]
	if highlight then
		highlight:Destroy()
		marks[block] = nil
	end
	local connection = watched[block]
	if connection then
		connection:Disconnect()
		watched[block] = nil
	end
end

local function mark(block: Instance)
	if marks[block] or block:GetAttribute(C.ATTRIBUTE) ~= true then
		return
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = C.HIGHLIGHT_NAME
	highlight.OutlineColor = C.GLOW_COLOR
	highlight.OutlineTransparency = C.OUTLINE_TRANSPARENCY
	highlight.FillColor = C.GLOW_COLOR
	highlight.FillTransparency = FILL_MIDDLE
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Adornee = block
	highlight.Parent = block
	marks[block] = highlight
end

local function watch(block: Instance)
	if watched[block] then
		return
	end
	watched[block] = block:GetAttributeChangedSignal(C.ATTRIBUTE):Connect(function()
		mark(block)
	end)
	mark(block)
end

local function onHeartbeat()
	if next(marks) == nil then
		return
	end
	local fill = FILL_MIDDLE + math.sin(os.clock() * C.PULSE_HZ * TAU) * FILL_SWING
	for _, highlight in marks do
		highlight.FillTransparency = fill
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local function enable()
	if #connections > 0 then
		return
	end
	table.insert(connections, CollectionService:GetInstanceAddedSignal(LetterBlocks.TAG):Connect(watch))
	table.insert(connections, CollectionService:GetInstanceRemovedSignal(LetterBlocks.TAG):Connect(unwatch))
	for _, block in CollectionService:GetTagged(LetterBlocks.TAG) do
		watch(block)
	end
	table.insert(connections, RunService.Heartbeat:Connect(onHeartbeat))
end

-- Reversible: the marks come off; `enable` marks the blocks still there.
local function disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for block in table.clone(watched) do
		unwatch(block)
	end
end

-- `disable` already leaves nothing behind.
local function destroy()
	disable()
end

enable()
script.Destroying:Connect(destroy)

log:info("WardLetterVisuals started")
