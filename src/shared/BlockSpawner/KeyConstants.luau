--!strict

----------------------------------------------------------------------
-- KeyConstants
----------------------------------------------------------------------
-- The published state of a gate's key letters (wiki/design/ai-playtest.md
-- § Gate redesign): pop the letters hung in front of a gate and it opens.
-- Two attributes, both written by the block pool and independent of each
-- other:
--   * the key-letter mark, on every block of a `KitOpensGate` volume; the
--     client script KeyLetterVisuals reads it to outline the block, and
--     BlockShoot (`maxTapDistanceFor`) to lift the general tap limit;
--   * a tap reach of its own, on every block of a volume that carries
--     `PopReach` (no volume in the place does today); BlockShoot reads it
--     (`BlockShoot.reachOf`) for the tap and for the server's range check.
-- What popping a key word DOES (the gate opening) is between the pool,
-- WordKitWatcher and the walls, not here.
--
-- Shared so the writer and the readers agree on the name without any of
-- them requiring the other.
----------------------------------------------------------------------

local KeyConstants = {
	-- true on the block model of a gate's key letter.
	KEY_LETTER_ATTRIBUTE = "Block.KeyLetter",

	-- Number on the block model: studs from a character's root within which
	-- the block can be popped.
	POP_REACH_ATTRIBUTE = "Block.PopReach",

	-- ============================================================
	-- Key look (client, KeyLetterVisuals). Greybox.
	-- ============================================================
	HIGHLIGHT_NAME = "KeyLetterMark",
	-- A gold outline, so key letters read as "these open something". A block
	-- with a reach of its own also gets a fill, faint from afar and brighter
	-- once the player is within reach; any other has no fill.
	OUTLINE_COLOR = Color3.fromRGB(255, 205, 60),
	FILL_COLOR = Color3.fromRGB(255, 205, 60),
	OUTLINE_TRANSPARENCY = 0,
	FILL_TRANSPARENCY_FAR = 0.9,
	-- No stronger: the fill covers the whole orb, and at 0.45 a red one read
	-- as orange. The colour says which mana the letter gives.
	FILL_TRANSPARENCY_NEAR = 0.75,
	FILL_TRANSPARENCY_NO_REACH = 1,
	-- How often the near/far look is refreshed.
	REFRESH_SEC = 0.2,
}

return KeyConstants
