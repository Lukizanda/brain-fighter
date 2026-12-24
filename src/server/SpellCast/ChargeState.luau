--!strict

----------------------------------------------------------------------
-- ChargeState
----------------------------------------------------------------------
-- The writer of the two charge attributes `ChargeOrbController` draws
-- from. Takes a Model, so a player's character and a server-owned rig
-- show a charge the same way. Validation is the caller's:
-- ChargeStateService checks a client's payload before calling.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)

local COLOR_ATTR = SkillConstants.CHARGE_COLOR_ATTR
local TIER_ATTR  = SkillConstants.CHARGE_TIER_ATTR

local ChargeState = {}

-- `model` is winding up `color` and has reached `tier` (0 = not yet T1).
function ChargeState.set(model: Model, color: string, tier: number)
	model:SetAttribute(COLOR_ATTR, color)
	model:SetAttribute(TIER_ATTR, tier)
end

-- End the charge. `finalTier` is the tier released (0 = cancelled); nil
-- removes it too, for a model that died or is leaving.
--
-- Tier first, colour second, and the order is load-bearing:
-- ChargeOrbController reads the tier on the frame the colour clears to
-- decide between the release flash and a quiet collapse. Clearing the
-- colour first would leave it reading a tier that is already gone, and
-- every cast would look like a cancel.
function ChargeState.finish(model: Model, finalTier: number?)
	model:SetAttribute(TIER_ATTR, finalTier)
	model:SetAttribute(COLOR_ATTR, nil)
end

return ChargeState
