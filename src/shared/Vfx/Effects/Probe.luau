--!strict
----------------------------------------------------------------------
-- Effects/Probe
----------------------------------------------------------------------
-- Studio-only entries that exercise Vfx/SolidBurst, and worked examples
-- of a `solids` list. Play them on the capture stage:
--   workspace:SetAttribute("VfxStage", "probe_shard_burst")
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VfxTypes = require(ReplicatedStorage.Shared.Vfx.VfxTypes)

-- A mid-tone body with a darker and a lighter rim colour, so each shape
-- reads on both the cream and the dark backdrop.
local ICE = {
	Color3.fromRGB(48, 128, 255),
	Color3.fromRGB(24, 78, 196),
	Color3.fromRGB(120, 214, 255),
}
local STONE = {
	Color3.fromRGB(88, 114, 80),
	Color3.fromRGB(62, 82, 58),
	Color3.fromRGB(122, 146, 100),
}
local STONE_RING = { Color3.fromRGB(56, 112, 52), Color3.fromRGB(124, 180, 92) }
local LEAF = {
	Color3.fromRGB(52, 176, 64),
	Color3.fromRGB(28, 122, 48),
	Color3.fromRGB(150, 214, 60),
}

return function(_context: VfxTypes.EffectContext): { [string]: VfxTypes.EffectSpec }
	return {
		probe_shard_burst = {
			solids = {
				{
					motion = "burst",
					shape = "shard",
					count = 14,
					size = NumberRange.new(2.4, 3.8),
					colors = ICE,
					lifetime = NumberRange.new(1.2, 1.5),
					radius = 1,
					speed = NumberRange.new(4, 8),
					spreadDeg = 100,
					gravity = 10,
					spinDegPerSec = 150,
					popSec = 0.1,
				},
			},
			totalDurationSec = 1.1,
			anchor = "worldPosition",
		},

		probe_stone_crown = {
			solids = {
				{
					motion = "crown",
					shape = "chunk",
					material = Enum.Material.Slate,
					count = 8,
					size = NumberRange.new(3, 4.6),
					proportions = Vector3.new(0.42, 1, 0.42),
					colors = STONE,
					lifetime = NumberRange.new(1.5, 1.7),
					radius = 2.4,
					tiltDeg = 16,
					twistDeg = 25,
					onGround = true,
					popSec = 0.18,
				},
				{
					motion = "ring",
					radius = 4,
					colors = STONE_RING,
					lifetime = NumberRange.new(1.6, 1.6),
					fillTransparency = 0.6,
				},
			},
			totalDurationSec = 1.7,
			anchor = "worldPosition",
		},

		probe_leaf_rise = {
			solids = {
				{
					motion = "rise",
					shape = "leaf",
					count = 16,
					size = NumberRange.new(1.7, 2.5),
					colors = LEAF,
					lifetime = NumberRange.new(1.4, 1.8),
					radius = 2.2,
					speed = NumberRange.new(2, 4),
					swayStuds = 0.5,
					swayHz = 0.8,
					spinDegPerSec = 90,
					staggerSec = 0.3,
					onGround = true,
					offset = Vector3.new(0, 0.6, 0),
				},
			},
			totalDurationSec = 2.1,
			anchor = "worldPosition",
		},
	}
end
