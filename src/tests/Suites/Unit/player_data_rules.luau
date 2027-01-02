--!strict

----------------------------------------------------------------------
-- player_data_rules — what PlayerData promises the rest of the game
----------------------------------------------------------------------
-- A fake store and fake players: no DataStore is touched.
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local PlayerData = require(ServerScriptService.Server.PlayerData.PlayerData)
local Constants = require(ServerScriptService.Server.PlayerData.PlayerDataConstants)

local SHORT_WAIT_SEC = 0.2
local KEY = Constants.KEY_PREFIX .. "7"

local function fakePlayer(): any
	local player = { UserId = 7, Name = "Fake", Parent = game, kicked = false }
	function player.Kick(self: any)
		self.kicked = true
	end
	return player
end

-- As ProfileStore does it: a save never shares a table with the template.
local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[key] = deepCopy(child)
	end
	return copy
end

-- `saved` outlives a session, as a DataStore would.
local function fakeStore(): any
	local store = {
		saved = {} :: { [string]: any },
		fails = false,
		held = false,
		ended = 0,
		cancel = nil :: (() -> boolean)?,
		last = nil :: any,
	}
	function store.StartSessionAsync(self: any, key: string, params: any): any
		self.cancel = params.Cancel
		while self.held do
			task.wait()
		end
		if self.fails then
			return nil
		end
		local data = self.saved[key]
		if not data then
			data = deepCopy(Constants.TEMPLATE)
			self.saved[key] = data
		end

		local listeners: { () -> () } = {}
		local profile: any = { Data = data, active = true, userIds = {} }
		function profile.IsActive(p: any): boolean
			return p.active
		end
		function profile.Reconcile(p: any)
			for field, value in Constants.TEMPLATE :: any do
				if p.Data[field] == nil then
					p.Data[field] = deepCopy(value)
				end
			end
		end
		function profile.AddUserId(p: any, userId: number)
			table.insert(p.userIds, userId)
		end
		function profile.EndSession(p: any)
			if not p.active then
				return
			end
			p.active = false
			self.ended += 1
			for _, listener in listeners do
				listener()
			end
		end
		profile.OnSessionEnd = {
			Connect = function(_: any, listener: () -> ())
				table.insert(listeners, listener)
			end,
		}
		self.last = profile
		return profile
	end
	return store
end

local function check(condition: boolean, message: string)
	if not condition then
		error(message, 0)
	end
end

local cases: { () -> ...any } = {
	-- defaults, marking, and surviving a reload
	function()
		local store, player = fakeStore(), fakePlayer()
		local data = PlayerData.new(store)
		data:load(player)
		check(data:waitForLoaded(player, SHORT_WAIT_SEC), "a good load did not finish")
		check(data:hasSeenTutorial(player) == false, "a new player has already seen the tutorial")
		check(table.find(store.last.userIds, 7) ~= nil, "the user id was not attached")
		check(data:markTutorialSeen(player), "mark refused on loaded data")
		check(data:markTutorialSeen(player), "a second mark was refused")
		check(data:hasSeenTutorial(player) == true, "the mark did not stick")

		data:release(player)
		check(store.ended == 1, "leaving did not end the session")
		check(not data:isLoaded(player), "still loaded after leaving")

		local rejoined = fakePlayer()
		data:load(rejoined)
		check(data:hasSeenTutorial(rejoined) == true, "the mark did not survive a reload")
	end,
	-- nothing loaded
	function()
		local data, player = PlayerData.new(fakeStore()), fakePlayer()
		check(not data:isLoaded(player), "loaded without a load")
		check(data:hasSeenTutorial(player) == nil, "an unloaded flag is not nil")
		check(not data:markTutorialSeen(player), "marked unloaded data")
		check(not data:waitForLoaded(player, SHORT_WAIT_SEC), "waited successfully for no load")
	end,
	-- a failed load
	function()
		local store, player = fakeStore(), fakePlayer()
		store.fails = true
		local data = PlayerData.new(store)
		data:load(player)
		check(not data:waitForLoaded(player, SHORT_WAIT_SEC), "a failed load reported success")
		check(data:hasSeenTutorial(player) == nil, "a failed load has a flag")
		check(not player.kicked, "a failed load kicked the player")
	end,
	-- leaving while loading, against a store that ignores Cancel as the mock does
	function()
		local store, player = fakeStore(), fakePlayer()
		store.held = true
		local data = PlayerData.new(store)
		local waited: boolean? = nil
		task.spawn(data.load, data, player)
		task.spawn(function()
			waited = data:waitForLoaded(player, SHORT_WAIT_SEC * 5)
		end)
		local cancel = assert(store.cancel, "no Cancel function passed")
		check(not cancel(), "cancelled while the player is still here")

		data:release(player)
		player.Parent = nil
		check(cancel(), "not cancelled after the player left")
		store.held = false
		task.wait(SHORT_WAIT_SEC)
		check(store.ended == 1, "the late session was left locked")
		check(not data:isLoaded(player), "loaded a player who left")
		check(waited == false, "a waiter was not told the player left")
	end,
	-- a load that never answers
	function()
		local store, player = fakeStore(), fakePlayer()
		store.held = true
		local data = PlayerData.new(store, 0)
		task.spawn(data.load, data, player)
		check(assert(store.cancel, "no Cancel function passed")(), "the load deadline does not cancel")
		check(not data:waitForLoaded(player, SHORT_WAIT_SEC), "the wait did not time out")
		store.fails = true
		store.held = false
	end,
	-- another server takes the session
	function()
		local store, player = fakeStore(), fakePlayer()
		local data = PlayerData.new(store)
		data:load(player)
		store.last:EndSession()
		check(not data:isLoaded(player), "still loaded after the session ended")
		check(not data:markTutorialSeen(player), "marked an ended session")
		check(not data:waitForLoaded(player, SHORT_WAIT_SEC), "waiting on an ended session succeeded")
		check(not player.kicked, "losing the session kicked the player")
	end,
	-- a save from before the field existed
	function()
		local store, player = fakeStore(), fakePlayer()
		store.saved[KEY] = { schemaVersion = 1 }
		local data = PlayerData.new(store)
		data:load(player)
		check(data:hasSeenTutorial(player) == false, "a missing field was not filled in")
	end,
}

return {
	name = "player_data_rules",

	verify = function(): (boolean, string?)
		for index, case in cases do
			local ok, err = pcall(case)
			if not ok then
				return false, `case {index}: {err}`
			end
		end
		return true, "flag, reload, failure, leave, takeover and reconcile"
	end,
}
