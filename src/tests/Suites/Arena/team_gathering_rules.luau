--!strict

----------------------------------------------------------------------
-- team_gathering_rules — the wait at a team door
----------------------------------------------------------------------
-- TeamGathering on a pretend clock and pretend arenas: no clock for one; a
-- countdown for two that a third does not restart; stopping below two and
-- starting over in full; departure at zero with everybody ready; the arena kept
-- for whoever still waits, given up when nobody does, and replaced when it is
-- gone.
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local TeamGathering = require(ServerScriptService.Server.Lobby.TeamGathering)

local MIN_READY = 2
local COUNTDOWN_SEC = 10

local function stand(name: string): Player
	return ({ Name = name } :: any) :: Player
end

return {
	name = "team_gathering_rules",

	verify = function(_ctx: any): (boolean, string?)
		local failures: { string } = {}
		local function check(ok: boolean, problem: string)
			if not ok then
				table.insert(failures, problem)
			end
		end

		local opened = 0
		local available = true
		local standing: { [string]: boolean } = {}
		local preloads = 0
		local gathering = TeamGathering.new({
			minReady = MIN_READY,
			countdownSec = COUNTDOWN_SEC,
			prepare = function(): string?
				if not available then
					return nil
				end
				opened += 1
				standing["arena" .. opened] = true
				return "arena" .. opened
			end,
			isStanding = function(arenaId: string): boolean
				return standing[arenaId] == true
			end,
			isBuilt = function(): boolean
				return true
			end,
			preload = function()
				preloads += 1
			end,
			giveUp = function(arenaId: string)
				standing[arenaId] = nil
			end,
		})
		local a, b, c = stand("a"), stand("b"), stand("c")

		check(gathering:update({ a }, 0) == nil and gathering:startsAt() == nil, "one player started a countdown")
		check(opened == 0, "an arena was opened for one player")

		gathering:update({ a, b }, 1)
		check(gathering:startsAt() == 11 and opened == 1, "two players did not start a full countdown and an arena")
		gathering:update({ a, b, c }, 5)
		check(gathering:startsAt() == 11, "a third player moved the clock")

		gathering:update({ a }, 6)
		check(gathering:startsAt() == nil, "the clock ran on for one player")
		check(standing.arena1 == true, "the arena was given up with somebody waiting")
		gathering:update({ a, c }, 20)
		check(gathering:startsAt() == 30 and opened == 1, "the next countdown was not full, or opened a second arena")

		gathering:update({ a, c }, 26)
		check(preloads == 0, "streamed too early")
		gathering:update({ a, c }, 27.5)
		gathering:update({ a, c }, 28)
		check(preloads == 1, "not streamed once before zero")

		local departure = gathering:update({ a, c, b }, 30)
		check(departure ~= nil and departure.arenaId == "arena1" and #departure.team == 3, "not everybody ready left at zero")
		gathering:update({}, 30.1)
		check(standing.arena1 == true, "the arena was taken from the team that left for it")

		gathering:update({ a, b }, 40)
		gathering:update({}, 41)
		check(not standing.arena2 and gathering:startsAt() == nil, "an arena nobody waits for was kept")

		gathering:update({ a, b }, 50)
		standing["arena3"] = nil
		departure = gathering:update({ a, b }, 60)
		check(departure ~= nil and departure.arenaId == "arena4", "a lost arena was not replaced")

		available = false
		gathering:update({ a, b }, 70)
		departure = gathering:update({ a, b }, 80)
		check(departure ~= nil and departure.arenaId == nil, "a team with no arena was left waiting")

		return #failures == 0, table.concat(failures, "; ")
	end,
}
