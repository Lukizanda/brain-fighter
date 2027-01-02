--!strict

----------------------------------------------------------------------
-- LowHealthEdgeConfig
----------------------------------------------------------------------
-- The red at the screen's edges while health is low (LowHealthEdgeBuilder).
-- Thin, so the middle stays clear for the letters.
----------------------------------------------------------------------

local LowHealthEdgeConfig = {
	COLOR = Color3.fromRGB(220, 20, 20),
	-- How far in from each edge it reaches, as a share of the screen.
	DEPTH_X = 0.07,
	DEPTH_Y = 0.1,
	-- At the edge itself: the top of a beat, and between beats.
	TRANSPARENCY = 0.45,
	TRANSPARENCY_FAINT = 0.9,
	-- Held still for reduced effects.
	TRANSPARENCY_STILL = 0.65,
}

return LowHealthEdgeConfig
