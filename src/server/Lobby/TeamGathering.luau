--!strict

----------------------------------------------------------------------
-- TeamGathering
----------------------------------------------------------------------
-- The wait at a team door, from the first "Team up" to the team being sent in
-- (wiki/design/team-gathering.md). Who is ready is LobbyService's queue; this
-- is what follows from it:
--   nobody            nothing; a prepared arena is given up
--   fewer than enough no clock
--   enough            a full countdown; later arrivals do not restart it
--   zero              everybody ready goes into one arena
-- The arena is prepared when the countdown starts, so it is ready at zero. It
-- is kept while anybody is still waiting.
--
-- Everything it does to the world is injected, so a test can drive it.
----------------------------------------------------------------------

-- How long before zero the arena starts streaming to the team.
local PRELOAD_SEC = 3

export type Dependencies = {
	minReady: number,
	countdownSec: number,
	-- Starts building an arena; nil when there is none to be had.
	prepare: () -> string?,
	-- Whether a prepared arena still stands, and whether it is finished.
	isStanding: (arenaId: string) -> boolean,
	isBuilt: (arenaId: string) -> boolean,
	preload: (arenaId: string, team: { Player }) -> (),
	giveUp: (arenaId: string) -> (),
}

-- The team to send in now. `arenaId` is nil when no arena could be had.
export type Departure = { team: { Player }, arenaId: string? }

local TeamGathering = {}
TeamGathering.__index = TeamGathering

export type TeamGathering = typeof(setmetatable(
	{} :: {
		_deps: Dependencies,
		_arenaId: string?,
		_startsAt: number?,
		_preloaded: boolean,
	},
	TeamGathering
))

function TeamGathering.new(dependencies: Dependencies): TeamGathering
	return setmetatable({
		_deps = dependencies,
		_arenaId = nil :: string?,
		_startsAt = nil :: number?,
		_preloaded = false,
	}, TeamGathering)
end

function TeamGathering._ensureArena(self: TeamGathering): string?
	local arenaId = self._arenaId
	if arenaId and self._deps.isStanding(arenaId) then
		return arenaId
	end
	self._arenaId = self._deps.prepare()
	return self._arenaId
end

-- When the countdown ends, or nil when none is running.
function TeamGathering.startsAt(self: TeamGathering): number?
	return self._startsAt
end

-- Call whenever `ready` changes and a few times a second. Returns the team when
-- it is time to go; the caller then empties its queue.
function TeamGathering.update(self: TeamGathering, ready: { Player }, now: number): Departure?
	if #ready == 0 then
		self:reset()
		return nil
	end
	if #ready < self._deps.minReady then
		self._startsAt = nil
		self._preloaded = false
		return nil
	end

	local startsAt = self._startsAt
	if not startsAt then
		self._startsAt = now + self._deps.countdownSec
		self:_ensureArena()
		return nil
	end

	if now >= startsAt then
		local arenaId = self:_ensureArena()
		self._arenaId = nil
		self._startsAt = nil
		self._preloaded = false
		return { team = table.clone(ready), arenaId = arenaId }
	end

	local arenaId = self._arenaId
	if not self._preloaded and arenaId and now >= startsAt - PRELOAD_SEC and self._deps.isBuilt(arenaId) then
		self._preloaded = true
		self._deps.preload(arenaId, ready)
	end
	return nil
end

-- Stops the countdown and gives up the arena.
function TeamGathering.reset(self: TeamGathering)
	local arenaId = self._arenaId
	self._arenaId = nil
	self._startsAt = nil
	self._preloaded = false
	if arenaId then
		self._deps.giveUp(arenaId)
	end
end

return TeamGathering
