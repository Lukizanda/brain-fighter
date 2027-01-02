--!strict

----------------------------------------------------------------------
-- BrainBodyConstants
----------------------------------------------------------------------
-- Shape and colours of the Brain (wiki/systems/Boss.md § Boss Model).
-- BrainBody builds the jointed skeleton from these on the server;
-- client/Vfx/BrainDress adds the folds, face, cap and outline on each
-- client. The look is the "polished Brain" of the game page
-- (wiki/design/game-page.md); changing it here makes the page's images
-- wrong.
--
-- Studs, in the brain's own frame (BrainRoot; -Z is the face), unless a
-- comment says otherwise. A `side` is -1 for the left, +1 for the right;
-- X values are for the right side.
----------------------------------------------------------------------

local BrainBodyConstants = {
	-- BrainRoot sits this far above the HumanoidRootPart.
	ROOT_OFFSET = Vector3.new(0, 4, 0),

	-- ── Lobes ──────────────────────────────────────────────────
	-- The part's size is what line of sight measures (LineOfSight reads the
	-- jointed parts), so it covers the lobe with its folds. The ellipsoid
	-- drawn inside it is smaller: LOBE_RADII. Clients draw the meshes below
	-- in its place.
	LOBE_SIZE = Vector3.new(5, 8, 9.5),
	LOBE_RADII = Vector3.new(2.7, 3.3, 4.6),
	LOBE_CENTRE_X = 2.3,
	-- The hinge each lobe swings open on: the bottom of the fissure.
	LOBE_HINGE = Vector3.new(0.2, -3.6, 0),
	-- The grooves (the lobes themselves and the cerebellum) are this much
	-- darker than the folds (0 = same, 1 = black).
	GROOVE_DARKEN = 0.26,

	-- ── Folds ──────────────────────────────────────────────────
	-- Every other fold is this much lighter, so neighbours separate.
	FOLD_LIGHTEN = 0.07,
	-- Meshes from tools/meshart/props/brain_lobes.py (asset 116123547947103),
	-- drawn at the size they were modelled. `centre` is from the build's
	-- manifest, in the lobe's own frame.
	-- The light and dark of the folds, in grey: a mesh's VertexColor colours it, so
	-- any body colour works. Both lobes share it. From tools/meshart/brain_looks.py.
	LOBE_SHADING = "rbxassetid://79936293109090",
	-- Under a texture SmoothPlastic shines as if wet.
	LOBE_MATERIAL = Enum.Material.Plastic,
	LEFT_LOBE_MESHES = {
		groove = "rbxassetid://121307748938235",
		folds = {
			{ mesh = "rbxassetid://107033636908409", size = Vector3.new(5.9, 7.47, 9.3), centre = Vector3.new(-0.2187, 0.0459, 0.1377), light = false },
			{ mesh = "rbxassetid://122117892241008", size = Vector3.new(6.23, 7.22, 9), centre = Vector3.new(-0.0656, -0.1941, -0.1962), light = true },
		},
	},
	RIGHT_LOBE_MESHES = {
		groove = "rbxassetid://127655787896551",
		folds = {
			{ mesh = "rbxassetid://113334223640684", size = Vector3.new(5.9, 7.47, 9.3), centre = Vector3.new(0.2187, 0.0459, 0.1377), light = false },
			{ mesh = "rbxassetid://139802906999079", size = Vector3.new(6.23, 7.22, 9), centre = Vector3.new(0.0656, -0.1941, -0.1962), light = true },
		},
	},

	-- ── Core ───────────────────────────────────────────────────
	CORE_DIAMETER = 4.6,
	CORE_OFFSET = Vector3.new(0, 0.1, 0),
	CORE_COLOR = Color3.fromRGB(255, 225, 140),
	CORE_LIGHT_RANGE = 14,
	CORE_LIGHT_BRIGHTNESS = 1,

	-- ── Cerebellum and stem ────────────────────────────────────
	CEREBELLUM_SIZE = Vector3.new(5.6, 2.8, 3),
	CEREBELLUM_OFFSET = Vector3.new(0, -2.6, 3.3),
	STEM_SIZE = Vector3.new(1.8, 3.2, 1.8),
	STEM_CFRAME = CFrame.new(0, -4.3, 1.9) * CFrame.Angles(math.rad(-18), 0, 0),

	-- ── Neurons ────────────────────────────────────────────────
	NEURON_DIAMETER = 1.2,
	NEURON_COLOR = Color3.fromRGB(255, 225, 140),
	SYNAPSE_WIDTH = 0.15,
	SYNAPSE_TRANSPARENCY = 0.6,

	-- ── Pivots ─────────────────────────────────────────────────
	-- Invisible parts the face and the cap hang from, so the puppet can
	-- move each as one piece.
	PIVOT_SIZE = Vector3.one * 0.5,
	FACE_PIVOT = Vector3.new(0, 0.8, -4.2),
	CAP_PIVOT = Vector3.new(0, 3, 0.3),

	-- ── Eyes ───────────────────────────────────────────────────
	EYE_DIAMETER = 2.8,
	-- Half out of the folds, whose front is at about -5: any deeper and the
	-- eye reads as sunk into the brain from the side.
	EYE_CENTRE = Vector3.new(2, 0.8, -4.8),
	EYE_COLOR = Color3.fromRGB(248, 248, 244),
	-- The rest gaze, a little inward (x is for the right eye).
	GAZE = Vector3.new(-0.22, -0.04, -1),
	PUPIL_DIAMETER = 1.6,
	PUPIL_FORWARD = 0.74,
	PUPIL_COLOR = Color3.fromRGB(26, 20, 40),
	GLINT_DIAMETER = 0.45,
	GLINT_FORWARD = 1.38,
	-- Up and to the same side on both eyes, like one light in the room.
	GLINT_OFFSET = Vector3.new(0.3, 0.34, 0),
	GLINT_COLOR = Color3.fromRGB(255, 255, 255),

	-- ── Eyelids (only seen while the eyes are not wide open) ───
	-- A ball a little bigger than the eye, body-coloured, with a dark curve
	-- where the lashes meet. Opening, it slides up and back into the brain.
	LID_DIAMETER = 3.1,
	LID_OPEN_OFFSET = Vector3.new(0, 1.5, 1.3),
	LASH_SIZE = Vector3.new(2.3, 0.28, 0.5),
	LASH_OFFSET = Vector3.new(0, -0.62, -1.32),
	LASH_COLOR = Color3.fromRGB(40, 12, 20),

	-- ── Brows and mustache ─────────────────────────────────────
	HAIR_COLOR = Color3.fromRGB(226, 228, 232),
	BROW_SIZE = Vector3.new(2.4, 0.6, 0.9),
	BROW_CENTRE = Vector3.new(2.05, 2.5, -4.78),
	-- Inner end lower: keen, not angry.
	BROW_TILT_RADIANS = math.rad(9),
	-- Half of the mustache runs from the middle (0) to its tip (1): thick
	-- and highest in the middle, sweeping down and out, the tip flicked up.
	-- A curve that dips and comes back up reads as a smile.
	MUSTACHE_SEGMENTS = 12,
	MUSTACHE_START = Vector3.new(0, -0.85, -5.26),
	MUSTACHE_HALF_WIDTH = 3.2,
	MUSTACHE_DROP = 1.55,
	MUSTACHE_DROP_POWER = 1.3,
	MUSTACHE_FLICK_FROM = 0.72,
	MUSTACHE_FLICK = 0.55,
	-- How far the tips bend back round the face.
	MUSTACHE_WRAP = 1,
	MUSTACHE_THICKNESS = 1.4,
	MUSTACHE_TIP_THICKNESS = 0.32,
	MUSTACHE_TAPER_POWER = 0.6,
	-- Across the lip as a share of the thickness, and the segment overlap.
	MUSTACHE_FLATTEN = 0.8,
	MUSTACHE_OVERLAP = 3,

	-- ── Professor's cap ────────────────────────────────────────
	-- Offsets below are in the cap's own frame: worn a little crooked.
	CAP_CFRAME = CFrame.new(0, 3.9, 0.3) * CFrame.Angles(math.rad(-5), 0, math.rad(-8)),
	CAP_COLOR = Color3.fromRGB(26, 44, 92),
	SKULLCAP_DIAMETER = 5.4,
	SKULLCAP_HEIGHT = 1.9,
	SKULLCAP_Y = 0.2,
	BOARD_SIZE = Vector3.new(7.4, 0.42, 7.4),
	BOARD_Y = 1.3,
	-- A corner forward.
	BOARD_TURN_RADIANS = math.rad(45),
	TASSEL_COLOR = Color3.fromRGB(250, 196, 56),
	BUTTON_DIAMETER = 1,
	BUTTON_HEIGHT = 0.3,
	BUTTON_Y = 1.62,
	CORD_DIAMETER = 0.26,
	CORD_START = Vector3.new(0, 1.6, 0),
	-- The raised corner, outside the lobes; the tassel hangs from it.
	CORD_CORNER = Vector3.new(-5, 1.6, 0),
	CORD_DROP = 1.2,
	KNOT_DIAMETER = 0.7,
	TASSEL_LENGTH = 1.3,
	TASSEL_DIAMETER = 0.75,

	-- ── Outline ────────────────────────────────────────────────
	OUTLINE_COLOR = Color3.fromRGB(48, 10, 18),
}

return BrainBodyConstants
