--!strict

----------------------------------------------------------------------
-- round_waits_only_for_a_roster — no dead time in an empty room
----------------------------------------------------------------------
-- A throwaway mode that ends its round when told to, with the harness
-- player on the roster only (as duel_waits_for_two):
--
--   1. the roster empties during the countdown → straight back to waiting;
--   2. a round ends with a player on the roster → the full intermission;
--   3. a round ends with the roster empty → no intermission;
--   4. the last player leaves mid-intermission → it ends there.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local RoundState = GameModeConstants.RoundState

local TEST_ARENA = "RoundFlowTest"
-- Long, so a countdown that ran on for nobody is unmistakable.
local TEST_COUNTDOWN_SEC = 30
local POLL_SEC = 0.1
-- The round loop looks once a second; this is one look plus slack.
local TICK_TIMEOUT_SEC = 2.5
local INTERMISSION = GameModeConstants.INTERMISSION_DURATION

type Ctx = {
	player: Player?,
	flowFailures: { string },
}

local function waitFor(timeoutSec: number, predicate: () -> boolean): boolean
	local deadline = os.clock() + timeoutSec
	while not predicate() and os.clock() < deadline do
		task.wait(POLL_SEC)
	end
	return predicate()
end

return {
	name = "round_waits_only_for_a_roster",

	run = function(ctx: Ctx)
		ctx.flowFailures = {}
		local player = ctx.player
		if not player then
			table.insert(ctx.flowFailures, "no player on the server — nothing to seat")
			return
		end

		local countdownSec = TEST_COUNTDOWN_SEC
		local endRound = false
		local mode = {
			name = "RoundFlowTest",
			getConfig = function()
				return {
					scoreLimit = math.huge,
					countdownSec = countdownSec,
					respawnTime = GameModeConstants.RESPAWN_TIME,
					spawnTag = Arena.SpawnTags.PvPArena,
				}
			end,
			onPlayerJoin = function() end,
			onPlayerKill = function()
				return 0
			end,
			checkWinCondition = function()
				return endRound, nil, nil
			end,
			getRoundLeader = function()
				return nil, nil
			end,
			onRoundStart = function()
				endRound = false
			end,
			onRoundEnd = function() end,
		}

		local session = SessionRegistry.create(TEST_ARENA, mode)
		local function expect(label: string, timeoutSec: number, state: string): boolean
			local ok = waitFor(timeoutSec, function()
				return session:getState() == state
			end)
			if not ok then
				table.insert(ctx.flowFailures, string.format("%s: still %s", label, session:getState()))
			end
			return ok
		end

		-- 1. Countdown abandoned.
		session:addPlayer(player)
		session:start()
		if not expect("countdown did not start", TICK_TIMEOUT_SEC, RoundState.Countdown) then
			return
		end
		session:removePlayer(player)
		if not expect("an emptied countdown ran on", TICK_TIMEOUT_SEC, RoundState.WaitingForPlayers) then
			return
		end
		countdownSec = 0

		local function playToPostRound(): boolean
			session:addPlayer(player)
			if not expect("round did not start", TICK_TIMEOUT_SEC, RoundState.Active) then
				return false
			end
			endRound = true
			return true
		end

		-- 2. A roster gets the whole intermission.
		if not playToPostRound() or not expect("round did not end", TICK_TIMEOUT_SEC, RoundState.PostRound) then
			return
		end
		local started = os.clock()
		if not expect("intermission did not end", INTERMISSION + TICK_TIMEOUT_SEC, RoundState.WaitingForPlayers) then
			return
		end
		local elapsed = os.clock() - started
		if elapsed < INTERMISSION - 1 then
			table.insert(ctx.flowFailures,
				string.format("a seated player got %.1fs of a %ds intermission", elapsed, INTERMISSION))
		end

		-- 3. Emptied during the round: the intermission is skipped. The end
		-- of intermission already dropped the roster-only player.
		session:addPlayer(player)
		if not expect("second round did not start", TICK_TIMEOUT_SEC, RoundState.Active) then
			return
		end
		session:removePlayer(player)
		endRound = true
		if not expect("an empty arena sat in an intermission", TICK_TIMEOUT_SEC, RoundState.WaitingForPlayers) then
			return
		end

		-- 4. Emptied during the intermission.
		if not playToPostRound() or not expect("third round did not end", TICK_TIMEOUT_SEC, RoundState.PostRound) then
			return
		end
		session:removePlayer(player)
		expect("an intermission outlived its roster", TICK_TIMEOUT_SEC, RoundState.WaitingForPlayers)
	end,

	teardown = function(_ctx: Ctx)
		SessionRegistry.destroy(TEST_ARENA)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.flowFailures > 0 then
			return false, table.concat(ctx.flowFailures, "; ")
		end
		return true, nil
	end,
}
