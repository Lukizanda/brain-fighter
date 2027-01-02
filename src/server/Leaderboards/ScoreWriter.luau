--!strict

----------------------------------------------------------------------
-- ScoreWriter — scores waiting to be written, and writing them
----------------------------------------------------------------------
-- Holds at most one score per player and store: the best. A write that fails
-- goes back in the queue for the next flush, so leaving does not lose it.
--
-- Every write compares with what is stored and keeps the better one. That
-- makes it safe to write a score twice, or late, or from two servers.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local ScoreCodec = require(script.Parent.ScoreCodec)
local StoreConstants = require(script.Parent.LeaderboardStoreConstants)

local log = Logger.new("Leaderboards")

export type Dependencies = {
	-- One attempt; may yield and may error.
	update: (storeName: string, key: string, transform: (old: number?) -> number?) -> (),
	hasBudget: () -> boolean,
	clock: () -> number,
	wait: (seconds: number) -> (),
	onWritten: (storeName: string, userId: number, score: number) -> (),
}

type Pending = { storeName: string, userId: number, score: number }

local ScoreWriter = {}
ScoreWriter.__index = ScoreWriter

export type ScoreWriter = typeof(setmetatable(
	{} :: {
		_deps: Dependencies,
		-- By store and player.
		_pending: { [string]: Pending },
		_inFlight: number,
	},
	ScoreWriter
))

function ScoreWriter.new(dependencies: Dependencies): ScoreWriter
	return setmetatable({ _deps = dependencies, _pending = {}, _inFlight = 0 }, ScoreWriter)
end

function ScoreWriter.add(self: ScoreWriter, storeName: string, userId: number, score: number)
	local id = `{storeName}/{userId}`
	local waiting = self._pending[id]
	if not waiting or score > waiting.score then
		self._pending[id] = { storeName = storeName, userId = userId, score = score }
	end
end

function ScoreWriter.pendingCount(self: ScoreWriter): number
	local count = 0
	for _ in self._pending do
		count += 1
	end
	return count
end

-- The error, or nil when it was written or already bettered.
function ScoreWriter._write(self: ScoreWriter, entry: Pending): string?
	self._inFlight += 1
	local ok, problem = pcall(function()
		self._deps.update(entry.storeName, ScoreCodec.keyOf(entry.userId), function(old: number?): number?
			if old and old >= entry.score then
				return nil
			end
			return entry.score
		end)
	end)
	self._inFlight -= 1
	if ok then
		self._deps.onWritten(entry.storeName, entry.userId, entry.score)
		return nil
	end
	self:add(entry.storeName, entry.userId, entry.score)
	return tostring(problem)
end

-- Tries everything waiting, or one player's, once each. Yields; waits for
-- request budget until `deadline`. What is left stays queued.
function ScoreWriter.flush(self: ScoreWriter, userId: number?, deadline: number?, workers: number?)
	-- Listed first, so a failure put back is not retried in the same flush.
	local ids: { string } = {}
	for id, entry in self._pending do
		if not userId or entry.userId == userId then
			table.insert(ids, id)
		end
	end

	local nextIndex = 1
	local failures = 0
	local firstProblem: string? = nil
	local function work()
		while nextIndex <= #ids do
			local id = ids[nextIndex]
			nextIndex += 1
			while self._pending[id] and not self._deps.hasBudget() do
				if deadline and self._deps.clock() >= deadline then
					return
				end
				self._deps.wait(StoreConstants.BUDGET_POLL_SEC)
			end
			-- Another flush may have taken it while this one waited.
			local entry = self._pending[id]
			if entry then
				self._pending[id] = nil
				local problem = self:_write(entry)
				if problem then
					failures += 1
					firstProblem = firstProblem or problem
				end
			end
		end
	end

	local running = (workers or 1) - 1
	for _ = 1, running do
		task.spawn(function()
			work()
			running -= 1
		end)
	end
	work()
	while running > 0 and not (deadline and self._deps.clock() >= deadline) do
		self._deps.wait(0)
	end
	if failures > 0 then
		log:warn(`{failures} of {#ids} scores not written, will retry: {firstProblem}`)
	end
end

-- For shutdown: several writes at a time, until all is written or time is up.
-- Returns how many scores are left.
function ScoreWriter.drain(self: ScoreWriter, limitSec: number): number
	local deadline = self._deps.clock() + limitSec
	while self:pendingCount() > 0 or self._inFlight > 0 do
		if self._deps.clock() >= deadline then
			break
		end
		-- On its own thread: a request that hangs must not outlast the deadline.
		local isDone = false
		task.spawn(function()
			self:flush(nil, deadline, StoreConstants.SHUTDOWN_WORKERS)
			isDone = true
		end)
		while not isDone and self._deps.clock() < deadline do
			self._deps.wait(0)
		end
		if self:pendingCount() > 0 or self._inFlight > 0 then
			self._deps.wait(StoreConstants.BUDGET_POLL_SEC)
		end
	end
	return self:pendingCount() + self._inFlight
end

return ScoreWriter
