--!strict

----------------------------------------------------------------------
-- TeamStatusRules
----------------------------------------------------------------------
-- What the team strip says, from what LobbyService publishes on a door. Pure,
-- so a test can ask it.
----------------------------------------------------------------------

local Lobby = require(script.Parent.Parent.Lobby)
local Locale = require(script.Parent.Parent.Localization.Locale)
local TeamStatusConfig = require(script.Parent.TeamStatusConfig)

-- A team door as its attributes have it (Lobby.Attributes).
export type Door = {
	-- ModeLabel, and the words it stands for.
	key: string,
	name: string,
	waiting: number,
	teamMin: number,
	startsAt: number?,
	caller: string?,
}

export type Status = { text: string, canCancel: boolean }

local TeamStatusRules = {}

-- Whole seconds to show, never below 1: at zero the team is already leaving.
function TeamStatusRules.secondsLeft(startsAt: number, now: number): number
	return math.max(1, math.ceil(startsAt - now))
end

-- Nil when there is nothing to say. `waitingAt` is the player's own
-- WAITING_AT_ATTRIBUTE.
function TeamStatusRules.statusFor(door: Door, waitingAt: string?, now: number): Status?
	if waitingAt == Lobby.DEPARTING then
		return { text = Locale.text(TeamStatusConfig.DEPARTING), canCancel = false }
	end
	local isReady = waitingAt == door.key
	local startsAt = door.startsAt
	if startsAt then
		local line = if isReady then TeamStatusConfig.STARTING_IN else TeamStatusConfig.CALL_STARTING
		return {
			text = Locale.format(line, { door.name, TeamStatusRules.secondsLeft(startsAt, now) }),
			canCancel = isReady,
		}
	end
	if isReady then
		local missing = math.max(1, door.teamMin - door.waiting)
		return { text = Locale.format(TeamStatusConfig.NEED_MORE, { door.name, missing }), canCancel = true }
	end
	if door.caller then
		return { text = Locale.format(TeamStatusConfig.CALL, { door.caller, door.name }), canCancel = false }
	end
	return nil
end

return TeamStatusRules
