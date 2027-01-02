--!strict

----------------------------------------------------------------------
-- OrbConstants
----------------------------------------------------------------------
-- Look and size of the letter orb (see OrbBody). Studs are at model scale
-- 1; GameConfig.BLOCK_SCALE (1.5) multiplies them in the arena, so the
-- 2.4-stud ball is 3.6 studs across where the cube was 6 studs a side.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.Parent.Hud.HudTheme)

local OrbConstants = {}

OrbConstants.BODY_NAME = "Cube"
OrbConstants.HITBOX_NAME = "Hitbox"
OrbConstants.GLYPH_GUI_NAME = "Glyph"
OrbConstants.LETTER_NAME = "Letter"

OrbConstants.DIAMETER_STUDS = 2.4
OrbConstants.HITBOX_DIAMETER_STUDS = 3.4

-- Two balls, one inside the other: a glowing core that carries the mana
-- colour and a clear glass shell over it. A see-through shell without a
-- solid core washed out against the gym's cream walls.
OrbConstants.SHELL_MATERIAL = Enum.Material.Glass
OrbConstants.SHELL_TRANSPARENCY = 0.55
OrbConstants.SHELL_REFLECTANCE = 0.05

OrbConstants.CORE_NAME = "Core"
OrbConstants.CORE_DIAMETER_STUDS = 2.15
OrbConstants.CORE_MATERIAL = Enum.Material.Neon
-- Neon renders brighter than its colour; this brings it back to the tint.
OrbConstants.CORE_DARKEN = 0.15

-- Shell and core are drawn as lenses parallel to the screen (see OrbBody).
-- This is their depth as a share of their width: at 0.2 an orb at the side
-- edge of a 16:9 screen is 3% wider than tall, where a full ball was 60%.
-- Much thinner and core, rim and shell would fight over the same depth.
OrbConstants.LENS_NAME = "Lens"
OrbConstants.LENS_DEPTH_SCALE = 0.2

-- The ink outline every HUD piece has: a thin disc through the ball's
-- middle, kept parallel to the screen by OrbBody. The ball hides all of
-- it but the edge. A real part and not a gui: a BillboardGui disc slid off
-- the ball toward the sides of the screen and jittered (2027-01-02).
OrbConstants.RIM_NAME = "Rim"
OrbConstants.RIM_DIAMETER_STUDS = 2.72
OrbConstants.RIM_THICKNESS_STUDS = 0.05
OrbConstants.RIM_MATERIAL = Enum.Material.SmoothPlastic
OrbConstants.RIM_COLOR = HudTheme.COLOR.INK

-- The painted highlight on the glass, up and to the left of the letter.
-- Position and size are fractions of the letter box.
OrbConstants.SHINE_NAME = "Shine"
OrbConstants.SHINE_POSITION = UDim2.fromScale(0.24, 0.13)
OrbConstants.SHINE_SIZE = UDim2.fromScale(0.3, 0.15)
OrbConstants.SHINE_ROTATION_DEGREES = -35
-- Hard-edged, like the highlight on a HUD button. One only: each round
-- Frame is a draw call of its own on every orb.
OrbConstants.SHINE_TRANSPARENCY = 0.05

-- Mana motes drifting off the shell: near white where they leave the glass,
-- the mana colour as they fade. LetterBlocks sets their rate and size from
-- the letter's value and the two scales below multiply that, so a Q still
-- throws more than an E. Low light emission on purpose: additive sparks
-- disappear on a bright wall.
OrbConstants.MOTE_LIFETIME = NumberRange.new(1, 1.8)
OrbConstants.MOTE_SPEED = NumberRange.new(0.6, 1.6)
OrbConstants.MOTE_LIGHT_EMISSION = 0.25
-- Toward the camera, so the glass does not hide them.
OrbConstants.MOTE_Z_OFFSET = 1.5
OrbConstants.MOTE_RATE_SCALE = 1.6
OrbConstants.MOTE_SIZE_SCALE = 1.9
-- Size over a mote's life, as a fraction of its full size.
OrbConstants.MOTE_BIRTH_SIZE = 0.3
OrbConstants.MOTE_PEAK_TIME = 0.25
OrbConstants.MOTE_BIRTH_LIGHTEN = 0.85
OrbConstants.MOTE_MID_LIGHTEN = 0.3
OrbConstants.MOTE_MID_TIME = 0.35
OrbConstants.MOTE_TRANSPARENCY = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.7, 0.1),
	NumberSequenceKeypoint.new(1, 1),
})

-- The invisible part the letter and the shine are drawn on. Larger than the
-- letter box, because the far letter and its outline outgrow that.
OrbConstants.PLATE_NAME = "LetterPlate"
OrbConstants.PLATE_STUDS = 3
OrbConstants.PLATE_THICKNESS_STUDS = 0.05
OrbConstants.BOX_NAME = "Box"
-- TextScaled stops at text size 100, so the far letter must fit in 100 canvas
-- pixels: box 2.2 x fill 1.1 x 40 = 97. At 100 per stud every letter came out
-- a third too small (seen 2027-01-02).
OrbConstants.GLYPH_PIXELS_PER_STUD = 40

-- How far in front of the ball's centre the glyph sits, in ball radii. The
-- glyph is a flat plane parallel to the screen, so off to the side one edge
-- of it would sink into the ball; 1.5 clears it out to the screen's corners.
OrbConstants.GLYPH_OFFSET_RADII = 1.5
-- Closer than this the direction to the camera is meaningless.
OrbConstants.MIN_FACING_DISTANCE_STUDS = 0.1

-- The same letter as the buffer tile it becomes when popped.
OrbConstants.FONT = Font.fromEnum(HudTheme.FONT.DISPLAY)
-- The letter sits straight on the ball, with no dark plate: a plate left
-- only a thin ring of mana colour. The thick outline does the plate's job.
OrbConstants.LETTER_BOX_STUDS = 2.2
-- Share of the box the letter fills. Near, it is small enough for the glass
-- to show round it; far, where only the letter matters, it grows. At the near
-- size all the way out, letters were hard to read at 125 studs.
OrbConstants.LETTER_FILL_NEAR = 0.78
OrbConstants.LETTER_FILL_FAR = 1.1
OrbConstants.LETTER_NEAR_STUDS = 30
OrbConstants.LETTER_FAR_STUDS = 90
-- The fill moves in steps of this size, so a still orb writes nothing.
OrbConstants.LETTER_FILL_STEP = 0.02
OrbConstants.LETTER_Z_INDEX = 2
OrbConstants.SHINE_Z_INDEX = 1
OrbConstants.LETTER_LIGHTEN = 1
-- Outline thickness as a fraction of the letter box.
OrbConstants.LETTER_STROKE_SCALE = 0.1
OrbConstants.LETTER_STROKE_COLOR = HudTheme.COLOR.INK

return OrbConstants
