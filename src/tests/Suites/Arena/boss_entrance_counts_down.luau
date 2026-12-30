--!strict

----------------------------------------------------------------------
-- boss_entrance_counts_down — the first boss comes a delay after the round
----------------------------------------------------------------------
-- The REAL BossService, in a throwaway arena with a boss type that has a 1 s
-- `entranceDelaySec`. The round starts: the tell goes up on the BossPoint
-- with an appear time about `delay` ahead. The boss is not there halfway
-- through, and is there about `delay` after, with the tell taken off.
--
-- NOT covered: the client drawing the countdown from the tag and attribute,
-- and the VfxBroadcast world cues (both need a client view, vfx-sfx.md).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local bossEntranceFixture = require(ServerStorage.Tests.Helpers.bossEntranceFixture)

local DELAY_SEC = 1
-- A moment for the round event to reach BossService.
local TELL_WAIT_SEC = 0.5
local HALF_DELAY_SEC = DELAY_SEC / 2
-- The boss may appear a little early or late of the delay (frame and poll
-- granularity); it may not appear at the round start, nor seconds late.
local EARLY_TOLERANCE_SEC = 0.15
local LATE_TOLERANCE_SEC = 1.0

return {
	name = "boss_entrance_counts_down",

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

		local startedAt = os.clock()
		bf:startRound()
		ctx.tellAppeared = bf:waitFor(function()
			return bf:tellUp(BossConstants.ENTRANCE_TAG)
		end, TELL_WAIT_SEC) ~= nil
		local appearAt = bf.bossPoint and bf.bossPoint:GetAttribute(BossConstants.ENTRANCE_APPEAR_AT_ATTRIBUTE)
		ctx.appearAhead = if typeof(appearAt) == "number" then (appearAt :: number) - workspace:GetServerTimeNow() else nil

		task.wait(HALF_DELAY_SEC - (os.clock() - startedAt))
		ctx.bossAtHalf = bf:boss() ~= nil

		local waited = bf:waitFor(function()
			return bf:boss() ~= nil
		end, DELAY_SEC + LATE_TOLERANCE_SEC)
		ctx.elapsed = if waited then os.clock() - startedAt else nil
		ctx.tellAfterSpawn = bf:tellUp(BossConstants.ENTRANCE_TAG)
		ctx.attributeAfterSpawn = bf.bossPoint and bf.bossPoint:GetAttribute(BossConstants.ENTRANCE_APPEAR_AT_ATTRIBUTE)
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.built then
			return false, "no player on the server, or the transfer failed"
		end
		if not ctx.tellAppeared then
			return false, "no countdown tell after the round started"
		end
		if ctx.appearAhead == nil or ctx.appearAhead <= 0 or ctx.appearAhead > DELAY_SEC then
			return false, string.format("appear time was %s s ahead, expected within (0, %d]",
				tostring(ctx.appearAhead), DELAY_SEC)
		end
		if ctx.bossAtHalf then
			return false, "the boss was already there halfway through the delay"
		end
		if ctx.elapsed == nil then
			return false, "the boss never appeared after the delay"
		end
		if ctx.elapsed < DELAY_SEC - EARLY_TOLERANCE_SEC or ctx.elapsed > DELAY_SEC + LATE_TOLERANCE_SEC then
			return false, string.format("the boss appeared %.2f s after the round started, expected about %d", ctx.elapsed, DELAY_SEC)
		end
		if ctx.tellAfterSpawn or ctx.attributeAfterSpawn ~= nil then
			return false, "the countdown tell was not taken off when the boss appeared"
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.bf then
			ctx.bf:cleanup(ctx.player)
		end
	end,
}
