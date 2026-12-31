--!strict

----------------------------------------------------------------------
-- boss_round_end_cancels — RoundEnded during the entrance takes the boss away
----------------------------------------------------------------------
-- The REAL BossService in a throwaway arena. The round starts, the
-- boss is asleep, and the round ends before it wakes. The boss goes, and past
-- the time it would have woken there is still none; the tell must be off the
-- BossPoint (a stuck one would play the cutscene in an arena with no round). Then a fresh round in the same arena
-- spawns a boss normally: the cancelled timer left
-- nothing behind that blocks the next cycle.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local BossEntranceConstants = require(ReplicatedStorage.Shared.Boss.BossEntranceConstants)
local bossEntranceFixture = require(ServerStorage.Tests.Helpers.bossEntranceFixture)

local DELAY_SEC = 1
local TELL_WAIT_SEC = 0.5
-- The round ends this long into the countdown.
local END_AFTER_SEC = 0.3
-- Past the original appear time with margin.
local PAST_APPEAR_SEC = DELAY_SEC + 0.7
local SECOND_SPAWN_WAIT_SEC = DELAY_SEC + 1.5

return {
	name = "boss_round_end_cancels",

	setup = function(ctx: any)
		ctx.bf = bossEntranceFixture.new()
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		if not player then
			return
		end
		local bf = ctx.bf
		ctx.built = bf:build(player, { entranceDelaySec = DELAY_SEC })
		if not ctx.built then
			return
		end

		bf:startRound()
		ctx.tellUp = bf:waitFor(function()
			return bf:tellUp(BossEntranceConstants.TAG)
		end, TELL_WAIT_SEC) ~= nil

		task.wait(END_AFTER_SEC)
		bf:endRound()
		task.wait(PAST_APPEAR_SEC)
		ctx.bossAfterEnd = bf:boss() ~= nil
		ctx.tellAfterEnd = bf:tellUp(BossEntranceConstants.TAG)
		ctx.attributeAfterEnd = bf.bossPoint and bf.bossPoint:GetAttribute(BossEntranceConstants.ENDS_AT_ATTRIBUTE)

		-- A fresh round: a boss as normal.
		bf:startRound()
		ctx.secondBoss = bf:waitFor(function()
			return bf:boss() ~= nil
		end, SECOND_SPAWN_WAIT_SEC) ~= nil
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.built then
			return false, "no player on the server, or the transfer failed"
		end
		if not ctx.tellUp then
			return false, "no entrance tell after the round started, so the test never reached the cancel"
		end
		if ctx.bossAfterEnd then
			return false, "a boss was there after the round ended mid-entrance"
		end
		if ctx.tellAfterEnd or ctx.attributeAfterEnd ~= nil then
			return false, "the entrance tell was left on the BossPoint after the round ended"
		end
		if not ctx.secondBoss then
			return false, "a fresh round after a cancelled entrance never spawned its boss"
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.bf then
			ctx.bf:cleanup(ctx.player)
		end
	end,
}
