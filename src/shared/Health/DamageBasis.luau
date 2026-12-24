--!strict

----------------------------------------------------------------------
-- DamageBasis
----------------------------------------------------------------------
-- The number a percentage-of-health hit is a percentage OF. It is the
-- target's max health unless a fixed base has been set on it, so that a
-- target whose max health is scaled up (the boss, see
-- wiki/design/boss-scaling.md) lasts longer instead of being hit harder.
--
-- Owned by Health. The base is one character attribute holding hit points;
-- `set` is its only writer. It is for damage only: heals, phase lines and
-- health floors are shares of the health bar and follow MaxHealth.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)

local ATTRIBUTE = HealthConstants.DAMAGE_BASIS_ATTRIBUTE

local DamageBasis = {}

function DamageBasis.of(humanoid: Humanoid): number
	local character = humanoid.Parent
	local value = character and character:GetAttribute(ATTRIBUTE)
	if typeof(value) == "number" and value > 0 then
		return value :: number
	end
	return humanoid.MaxHealth
end

-- Fix the base for this character, whatever its max health becomes.
function DamageBasis.set(character: Instance, hitPoints: number)
	character:SetAttribute(ATTRIBUTE, hitPoints)
end

return DamageBasis
