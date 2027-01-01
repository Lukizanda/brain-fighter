--!strict

----------------------------------------------------------------------
-- pve_victory_gets_longer — only a boss defeat earns the longer wait
----------------------------------------------------------------------
-- The death cutscene has the screen before the result card does, so a round
-- won by beating the boss stays up longer. Every other way a round ends, in
-- this mode and in the duels, waits as long as it always did. A boss that falls
-- in the clock's last second still counts as beaten.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local BossDeathConstants = require(ReplicatedStorage.Shared.Boss.BossDeathConstants)
local PvEBoss = require(ReplicatedStorage.Shared.GameMode.Modes.PvEBoss)
local PvPDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPDuel)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local bossDefeatedEvent = ReplicatedStorage.Shared.Boss.BossEvents.BossDefeated :: BindableEvent

local RoundState = GameModeConstants.RoundState
local RoundOutcome = GameModeConstants.RoundOutcome

local TEST_ARENA = "VictoryWaitTest"
local LEADER_ARENA = "VictoryWaitLeaderTest"
local TIMEOUT_SEC = 6
local POLL_SEC = 0.05

local function waitFor(predicate: () -> boolean): boolean
	local deadline = os.clock() + TIMEOUT_SEC
	while os.clock() < deadline do
		if predicate() then
			return true
		end
		task.wait(POLL_SEC)
	end
	return predicate()
end

-- The wait a round ended by `outcome` starts with.
local function waitAfter(player: Player, outcome: string): number?
	local mode: any = table.clone(PvEBoss)
	local over = false
	mode.checkWinCondition = function()
		return over, nil, outcome
	end
	local session = SessionRegistry.create(TEST_ARENA, mode)
	session:addPlayer(player)
	session:start()
	local started = waitFor(function()
		return session:isActive()
	end)
	over = true
	local ended = started and waitFor(function()
		return session:getState() == RoundState.PostRound
	end)
	local seconds = if ended then session:getTimeRemaining() else nil
	SessionRegistry.destroy(TEST_ARENA)
	task.wait()
	return seconds
end

return {
	name = "pve_victory_gets_longer",
	timeoutSec = 40,

	setup = function(ctx: any)
		ctx.problems = {}
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		if not player then
			return
		end
		ctx.ran = true
		local usual = GameModeConstants.INTERMISSION_DURATION
		local wanted = {
			[RoundOutcome.BossDefeated] = GameModeConstants.PVE_VICTORY_INTERMISSION_SEC,
			[RoundOutcome.BossSurvived] = usual,
			[RoundOutcome.Abandoned] = usual,
		}
		for outcome, want in wanted do
			local got = waitAfter(player, outcome)
			if got ~= want then
				table.insert(ctx.problems, string.format("%s waits %s s, not %d", outcome, tostring(got), want))
			end
		end
		if (PvPDuel.getConfig() :: any).intermissionSecByOutcome ~= nil then
			table.insert(ctx.problems, "a duel has a longer wait of its own")
		end
		-- The round can end the moment the boss dies.
		if GameModeConstants.PVE_VICTORY_INTERMISSION_SEC <= BossDeathConstants.END_SEC then
			table.insert(ctx.problems, "the cutscene outlasts the wait: nobody sees the result card")
		end

		local _, before = PvEBoss.getRoundLeader({}, LEADER_ARENA)
		bossDefeatedEvent:Fire(LEADER_ARENA)
		task.wait(POLL_SEC)
		local _, after = PvEBoss.getRoundLeader({}, LEADER_ARENA)
		PvEBoss.onRoundEnd(LEADER_ARENA)
		if before ~= RoundOutcome.BossSurvived or after ~= RoundOutcome.BossDefeated then
			table.insert(ctx.problems, string.format("out of time reads %s with the boss up and %s with it down",
				tostring(before), tostring(after)))
		end
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.ran then
			return false, "no player on the server"
		end
		return #ctx.problems == 0, table.concat(ctx.problems, "; ")
	end,

	teardown = function()
		if SessionRegistry.forArena(TEST_ARENA) then
			SessionRegistry.destroy(TEST_ARENA)
		end
	end,
}
