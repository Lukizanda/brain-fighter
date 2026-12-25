--!strict
----------------------------------------------------------------------
-- Effects/Green
----------------------------------------------------------------------
-- Green school, stone and growth: Mend, Stone Wall, Sanctuary.
-- An entry here replaces the inline VfxConfig.EFFECTS entry of the same
-- id. Move an entry here when you rework it. This file cannot require
-- VfxConfig; take what you need from `context` (VfxTypes.EffectContext).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VfxTypes = require(ReplicatedStorage.Shared.Vfx.VfxTypes)

return function(_context: VfxTypes.EffectContext): { [string]: VfxTypes.EffectSpec }
	return {}
end
