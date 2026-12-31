--!strict

----------------------------------------------------------------------
-- hunger_waits_for_spawn — nothing is eaten during the entrance hold
----------------------------------------------------------------------
-- REAL BOSS, with a 1.5 s entrance delay and a very short eat interval.
-- A block sits beside the BossPoint. While the boss sleeps the block stays put,
-- untowed; once awake it pulls it in and eats it.
----------------------------------------------------------------------

local ServerStorage = game:GetService("ServerStorage")

local bossEntranceFixture = require(ServerStorage.Tests.Helpers.bossEntranceFixture)
local hungerFixture = require(ServerStorage.Tests.Helpers.hungerFixture)

local DELAY_SEC = 1.5
local INTERVAL_SEC = 0.2
-- Generous: the block is a few studs from the BossPoint and the boss stands on it.
local RADIUS_STUDS = 40
local MARK_SEC = 0.1
local SNAP_SEC = 0.1
local REACH_STUDS = 4
local BLOCK_OFFSET = Vector3.new(12, 4, 0)
-- Several intervals, all inside the entrance.
local HOLD_OBSERVE_SEC = INTERVAL_SEC * 4
local SPAWN_TIMEOUT_SEC = DELAY_SEC + 2
local EAT_TIMEOUT_SEC = 3
local NEVER_REFILL_SEC = 600

return {
	name = "hunger_waits_for_spawn",

	setup = function(ctx: any)
		ctx.bf = bossEntranceFixture.new()
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		if not player then
			return
		end
		local bf = ctx.bf
		ctx.built = bf:build(player, {
			entranceDelaySec = DELAY_SEC,
			configureSpec = function(spec: any)
				spec.eatIntervalSec = INTERVAL_SEC
				spec.eatRadius = RADIUS_STUDS
				spec.eatMarkSec = MARK_SEC
				spec.eatSnapSec = SNAP_SEC
				spec.eatReach = REACH_STUDS
				spec.eatHealFraction = 0
			end,
		})
		if not ctx.built or not bf.bossPoint then
			return
		end
		local hf = hungerFixture.new(bf.arenaId)
		ctx.hf = hf
		local blockAt = bf.bossPoint.Position + BLOCK_OFFSET
		local pool = hf:pool({ hf:zone(blockAt) }, NEVER_REFILL_SEC)

		bf:startRound()
		task.wait(HOLD_OBSERVE_SEC)
		local boss = bf:boss()
		local root = boss and boss:FindFirstChild("HumanoidRootPart")
		ctx.asleepDuringHold = root ~= nil and root.Anchored
		ctx.keptDuringHold = hf:blockAt(pool, blockAt) ~= nil and #hf:towed(pool) == 0

		ctx.spawned = root ~= nil and bf:waitFor(function() return not root.Anchored end, SPAWN_TIMEOUT_SEC) ~= nil
		ctx.ateAfterSpawn = bf:waitFor(function()
			return hf:blockAt(pool, blockAt) == nil
		end, EAT_TIMEOUT_SEC) ~= nil
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.built then
			return false, "no player on the server, or the transfer failed"
		end
		if not ctx.asleepDuringHold then
			return false, "no boss asleep during the entrance"
		end
		if not ctx.keptDuringHold then
			return false, "a block was pulled or eaten during the entrance hold"
		end
		if not ctx.spawned then
			return false, "the boss never woke"
		end
		if not ctx.ateAfterSpawn then
			return false, "the woken boss never ate the block beside it"
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		if ctx.hf then
			ctx.hf:destroy()
		end
		if ctx.bf then
			ctx.bf:cleanup(ctx.player)
		end
	end,
}
