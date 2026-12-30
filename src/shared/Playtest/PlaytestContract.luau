--!strict

----------------------------------------------------------------------
-- PlaytestContract
----------------------------------------------------------------------
-- What the client playtest bot (client/Playtest) and the server recorder
-- (server/Playtest) both read: the Workspace attributes that switch them on.
--
-- Dev tooling: no game system requires this module.
----------------------------------------------------------------------

local PlaytestContract = {}

-- The bot's on-switch (its persona).
PlaytestContract.BOT_ATTRIBUTE = "PlaytestBot"
-- The arena it plays in, and the one used when the attribute is absent.
PlaytestContract.ARENA_ATTRIBUTE = "PlaytestArena"
PlaytestContract.DEFAULT_ARENA = "IslandReview"

return PlaytestContract
