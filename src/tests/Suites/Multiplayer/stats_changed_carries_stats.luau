--!strict

----------------------------------------------------------------------
-- stats_changed_carries_stats — StatsChanged brings the new values along
----------------------------------------------------------------------
-- Leaderboards reads them from the event: a player who left in the meantime
-- has no PlayerData to read.
----------------------------------------------------------------------

local HttpService = game:GetService("HttpService")
local ServerScriptService = game:GetService("ServerScriptService")

local server = ServerScriptService.Server
local PlayerData = require(server.PlayerData.PlayerData)
local StatsCalendar = require(server.PlayerStats.StatsCalendar)

local LOAD_WAIT_SEC = 5
-- BindableEvent handlers run deferred.
local SETTLE_SEC = 0.2

type Ctx = { player: Player?, connection: RBXScriptConnection?, heard: any, want: number }

return {
	name = "stats_changed_carries_stats",

	run = function(ctx: Ctx)
		local player = ctx.player
		assert(player, "no player on the server")
		assert(PlayerData.waitForLoaded(player, LOAD_WAIT_SEC), "the player's data did not load")
		local before = PlayerData.getStats(player, StatsCalendar.weekNumber(os.time()))
		assert(before, "no stats")
		ctx.want = before.wordCount + 1

		local event = server.PlayerStats.Events.StatsChanged :: BindableEvent
		ctx.connection = event.Event:Connect(function(who: Player, _kind: string, stats: any)
			if who == player then
				ctx.heard = stats
			end
		end)
		-- No real word, so an earlier test cannot have spelled it.
		local word = "TEST" .. string.gsub(HttpService:GenerateGUID(false), "-", "")
		local memorized = server.Economy.Events.WordMemorized :: BindableEvent
		memorized:Fire(player, word, { red = 1 })
		task.wait(SETTLE_SEC)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if type(ctx.heard) ~= "table" then
			return false, "no stats came with the event"
		end
		return ctx.heard.wordCount == ctx.want and ctx.heard.week.wordCount > 0,
			`words in the event: {ctx.heard.wordCount}, expected {ctx.want}`
	end,

	teardown = function(ctx: Ctx)
		if ctx.connection then
			ctx.connection:Disconnect()
		end
	end,
}
