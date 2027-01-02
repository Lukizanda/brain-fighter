--!strict

----------------------------------------------------------------------
-- ArenaLifecycle
----------------------------------------------------------------------
-- "An arena opened" and "an arena is closing", for the arenas that come and
-- go at runtime (ArenaInstancer's; see wiki/design/arena-instancing.md).
-- Scene-authored arenas never pass through here.
--
-- Plain callback lists, called synchronously in the order they subscribed,
-- each in a pcall. Deliberately not a BindableEvent: teardown order matters,
-- and a deferred signal would run the listeners after the Model is gone.
-- A listener must therefore not yield, except an opened one that is handed a
-- `pace`: calling it between small pieces of work spreads them over frames
-- (FramePacer). The arena may be gone when it returns.
--
-- Contract for listeners:
--   onOpened(arenaId, model)  the model is already in Workspace, stamped and
--                             in place, and its session exists.
--   onClosing(arenaId)        the players have been sent home; the session and
--                             the model still exist and go right after.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)

local log = Logger.new("ArenaLifecycle")

export type OpenedListener = (arenaId: string, model: Model, pace: (() -> ())?) -> ()
export type ClosingListener = (arenaId: string) -> ()

local openedListeners: { OpenedListener } = {}
local closingListeners: { ClosingListener } = {}

local ArenaLifecycle = {}

-- Adds `listener` to `list` and returns the call that takes it out again.
local function subscribe<T>(list: { T }, listener: T): () -> ()
	table.insert(list, listener)
	return function()
		local index = table.find(list, listener)
		if index then
			table.remove(list, index)
		end
	end
end

function ArenaLifecycle.onOpened(listener: OpenedListener): () -> ()
	return subscribe(openedListeners, listener)
end

function ArenaLifecycle.onClosing(listener: ClosingListener): () -> ()
	return subscribe(closingListeners, listener)
end

-- False when any listener failed: the arena is then not fit to play in.
function ArenaLifecycle.opened(arenaId: string, model: Model, pace: (() -> ())?): boolean
	local allOk = true
	for _, listener in table.clone(openedListeners) do
		local ok, err = pcall(listener, arenaId, model, pace)
		if not ok then
			allOk = false
			log:error(string.format("[%s] an opened listener failed: %s", arenaId, tostring(err)))
		end
	end
	return allOk
end

function ArenaLifecycle.closing(arenaId: string)
	for _, listener in table.clone(closingListeners) do
		local ok, err = pcall(listener, arenaId)
		if not ok then
			log:error(string.format("[%s] a closing listener failed: %s", arenaId, tostring(err)))
		end
	end
end

return ArenaLifecycle
