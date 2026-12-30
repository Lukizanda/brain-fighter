--!strict

----------------------------------------------------------------------
-- DeathHandlerConstants
----------------------------------------------------------------------
-- The burst a Damageable rig goes up in, and where its fresh copies are kept.
-- How long it stays gone is HealthConstants (RESPAWN_TIME_ATTRIBUTE).
----------------------------------------------------------------------

local DeathHandlerConstants = {
	-- ServerStorage folder of the untouched copy taken of each live rig.
	TEMPLATE_FOLDER_NAME = "DamageableTemplates",

	-- The Explosion is a picture only: no pressure, no broken joints.
	EXPLOSION_RADIUS = 15,
	EXPLOSION_LIFETIME_SEC = 2,

	FRAGMENT_COUNT = 8,
	FRAGMENT_SIZE = Vector3.new(0.8, 0.8, 0.8),
	FRAGMENT_LIFETIME_SEC = 3,
	-- Fragments start inside a box this size (studs): centred on the rig's
	-- pivot across, standing on it upward.
	FRAGMENT_SCATTER_STUDS = Vector3.new(2, 2, 2),
	-- Each colour channel is random in this range (0-255), which reads as stone.
	FRAGMENT_COLOR_MIN = 60,
	FRAGMENT_COLOR_MAX = 120,
	-- Outward from the pivot, bent upward by the bias, times the impulse.
	FRAGMENT_UPWARD_BIAS = 1.5,
	FRAGMENT_IMPULSE = 80,
}

return DeathHandlerConstants
