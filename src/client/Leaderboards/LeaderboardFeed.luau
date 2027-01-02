--!strict

----------------------------------------------------------------------
-- LeaderboardFeed — this client's copy of the leaderboards
----------------------------------------------------------------------
-- The only client module that touches the leaderboard remotes. Everything that
-- shows a ranking (the noticeboard, and later the ribbons and the trophy
-- cabinet) reads it here:
--
--   local stop = LeaderboardFeed.subscribe(function(state) ... end)
--
-- `state` is called at once if anything has arrived, then on every change.
-- It is shared: never write to it. The server is asked once, by the first
-- subscriber.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)

export type State = {
	-- Nil until the server first answers.
	boards: LeaderboardTypes.Boards?,
	ownLines: LeaderboardTypes.OwnLines?,
}
export type Listener = (state: State) -> ()

local remotes = ReplicatedStorage.Shared:WaitForChild("Leaderboards"):WaitForChild("Remotes")
local boardsChanged = remotes:WaitForChild("BoardsChanged") :: RemoteEvent
local ownLinesChanged = remotes:WaitForChild("OwnLinesChanged") :: RemoteEvent
local requestState = remotes:WaitForChild("RequestState") :: RemoteEvent

local state: State = { boards = nil, ownLines = nil }
local listeners: { [Listener]: boolean } = {}
local connections: { RBXScriptConnection } = {}

local LeaderboardFeed = {}

local function publish()
	-- A copy: a listener may unsubscribe while it is being told.
	for listener in table.clone(listeners) do
		task.spawn(listener, state)
	end
end

function LeaderboardFeed.get(): State
	return state
end

-- Called by the first subscriber. Safe to call again.
function LeaderboardFeed.enable()
	if #connections > 0 then
		return
	end
	table.insert(connections, boardsChanged.OnClientEvent:Connect(function(boards: LeaderboardTypes.Boards)
		state.boards = boards
		publish()
	end))
	table.insert(connections, ownLinesChanged.OnClientEvent:Connect(function(ownLines: LeaderboardTypes.OwnLines)
		state.ownLines = ownLines
		publish()
	end))
	requestState:FireServer()
end

-- Returns the function that stops it.
function LeaderboardFeed.subscribe(listener: Listener): () -> ()
	listeners[listener] = true
	LeaderboardFeed.enable()
	if state.boards or state.ownLines then
		task.spawn(listener, state)
	end
	return function()
		listeners[listener] = nil
	end
end

-- Reversible: enable() asks the server for the state again.
function LeaderboardFeed.disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

function LeaderboardFeed.destroy()
	LeaderboardFeed.disable()
	table.clear(listeners)
	state.boards = nil
	state.ownLines = nil
end

return LeaderboardFeed
