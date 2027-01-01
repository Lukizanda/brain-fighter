--!strict

----------------------------------------------------------------------
-- TutorialEntry
----------------------------------------------------------------------
-- The two decisions TutorialService takes, without the services behind them,
-- so a test can reach them.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)

local TutorialEntry = {}

export type Candidate = {
	-- nil when their data could not be read: never force the lesson on
	-- someone who may have done it.
	seen: boolean?,
	playerState: string?,
	arenaId: string,
	-- They already opened an arena from a door.
	holdsArena: boolean,
}

-- Should this player be put in the tutorial room now? Not if they have
-- already gone somewhere, or are waiting to, by themselves.
function TutorialEntry.shouldSend(candidate: Candidate): boolean
	return candidate.seen == false
		and candidate.playerState == Arena.PlayerState.InLobby
		and candidate.arenaId == Arena.LOBBY_ID
		and not candidate.holdsArena
end

-- Did going from the room to `arenaId` mean leaving it? A disconnecting
-- player loses the attribute and has not left it by choice.
function TutorialEntry.leftByChoice(arenaId: any): boolean
	return arenaId == Arena.LOBBY_ID
end

return TutorialEntry
