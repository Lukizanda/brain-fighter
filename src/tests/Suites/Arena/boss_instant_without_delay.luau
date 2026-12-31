--!strict

----------------------------------------------------------------------
-- boss_instant_without_delay — no entrance delay spawns the boss at once
----------------------------------------------------------------------
-- The REAL BossService in a throwaway arena, with a boss type that has no
-- `entranceDelaySec`: the boss spawns as the round starts and no entrance
-- tell goes up.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local BossEntranceConstants = require(ReplicatedStorage.Shared.Boss.BossEntranceConstants)
local bossEntranceFixture = require(ServerStorage.Tests.Helpers.bossEntranceFixture)

-- The spawn is one event hop away.
local SPAWN_WAIT_SEC = 1.5

return {
	name = "boss_instant_without_delay",

	setup = function(ctx: any)
		ctx.bf = bossEntranceFixture.new()
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		if not player then
			return
		end
		local bf = ctx.bf
		ctx.built = bf:build(player, { entranceDelaySec = nil })
		if not ctx.built then
			return
		end
		bf:startRound()
		ctx.spawned = bf:waitFor(function()
			return bf:boss() ~= nil
		end, SPAWN_WAIT_SEC) ~= nil
		ctx.tell = bf:tellUp(BossEntranceConstants.TAG)
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.built then
			return false, "no player on the server, or the transfer failed"
		end
		if not ctx.spawned then
			return false, string.format("no boss within %.1f s of the round starting", SPAWN_WAIT_SEC)
		end
		if ctx.tell then
			return false, "an entrance tell went up though no entrance applies"
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.bf then
			ctx.bf:cleanup(ctx.player)
		end
	end,
}
