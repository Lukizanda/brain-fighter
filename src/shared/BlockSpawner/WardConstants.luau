--!strict

----------------------------------------------------------------------
-- WardConstants
----------------------------------------------------------------------
-- The published mark of a ward letter: an ordinary letter block that orbits
-- the boss while its word ward is up (wiki/design/ai-playtest.md, the ward
-- decision). The pool (BlockSpawner.spawnWardLetter) writes the mark on the
-- block; the client script WardLetterVisuals reads it to make them glow. What
-- the ward DOES (the boss's health held until every letter is popped) belongs
-- to the Boss system and its numbers are in BossConfig, not here.
--
-- Shared so the writer and any reader agree on the name without requiring
-- each other.
----------------------------------------------------------------------

local KeyConstants = require(script.Parent.KeyConstants)

local WardConstants = {
	-- Boolean on the block model: this block is a ward letter.
	ATTRIBUTE = "Block.Ward",
	-- Vector3: where the server has the letter now, without the client's bob
	-- and tumble. LetterBlockAnimator rewrites every block's pivot, so this is
	-- what it follows (as TowConstants.POSITION_ATTRIBUTE is for a tow).
	POSITION_ATTRIBUTE = "Block.WardPosition",
	-- Client smoothing: the fraction-per-second of the gap closed each frame.
	FOLLOW_RATE_PER_SEC = 14,

	-- ============================================================
	-- Ward look (client, WardLetterVisuals; the boss bar borrows the colour).
	-- ============================================================
	HIGHLIGHT_NAME = "WardLetterMark",
	-- The gold of a gate's key letters: "pop these and something opens". The
	-- ward ring's pale blue was tried and is lost on a blue letter.
	GLOW_COLOR = KeyConstants.OUTLINE_COLOR,
	OUTLINE_TRANSPARENCY = 0,
	-- The fill breathes between these two, faint enough to leave the letter
	-- its mana colour.
	FILL_TRANSPARENCY_MIN = 0.7,
	FILL_TRANSPARENCY_MAX = 0.95,
	PULSE_HZ = 1,
}

return WardConstants
