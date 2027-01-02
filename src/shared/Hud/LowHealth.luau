--!strict

----------------------------------------------------------------------
-- LowHealth
----------------------------------------------------------------------
-- When a player's own health counts as low. The heart and the screen's edges
-- both warn then, so they ask here and always agree.
----------------------------------------------------------------------

local LowHealth = {
	-- About one boss slam from defeat.
	FRACTION = 0.35,
	-- Half a beat of both warnings: out, or back.
	BEAT = TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
}

-- A shield counts, since damage has to get through it first. Not at zero
-- health: then it is too late to warn.
function LowHealth.isLow(health: number, maxHealth: number, shield: number): boolean
	return health > 0 and maxHealth > 0 and (health + shield) / maxHealth <= LowHealth.FRACTION
end

-- What a warning should be doing. `isStill`: reduced effects.
function LowHealth.stateOf(isLow: boolean, isStill: boolean): string
	return if not isLow then "Fine" elseif isStill then "Still" else "Beating"
end

return LowHealth
