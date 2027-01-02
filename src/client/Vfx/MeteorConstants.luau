--!strict

----------------------------------------------------------------------
-- MeteorConstants
----------------------------------------------------------------------
-- How a sudden-death meteor looks and sounds. What it does is
-- shared/Boss/SuddenDeathConstants.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ScreenImpact = require(ReplicatedStorage.Shared.Vfx.ScreenImpact)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)

local MeteorConstants = {
	FOLDER_NAME = "MeteorVfx",
	ROCK_NAME = "Meteor",
	SOUND_NAME = "MeteorFall",

	-- ── The circle ─────────────────────────────────────────────
	RING_COLOR = Color3.fromRGB(255, 72, 24),
	RING_FILL_COLOR = Color3.fromRGB(255, 150, 40),
	-- The edge, as a share of the radius, between these two widths.
	RING_STROKE_SHARE = 0.08,
	RING_STROKE_STUDS = NumberRange.new(0.6, 1.6),
	-- It stays full this long after the hit: that is how far it reached.
	RING_LINGER_SEC = 0.2,

	-- ── The fall ───────────────────────────────────────────────
	-- Where it comes from, seen from where it lands: high, and a little to one
	-- side so the tail shows.
	START_OFFSET = Vector3.new(26, 95, 14),
	-- It speeds up on the way down: 1 would be an even pace.
	FALL_POWER = 1.35,
	-- How deep it is in the ground as it bursts, as a share of its size.
	SINK_SHARE = 0.2,
	TUMBLE_DEG_PER_SEC = Vector3.new(150, 210, 0),

	-- ── The rock ───────────────────────────────────────────────
	-- Modelled 4 studs across; drawn this share of the circle's radius, between
	-- these two sizes.
	MODEL_STUDS = 4,
	SIZE_SHARE = 0.55,
	SIZE_STUDS = NumberRange.new(4.5, 13),
	STONE_COLORS = { Color3.fromRGB(74, 58, 62), Color3.fromRGB(96, 74, 74), Color3.fromRGB(58, 46, 54) },
	EMBER_COLOR = Color3.fromRGB(255, 132, 28),
	BOOK_COLORS = { Color3.fromRGB(64, 132, 226), Color3.fromRGB(70, 186, 92) },
	PAGE_COLOR = Color3.fromRGB(255, 246, 220),
	PENCIL_COLOR = Color3.fromRGB(255, 196, 46),
	PENCIL_TIP_COLOR = Color3.fromRGB(240, 196, 150),

	-- The flames behind it: modelled ones, foot in the rock, tip up the way it
	-- came. Width and length against the rock's size.
	FLAMES = {
		{ mesh = "blaze", color = Color3.fromRGB(230, 66, 8), width = 1.5, length = 3.0 },
		{ mesh = "fork", color = Color3.fromRGB(255, 190, 40), width = 1.25, length = 1.9 },
	} :: { { mesh: string, color: Color3, width: number, length: number } },
	TRAIL_WIDTH_SHARE = 0.8,
	TRAIL_SEC = 0.35,
	TRAIL_COLOR = ColorSequence.new(Color3.fromRGB(255, 170, 50), Color3.fromRGB(120, 60, 50)),
	TRAIL_TRANSPARENCY = NumberSequence.new(0.25, 1),

	-- ── The hit ────────────────────────────────────────────────
	-- The big burst is for a landing with no other this close before it; the
	-- lighter one keeps a full team's shower within a phone's reach.
	BIG_BURST_EFFECT = "bomb_burst",
	BURST_EFFECT = "impact_damage_t2",
	BIG_BURST_EVERY_SEC = 1.5,
	-- The screen shakes for someone this far outside the circle, less with
	-- distance.
	SHAKE_BEYOND_STUDS = 30,
	SHAKE = {
		tintColor = Color3.fromRGB(255, 236, 214),
		brightness = 0.06,
		contrast = 0,
		blurSize = 0,
		shakeStuds = 0.4,
		shakeHz = 14,
		releaseSec = 0.3,
	} :: ScreenImpact.Profile,

	-- Fireball's own rush of fire, lower and slower: a bigger thing falling.
	FALL_SOUND_ID = VfxConfig.SFX.flightFireball,
	FALL_SOUND_VOLUME = 0.8,
	FALL_SOUND_SPEED = 0.6,
	FALL_SOUND_ROLLOFF = NumberRange.new(25, 220),
}

return MeteorConstants
