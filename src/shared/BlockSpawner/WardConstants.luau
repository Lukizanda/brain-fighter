--!strict

----------------------------------------------------------------------
-- WardConstants
----------------------------------------------------------------------
-- The published mark of a ward letter: an ordinary letter block that orbits
-- the boss while its word ward is up (wiki/design/ai-playtest.md, the ward
-- decision). The pool (BlockSpawner.spawnWardLetter) writes the mark on the
-- block; a client that wants to draw ward letters differently reads it. What
-- the ward DOES (the boss's health held until every letter is popped) belongs
-- to the Boss system and its numbers are in BossConfig, not here.
--
-- Shared so the writer and any reader agree on the name without requiring
-- each other.
----------------------------------------------------------------------

local WardConstants = {
	-- Boolean on the block model: this block is a ward letter.
	ATTRIBUTE = "Block.Ward",
	-- Vector3: where the server has the letter now, without the client's bob
	-- and tumble. LetterBlockAnimator rewrites every block's pivot, so this is
	-- what it follows (as TowConstants.POSITION_ATTRIBUTE is for a tow).
	POSITION_ATTRIBUTE = "Block.WardPosition",
	-- Client smoothing: the fraction-per-second of the gap closed each frame.
	FOLLOW_RATE_PER_SEC = 14,
}

return WardConstants
