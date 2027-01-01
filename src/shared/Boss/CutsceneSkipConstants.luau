--!strict

----------------------------------------------------------------------
-- CutsceneSkipConstants
----------------------------------------------------------------------
-- What the server (SkipBallot) tells clients about skipping the boss's
-- cutscenes, and the one thing a client says back: SkipCutscene, no payload.
----------------------------------------------------------------------

return {
	-- On the BossPoint while a cutscene there can be skipped: how many have
	-- asked to, out of how many players.
	VOTES_ATTRIBUTE = "CutsceneSkipVotes",
	NEEDED_ATTRIBUTE = "CutsceneSkipNeeded",
}
