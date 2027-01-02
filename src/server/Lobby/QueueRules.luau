--!strict

----------------------------------------------------------------------
-- QueueRules
----------------------------------------------------------------------
-- LobbyService's portal and queue decisions, in a module so a test can reach
-- them (the service is a Script). Nothing here keeps state or knows about
-- sessions: the service passes in what it knows.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Lobby = require(ReplicatedStorage.Shared.Lobby)

local ATTR = Lobby.Attributes

local QueueRules = {}

local function stringAttribute(portal: BasePart, name: string): string
	local value = portal:GetAttribute(name)
	return if type(value) == "string" then value else ""
end

-- Whether a queued player is still waiting. Someone who is in a session that
-- runs rounds has stopped waiting for a hub portal, but a return pad (a
-- portal to the lobby) is used from exactly there.
function QueueRules.keepsWaiting(targetArenaId: string, inRoundSession: boolean): boolean
	return targetArenaId == Arena.LOBBY_ID or not inRoundSession
end

-- Drops from `portal`'s queue everyone who has stopped waiting.
-- `inRoundSession` answers nil for someone who is gone (left the server, or in
-- no session).
function QueueRules.prune<T>(queue: { T }, portal: BasePart, inRoundSession: (T) -> boolean?)
	local targetArenaId = stringAttribute(portal, ATTR.TargetArenaId)
	for i = #queue, 1, -1 do
		local inRound = inRoundSession(queue[i])
		if inRound == nil or not QueueRules.keepsWaiting(targetArenaId, inRound) then
			table.remove(queue, i)
		end
	end
end

-- The mode behind a portal that gives each player an arena of their own, or
-- nil for any other portal.
function QueueRules.instancedMode(portal: BasePart, findMode: (string) -> any): any?
	if stringAttribute(portal, ATTR.TargetArenaId) ~= "" then
		return nil
	end
	local mode = findMode(stringAttribute(portal, ATTR.TargetMode))
	if mode and type(mode.getConfig().arenaTemplate) == "string" then
		return mode
	end
	return nil
end

-- How a door to `mode` gathers a team, or nil when it does not.
function QueueRules.teamStart(mode: any?): { minReady: number, countdownSec: number }?
	local config = mode and mode.getConfig()
	return if config and type(config.arenaTemplate) == "string" then config.teamStart else nil
end

-- The instanced mode that plays `mode` alone, or nil when there is none.
function QueueRules.soloMode(mode: any?, findMode: (string) -> any): any?
	local key = mode and mode.getConfig().soloMode
	local solo = if type(key) == "string" then findMode(key) else nil
	if solo and type(solo.getConfig().arenaTemplate) == "string" then
		return solo
	end
	return nil
end

export type ArenaRequest = {
	-- The state of the arena the player already holds, or nil.
	heldState: () -> string?,
	-- Returns the new arena's id, or nil.
	open: () -> string?,
	leaveQueues: () -> (),
	enter: (arenaId: string) -> (),
}

-- Why someone holding an arena in `heldState` cannot have another, as a key of
-- Lobby.RefusalText; nil when they hold none.
function QueueRules.heldRefusal(heldState: string?): string?
	if not heldState then
		return nil
	end
	return if heldState == "Opening" then Lobby.Refusal.Preparing else Lobby.Refusal.StillClosing
end

-- A Start press on an instanced portal. Returns nil when an arena is on its
-- way, else a key of Lobby.RefusalText. The player keeps their place in other
-- queues unless an arena was actually opened.
function QueueRules.requestArena(request: ArenaRequest): string?
	local refusal = QueueRules.heldRefusal(request.heldState())
	if refusal then
		return refusal
	end
	local arenaId = request.open()
	if not arenaId then
		return Lobby.Refusal.Unavailable
	end
	request.leaveQueues()
	request.enter(arenaId)
	return nil
end

-- Writes what the sign and the panel read. A nil `capacity` is uncapped, and
-- an instanced portal always is: it makes arenas on request.
function QueueRules.publish(
	portal: BasePart,
	instanced: boolean,
	occupancy: number,
	capacity: number?,
	waiting: number
)
	portal:SetAttribute(ATTR.Instanced, if instanced then true else nil)
	portal:SetAttribute(ATTR.Occupancy, occupancy)
	portal:SetAttribute(ATTR.Capacity, if instanced then 0 else capacity or 0)
	portal:SetAttribute(ATTR.Waiting, waiting)
end

-- Writes what a team door adds: see Lobby.Attributes. All nil on other doors.
function QueueRules.publishTeam(portal: BasePart, minReady: number?, startsAt: number?, callerName: string?)
	portal:SetAttribute(ATTR.TeamMin, minReady)
	portal:SetAttribute(ATTR.StartsAt, startsAt)
	portal:SetAttribute(ATTR.Caller, callerName)
end

-- Forgets the queues of portals that left the world (an instanced arena's
-- return pad), or every closed arena leaks one. `onDropped` hears about each
-- player who was in one.
function QueueRules.dropDeadPortals<T>(queues: { [BasePart]: { T } }, onDropped: (T) -> ())
	for portal, queue in queues do
		if not portal:IsDescendantOf(workspace) then
			queues[portal] = nil
			for _, player in queue do
				onDropped(player)
			end
		end
	end
end

-- May `who` make a portal request at `now`? Starts their cooldown when it says
-- yes, before the request is looked at, so a bad request costs the same wait
-- as a good one. `lastRequestAt` is the service's table.
function QueueRules.takeRequest<T>(lastRequestAt: { [T]: number }, who: T, now: number, cooldownSec: number): boolean
	local last = lastRequestAt[who]
	if last and now - last < cooldownSec then
		return false
	end
	lastRequestAt[who] = now
	return true
end

return QueueRules
