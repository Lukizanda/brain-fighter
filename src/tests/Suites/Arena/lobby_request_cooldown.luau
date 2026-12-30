--!strict

----------------------------------------------------------------------
-- lobby_request_cooldown — bad portal requests wait too
----------------------------------------------------------------------
-- `QueueRules.takeRequest`: the cooldown starts when a request is taken, before
-- LobbyService looks at it, so one it then throws out is throttled the same.
-- The remote handler is a Script; that it asks this first is not covered.
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local QueueRules = require(ServerScriptService.Server.Lobby.QueueRules)

local COOLDOWN = 1
local START = 100

return {
	name = "lobby_request_cooldown",

	verify = function(): (boolean, string?)
		local lastRequestAt: { [string]: number } = {}
		local function take(who: string, after: number): boolean
			return QueueRules.takeRequest(lastRequestAt, who, START + after, COOLDOWN)
		end

		if not take("a", 0) then
			return false, "the first request was refused"
		end
		-- Nothing told the rule that request was any good.
		if take("a", COOLDOWN / 2) then
			return false, "a second request inside the cooldown was taken"
		end
		if not take("b", COOLDOWN / 2) then
			return false, "one player's request throttled another"
		end
		-- The refused one must not have pushed the wait out.
		if not take("a", COOLDOWN) then
			return false, "still refused after the cooldown"
		end
		return true, "one request per cooldown, whatever became of it"
	end,
}
