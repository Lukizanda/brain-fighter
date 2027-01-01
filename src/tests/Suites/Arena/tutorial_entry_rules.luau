--!strict

----------------------------------------------------------------------
-- tutorial_entry_rules — who is sent to the tutorial room on joining
----------------------------------------------------------------------
-- Only a player whose data says they have not had it, still standing in the
-- hub with nothing of their own under way. Unread data never sends. Leaving
-- for the hub counts as having had it; losing the arena id (a disconnect)
-- does not.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local TutorialEntry = require(ServerScriptService.Server.Tutorial.TutorialEntry)

local State = Arena.PlayerState

return {
	name = "tutorial_entry_rules",

	verify = function(_ctx: any): (boolean, string?)
		local function sends(seen: boolean?, state: string?, arenaId: string, holdsArena: boolean): boolean
			return TutorialEntry.shouldSend({
				seen = seen, playerState = state, arenaId = arenaId, holdsArena = holdsArena,
			})
		end
		if not sends(false, State.InLobby, Arena.LOBBY_ID, false) then
			return false, "a new player in the hub was not sent"
		end
		local refused: { [string]: boolean } = {
			["already had it"] = sends(true, State.InLobby, Arena.LOBBY_ID, false),
			["data unread"] = sends(nil, State.InLobby, Arena.LOBBY_ID, false),
			["queued"] = sends(false, State.Queued, Arena.LOBBY_ID, false),
			["in a fight"] = sends(false, State.InArena, "IslandReview", false),
			["in another room"] = sends(false, State.InLobby, "Tutorial-1", false),
			["holds an arena"] = sends(false, State.InLobby, Arena.LOBBY_ID, true),
		}
		for case, wasSent in refused do
			if wasSent then
				return false, "sent a player who should stay: " .. case
			end
		end
		if not TutorialEntry.leftByChoice(Arena.LOBBY_ID) or TutorialEntry.leftByChoice(nil) then
			return false, "leaving for the hub and disconnecting were not told apart"
		end
		return true, nil
	end,
}
