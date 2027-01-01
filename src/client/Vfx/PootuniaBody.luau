--!strict

----------------------------------------------------------------------
-- PootuniaBody
----------------------------------------------------------------------
-- What a Pootunia is made of, as data: the "Stink Onion" from the user's own
-- sketch (2026-12-31). A fat, ribbed bulb drawn up into a point, on splayed
-- roots, with a small sprout at the tip. It has no face on purpose: it acts
-- with its body. PootuniaRig builds and poses it; PootuniaVfx decides the pose.
--
-- Every piece is a stretched sphere. The bulb is eight layers side by side,
-- each a fat lower piece and a thin upper one leaning in to the neck; their
-- numbers were fitted to an onion's outline, so change them together.
--
-- Lengths are studs. The front is -Z. An R15 character is about 5 tall.
----------------------------------------------------------------------

export type Palette = {
	-- Two of each, layer about: the difference is what draws the ribs.
	skin: { Color3 },
	-- Under the skin.
	flesh: { Color3 },
	root: Color3,
	leaf: Color3,
	bloom: Color3,
	heart: Color3,
}

-- A piece standing `up` studs over the floor and `out` from the middle.
-- Positive tilt leans its top outward.
export type Piece = { out: number, up: number, size: Vector3, tiltDeg: number }

-- Yours or a teammate's: magenta purple, with a flower.
local FRIEND: Palette = {
	skin = { Color3.fromRGB(204, 88, 170), Color3.fromRGB(166, 58, 138) },
	flesh = { Color3.fromRGB(246, 206, 230), Color3.fromRGB(232, 178, 212) },
	root = Color3.fromRGB(226, 208, 160),
	leaf = Color3.fromRGB(90, 170, 60),
	bloom = Color3.fromRGB(255, 130, 200),
	heart = Color3.fromRGB(255, 240, 200),
}

-- A rival's: near black, with a crown of acid spikes for a flower. Far darker
-- than FRIEND, so the two differ without colour vision. The acid is green, not
-- yellow: gold belongs to the wildcard.
local RIVAL: Palette = {
	skin = { Color3.fromRGB(86, 78, 128), Color3.fromRGB(44, 40, 68) },
	flesh = { Color3.fromRGB(190, 190, 218), Color3.fromRGB(160, 158, 192) },
	root = Color3.fromRGB(150, 150, 130),
	leaf = Color3.fromRGB(120, 170, 50),
	bloom = Color3.fromRGB(176, 220, 72),
	heart = Color3.fromRGB(206, 236, 130),
}

return {
	FRIEND = FRIEND,
	RIVAL = RIVAL,

	----------------------------------------------------------------------
	-- The bulb
	----------------------------------------------------------------------
	LAYER_COUNT = 8,
	LOWER = { out = 0.89, up = 2.09, size = Vector3.new(2, 3.45, 2.87), tiltDeg = 14.6 } :: Piece,
	UPPER = { out = 1.12, up = 3.68, size = Vector3.new(1.6, 4.35, 1.15), tiltDeg = -27.4 } :: Piece,
	NECK = { out = 0, up = 5, size = Vector3.new(1.26, 3.31, 1.26), tiltDeg = 0 } :: Piece,
	-- What a layer shrinks to when its skin is off.
	FLESH_WIDE = 0.8,
	FLESH_HIGH = 0.9,
	-- Which layer goes first. The front ones go early, where they are seen, and
	-- the last stands behind one shoulder, like a flap.
	PEEL_ORDER = { 5, 6, 4, 1, 8, 7, 3, 2 },
	-- A skin as it comes away.
	SKIN_SIZE = Vector3.new(1.9, 4.4, 0.2),
	SKIN_OUT = 1.9,
	SKIN_UP = 3,
	SKIN_TILT_DEG = -14,

	-- The bulb's outline, for telling whether it stands in the way: this wide
	-- up to its shoulder, then narrowing to the tip.
	RADIUS = 2.4,
	SHOULDER_HEIGHT = 3,
	TIP_RADIUS = 0.8,
	FULL_HEIGHT = 7.8,

	----------------------------------------------------------------------
	-- The roots: out from under the bulb and into the floor
	----------------------------------------------------------------------
	ROOT_COUNT = 5,
	ROOT = { out = 2, up = 0.42, size = Vector3.new(0.65, 2.9, 0.5), tiltDeg = 103 } :: Piece,

	----------------------------------------------------------------------
	-- The tip
	----------------------------------------------------------------------
	TIP_HEIGHT = 6.4,
	-- Friend: two leaves, and a petunia facing the front.
	LEAF_SIZE = Vector3.new(0.7, 1.55, 0.2),
	LEAF_TILT_DEG = 36,
	LEAF_TURN_DEG = 70,
	PETAL_COUNT = 5,
	PETAL_SIZE = Vector3.new(0.95, 0.26, 1.05),
	PETAL_OUT = 0.6,
	PETAL_OPEN_DEG = 14,
	PETAL_SHUT_DEG = 75,
	HEART_SIZE = Vector3.new(0.54, 0.4, 0.54),
	BLOOM_AT = Vector3.new(0, 0, -0.42),
	BLOOM_NOD_DEG = -48,
	-- Rival: spikes, leaning out by turns less and more.
	SPIKE_COUNT = 6,
	SPIKE_SIZE = Vector3.new(0.56, 1.75, 0.38),
	SPIKE_TILT_DEG = { 14, 44 },

	----------------------------------------------------------------------
	-- The baby onion it lobs, two studs or so, posed about its middle
	----------------------------------------------------------------------
	BABY_LAYER_COUNT = 6,
	BABY_LAYER = { out = 0.36, up = -0.2, size = Vector3.new(1.1, 1.7, 1.1), tiltDeg = -20 } :: Piece,
	BABY_TIP = { out = 0, up = 0.5, size = Vector3.new(0.75, 1.6, 0.75), tiltDeg = 0 } :: Piece,

	----------------------------------------------------------------------
	-- The seed it grows from, posed about its middle. In the root's colour, with
	-- a green shoot, so that it is never taken for a bomb.
	----------------------------------------------------------------------
	SEED = { out = 0, up = 0, size = Vector3.new(0.95, 1.35, 0.95), tiltDeg = 0 } :: Piece,
	SEED_SHOOT = { out = 0, up = 0.8, size = Vector3.new(0.3, 0.8, 0.3), tiltDeg = 0 } :: Piece,
}
