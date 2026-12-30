--!strict

----------------------------------------------------------------------
-- return_pad_keeps_its_user — QueueRules.keepsWaiting (pure)
----------------------------------------------------------------------
-- LobbyService prunes a queue before taking from it. A return pad's user is in
-- a round session and must survive the prune; a hub portal's queue still drops
-- someone who has gone into a round. The pad itself is a playtest check.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local QueueRules = require(ServerScriptService.Server.Lobby.QueueRules)

return {
	name = "return_pad_keeps_its_user",

	verify = function(_ctx: any): (boolean, string?)
		if not QueueRules.keepsWaiting(Arena.LOBBY_ID, true) then
			return false, "a return pad's user in a round was pruned"
		end
		if QueueRules.keepsWaiting("", true) or QueueRules.keepsWaiting("Default", true) then
			return false, "a hub portal kept a player who is in a round"
		end
		if not QueueRules.keepsWaiting("", false) then
			return false, "a player waiting in the lobby was pruned"
		end
		return true, nil
	end,
}
