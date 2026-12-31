--!strict

----------------------------------------------------------------------
-- playVfxAt
----------------------------------------------------------------------
-- Plays a VfxConfig effect at a point in the world, on this client only. The
-- effect hangs on a throwaway anchor that stays until its sound can finish.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)
local spawnEffect = require(ReplicatedStorage.Shared.Vfx.spawnEffect)

local ANCHOR_NAME = "VfxAnchor"
local ANCHOR_SEC = 4
local MIN_SIZE = Vector3.one * 0.05

-- `at`: a burst goes along its up.
local function playVfxAt(effectId: string, at: CFrame)
	local spec = VfxConfig.EFFECTS[effectId]
	if not spec then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = ANCHOR_NAME
	makeInert(anchor, true)
	anchor.Transparency = 1
	anchor.Size = MIN_SIZE
	anchor.CFrame = at
	anchor.Parent = workspace
	spawnEffect(spec, anchor)
	task.delay(math.max(ANCHOR_SEC, spec.totalDurationSec), anchor.Destroy, anchor)
end

return playVfxAt
