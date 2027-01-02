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
-- Ids of the copies the Boss Fight door opens of DEFAULT_ARENA.
local DEFAULT_ARENA_COPIES = "^BossIsland%-%d+$"

-- Whether `arenaId` is the arena called `name` or a copy of it.
function PlaytestContract.isArena(arenaId: any, name: string): boolean
	return arenaId == name
		or (name == PlaytestContract.DEFAULT_ARENA and type(arenaId) == "string"
			and string.match(arenaId, DEFAULT_ARENA_COPIES) ~= nil)
end

return PlaytestContract
