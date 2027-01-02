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
local WEEK = 3000

-- A save from the tutorial release, which had no stats, opened by today's code.
-- Returns what is wrong with it.
local function oldSaveProblem(): string?
	local name = "Test_" .. string.sub(HttpService:GenerateGUID(false), 1, 8)
	local old: any = ProfileStore.New(name, { schemaVersion = 1, tutorialSeen = false })
	local written = old.Mock:StartSessionAsync(Constants.KEY_PREFIX .. 7)
	if not written then
		return "the old save could not be written"
	end
	written.Data.tutorialSeen = true
	written:EndSession()
	task.wait(SAVE_SETTLE_SEC)

	local current: any = ProfileStore.New(name, Constants.TEMPLATE)
	local data = PlayerData.new(current.Mock)
	local problem: string? = nil
	for visit = 1, 2 do
		local player: any = { UserId = 7, Name = "Fake", Parent = game }
		task.spawn(data.load, data, player)
		if not data:waitForLoaded(player, LOAD_WAIT_SEC) then
			return `old save, visit {visit}: did not load`
		end
		if data:hasSeenTutorial(player) ~= true then
			problem = `old save, visit {visit}: lost tutorialSeen`
		end
		local stats: any = data:getStats(player, WEEK)
		local expected = visit - 1
		if stats.wordCount ~= expected or stats.week.wordCount ~= expected or stats.bossKills ~= expected
			or stats.duelsWon ~= expected or stats.bestSoloMs ~= (if visit == 1 then nil else 1000)
			or stats.bestSoloScore ~= (if visit == 1 then nil else 2880) or stats.bestTeamScore ~= nil
			or stats.week.bestSoloScore ~= stats.bestSoloScore then
			problem = `old save, visit {visit}: {HttpService:JSONEncode(stats)}`
		end
		data:recordWord(player, "CAT", 5, WEEK)
		data:recordBossKill(player, { soloMs = 1000, score = { kind = "solo", total = 2880 } }, WEEK)
		data:recordDuelWin(player, WEEK)
		data:release(player)
		task.wait(SAVE_SETTLE_SEC)
	end
	return problem
end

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
		local problem = oldSaveProblem()
		if problem then
			return false, problem
		end
		return true, "the flag and the stats survive a session on ProfileStore's mock, from an old save too"
	end,
}
