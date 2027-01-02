--!strict

----------------------------------------------------------------------
-- PootuniaBody
----------------------------------------------------------------------
-- What a Pootunia is made of, as data: the "Stink Onion" from the user's own
-- sketch (2026-12-31). A fat, ribbed bulb drawn up into a point, on splayed
-- roots, with a small sprout at the tip. It has no face on purpose: it acts
-- with its body. PootuniaRig builds and poses it; PootuniaVfx decides the pose.
--
-- The pieces are meshes from tools/meshart/props/pootunia.py, whose manifest
-- gives each one's size and middle: copy them from there after a rebuild.
-- tools/meshart/pootunia_looks.py renders the plant with the angles below.
--
-- Lengths are studs. The front is -Z. An R15 character is about 5 tall.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VfxMesh = require(ReplicatedStorage.Shared.Vfx.VfxMesh)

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

-- One piece: its box's size and middle, in the frame it was modelled in. Without a
-- mesh, or until that has loaded, it is a stretched sphere filling the box.
export type Shape = { mesh: VfxMesh.Name?, size: Vector3, middle: Vector3 }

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
	-- The bulb: layers side by side, each from root to neck, its back to the middle
	-- and its face to +Z
	----------------------------------------------------------------------
	LAYER_COUNT = 8,
	LAYER = {
		mesh = "onionLayer",
		size = Vector3.new(1.6421, 6.55, 2.3195),
		middle = Vector3.new(-0.0511, 3.325, 1.1792),
	} :: Shape,
	-- What a layer shrinks to when its skin is off. The height is shared by the
	-- whole bulb, or the necks would end at different heights.
	FLESH_WIDE = 0.8,
	FLESH_HIGH = 0.9,
	-- Which layer goes first. The front ones go early, where they are seen, and
	-- the last stands behind one shoulder, like a flap.
	PEEL_ORDER = { 5, 6, 4, 1, 8, 7, 3, 2 },
	-- A skin as it comes away, where it lay on its layer.
	HUSK = {
		mesh = "onionHusk",
		size = Vector3.new(2.1696, 5.1667, 1.5151),
		middle = Vector3.new(0.0191, 3.047, 1.7892),
	} :: Shape,

	-- The bulb's outline, for telling whether it stands in the way: this wide
	-- up to its shoulder, then narrowing to the tip.
	RADIUS = 2.4,
	SHOULDER_HEIGHT = 3,
	TIP_RADIUS = 0.8,
	FULL_HEIGHT = 7.8,

	----------------------------------------------------------------------
	-- The roots: out along +Z from under the bulb and into the floor
	----------------------------------------------------------------------
	ROOT_COUNT = 5,
	ROOT = {
		mesh = "onionRoot",
		size = Vector3.new(1.2064, 1.1955, 3.2518),
		middle = Vector3.new(0.0547, 0.5454, 2.0848),
	} :: Shape,

	----------------------------------------------------------------------
	-- The tip
	----------------------------------------------------------------------
	TIP_HEIGHT = 6.4,
	-- Friend: a petunia facing the front, and two leaves behind it. In front of it
	-- they read as eyebrows over an eye.
	LEAF = {
		mesh = "onionLeaf",
		size = Vector3.new(0.8331, 1.774, 0.7061),
		middle = Vector3.new(0, 0.887, 0.235),
	} :: Shape,
	LEAF_AT = Vector3.new(0, 0.1, 0.3),
	LEAF_TILT_DEG = 24,
	LEAF_TURN_DEG = { 62, -62 },
	PETAL_COUNT = 5,
	PETAL = {
		mesh = "onionPetal",
		size = Vector3.new(1.1541, 0.4042, 1.2285),
		middle = Vector3.new(0, -0.0859, 0.6014),
	} :: Shape,
	PETAL_OPEN_DEG = 16,
	PETAL_SHUT_DEG = 62,
	HEART = { size = Vector3.new(0.5, 0.42, 0.5), middle = Vector3.new(0, 0.12, 0) } :: Shape,
	BLOOM_AT = Vector3.new(0, 0.1, -0.5),
	BLOOM_NOD_DEG = -62,
	-- Rival: spikes, leaning out by turns less and more.
	SPIKE_COUNT = 6,
	SPIKE = {
		mesh = "onionSpike",
		size = Vector3.new(0.58, 1.9623, 0.6822),
		middle = Vector3.new(0, 0.9751, 0.1893),
	} :: Shape,
	SPIKE_OUT = 0.08,
	SPIKE_TILT_DEG = { 8, 38 },

	----------------------------------------------------------------------
	-- The baby onion it lobs, two studs or so, posed about its middle
	----------------------------------------------------------------------
	BABY_LIGHT = {
		mesh = "babyOnionLight",
		size = Vector3.new(1.9025, 2.227, 1.7942),
		middle = Vector3.new(0.0076, 0.1445, 0.1086),
	} :: Shape,
	BABY_DARK = {
		mesh = "babyOnionDark",
		size = Vector3.new(1.9025, 2.227, 1.7942),
		middle = Vector3.new(-0.0076, 0.1445, -0.1086),
	} :: Shape,
	BABY_TIP = {
		mesh = "babyOnionTip",
		size = Vector3.new(0.54, 0.95, 0.54),
		middle = Vector3.new(0, 1.475, 0),
	} :: Shape,

	----------------------------------------------------------------------
	-- The seed it grows from, posed about its middle. In the root's colour, with
	-- a green shoot, so that it is never taken for a bomb.
	----------------------------------------------------------------------
	SEED = { size = Vector3.new(0.95, 1.35, 0.95), middle = Vector3.zero } :: Shape,
	SEED_SHOOT = { size = Vector3.new(0.3, 0.8, 0.3), middle = Vector3.new(0, 0.8, 0) } :: Shape,
}
