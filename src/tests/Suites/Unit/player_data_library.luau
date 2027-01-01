--!strict

----------------------------------------------------------------------
-- player_data_library — PlayerData over the real ProfileStore
----------------------------------------------------------------------
-- player_data_rules uses a fake store; this is the check that the fake and
-- the library agree. ProfileStore's mock: no DataStore is touched.
----------------------------------------------------------------------

local HttpService = game:GetService("HttpService")
local ServerScriptService = game:GetService("ServerScriptService")

local PlayerData = require(ServerScriptService.Server.PlayerData.PlayerData)
local Constants = require(ServerScriptService.Server.PlayerData.PlayerDataConstants)
local ProfileStore = require(ServerScriptService.Server.PlayerData.ProfileStore)

local LOAD_WAIT_SEC = 5
-- The mock writes the last save on its own thread.
local SAVE_SETTLE_SEC = 0.5

return {
	name = "player_data_library",

	verify = function(): (boolean, string?)
		-- A store of its own per run, so an earlier run's mock data cannot leak in.
		local name = "Test_" .. string.sub(HttpService:GenerateGUID(false), 1, 8)
		local store: any = ProfileStore.New(name, Constants.TEMPLATE)
		local data = PlayerData.new(store.Mock)
		local first: any = { UserId = 7, Name = "Fake", Parent = game }

		task.spawn(data.load, data, first)
		if not data:waitForLoaded(first, LOAD_WAIT_SEC) then
			return false, "the mock session did not start"
		end
		if data:hasSeenTutorial(first) ~= false or not data:markTutorialSeen(first) then
			return false, "a fresh profile did not read and write the flag"
		end
		data:release(first)
		task.wait(SAVE_SETTLE_SEC)

		local again: any = { UserId = 7, Name = "Fake", Parent = game }
		task.spawn(data.load, data, again)
		local loaded = data:waitForLoaded(again, LOAD_WAIT_SEC)
		local seen = data:hasSeenTutorial(again)
		data:release(again)
		if not loaded or seen ~= true then
			return false, `after a reload: loaded={loaded}, seen={seen}`
		end
		return true, "the flag survives a session on ProfileStore's mock"
	end,
}
