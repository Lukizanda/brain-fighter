--!strict

----------------------------------------------------------------------
-- BlockTapConfig
----------------------------------------------------------------------
-- Tuning for the tap-to-pop input loop (Phase 5.7). Replaces
-- LetterBlasterConfig, which tuned the same numbers back when the input
-- lived behind the Spelling Staff Tool.
--
-- Read on both VMs: the client gates its own input on COOLDOWN, and
-- BlockShootConstants derives the server's rate-limit refill from it so
-- a player tapping as fast as the client allows is never throttled.
-- They must not drift, which is why this is one constant and not two.
--
-- See wiki/design/tap-to-pop.md.
----------------------------------------------------------------------

local BlockTapConfig = {}

-- Minimum time between pops. Unchanged from the staff's fire cooldown —
-- the input moved, the pacing did not.
BlockTapConfig.COOLDOWN = 0.25

-- A finger that moves farther than this while down is turning the camera, not
-- tapping (TapRules). Wide enough for the roll of a thumb.
BlockTapConfig.TAP_MAX_MOVE_PX = 14

----------------------------------------------------------------------
-- Hover affordance
----------------------------------------------------------------------
-- Client-local presentation only. Nothing here is read by the server and
-- nothing here gates input — tryPop's own checks decide what happens on
-- click. If these two ever disagree the highlight is the one that is
-- wrong, so it derives its range from the same MAX_RAYCAST_DISTANCE the
-- tap does rather than carrying its own number.

-- The hover probe deliberately reaches further than a tap can.
--
-- If it stopped at reach, a block beyond it would return no hit and the
-- highlight would simply not appear — indistinguishable from pointing at
-- the sky. Probing past reach lets the affordance say the useful thing
-- instead: *that* is a block, and it is too far. Which is the whole
-- reason the affordance exists, given reach is now shorter than the
-- arena.
BlockTapConfig.HOVER_PROBE_MULTIPLIER = 4

-- The glow (BlockHoverGlow). It replaced a hard white Highlight outline on
-- 2026-12-30. A light in the block's own tint alone would be lost against
-- the block, so it is near white where it meets the ball and only becomes
-- the mana colour further out.
--
-- Times below run from the glow's centre (0) to its rim (1). The ball
-- covers roughly the first third.
BlockTapConfig.GLOW_READY_BALL_WIDTHS = 2.6
BlockTapConfig.GLOW_EXTRA_PIXELS = 14
BlockTapConfig.GLOW_INNER_LIGHTEN = 0.8
BlockTapConfig.GLOW_INNER_TIME = 0.42
BlockTapConfig.GLOW_TINT_TIME = 0.62
BlockTapConfig.GLOW_READY_TRANSPARENCY = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.05),
	NumberSequenceKeypoint.new(0.42, 0.05),
	NumberSequenceKeypoint.new(0.6, 0.45),
	NumberSequenceKeypoint.new(0.8, 0.82),
	NumberSequenceKeypoint.new(1, 1),
})
-- Grows in from this share of its size over this long.
BlockTapConfig.GLOW_START_SCALE = 0.6
BlockTapConfig.GLOW_GROW_SEC = 0.12

-- Denied: out of reach, or the mind is full. Deliberately grey rather
-- than red — red reads as danger, and this is neither a threat nor an
-- error, just "not that one, not yet". A dark grey: the light grey used
-- for the old outline vanished as a glow against the gym's pale walls
-- (2026-12-30). Smaller than ready and dark where ready is bright, so
-- the two are separable at a glance without reading colour, which matters
-- for the colour-blind case in a game already keying three reservoirs to
-- red/green/blue.
BlockTapConfig.HOVER_DENIED_COLOR = Color3.fromHex("#4b5563")
BlockTapConfig.GLOW_DENIED_BALL_WIDTHS = 2.1
BlockTapConfig.GLOW_DENIED_TRANSPARENCY = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.2),
	NumberSequenceKeypoint.new(0.55, 0.2),
	NumberSequenceKeypoint.new(0.75, 0.65),
	NumberSequenceKeypoint.new(1, 1),
})

----------------------------------------------------------------------
-- Sticky aim (BlockAim)
----------------------------------------------------------------------
-- Unlike the glow, this does decide what a click pops.

-- How far outside a ball's edge the pointer still catches it, as a share of
-- the screen's height (about 49 px at 1080p), so it feels the same on any
-- screen.
BlockTapConfig.SNAP_SCREEN_FRACTION = 0.045
-- Extra pull of the block already lit.
BlockTapConfig.SNAP_HOLD_SCREEN_FRACTION = 0.008

return BlockTapConfig
