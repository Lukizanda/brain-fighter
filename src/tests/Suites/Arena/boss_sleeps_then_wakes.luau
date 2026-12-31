--!strict

----------------------------------------------------------------------
-- boss_sleeps_then_wakes — the first boss is there asleep, then fights
----------------------------------------------------------------------
-- The REAL BossService, in a throwaway arena with a boss type that has a 1 s
-- entrance. The round starts: the boss is there at once, seated on its point,
-- fixed in place and safe from damage, with the tell on the BossPoint and an
-- end time about a second ahead. About a second later the tell is off and the
-- same boss is loose and can be hurt.
--
-- NOT covered: anything drawn (the poses and the cutscene need a client view).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local C = require(ReplicatedStorage.Shared.Boss.BossEntranceConstants)
local Protection = require(ReplicatedStorage.Shared.Health.Protection)
local bossEntranceFixture = require(ServerStorage.Tests.Helpers.bossEntranceFixture)

local DELAY_SEC = 1
-- A moment for the round event to reach BossService.
local TELL_WAIT_SEC = 0.5
local EARLY_TOLERANCE_SEC = 0.15
local LATE_TOLERANCE_SEC = 1
-- Off the ground by more than this is a boss about to fall.
local SEAT_TOLERANCE_STUDS = 0.5

local function rootOf(boss: Model): BasePart
	return boss:FindFirstChild("HumanoidRootPart") :: BasePart
end

return {
	name = "boss_sleeps_then_wakes",

	setup = function(ctx: any)
		ctx.bf = bossEntranceFixture.new()
		ctx.problems = {}
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		if not player then
			return
		end
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end
		local bf = ctx.bf
		ctx.built = bf:build(player, { entranceDelaySec = DELAY_SEC })
		if not ctx.built then
			return
		end

		local startedAt = os.clock()
		bf:startRound()
		local told = bf:waitFor(function()
			return bf:tellUp(C.TAG)
		end, TELL_WAIT_SEC)
		check(told, "no tell after the round started")
		local endsAt = bf.bossPoint:GetAttribute(C.ENDS_AT_ATTRIBUTE)
		local ahead = if typeof(endsAt) == "number" then endsAt - workspace:GetServerTimeNow() else -1
		check(ahead > 0 and ahead <= DELAY_SEC, "the entrance ends " .. tostring(ahead) .. " s ahead")

		local boss: Model? = bf:boss()
		check(boss, "no sleeping boss when the round started")
		if not boss then
			return
		end
		local root = rootOf(boss)
		local humanoid = boss:FindFirstChildOfClass("Humanoid") :: Humanoid
		check(root.Anchored, "the sleeping boss is not fixed in place")
		check(Protection.isActive(boss), "the sleeping boss can be hurt")
		check(typeof(boss:GetAttribute(C.AWAKE_AT_ATTRIBUTE)) == "number", "the boss does not say when it wakes")
		local ground = bf.bossPoint.Position.Y + bf.bossPoint.Size.Y / 2
		local gap = root.Position.Y - root.Size.Y / 2 - humanoid.HipHeight - ground
		check(math.abs(gap) < SEAT_TOLERANCE_STUDS, "the sleeping boss sits " .. tostring(gap) .. " studs off the ground")

		local woke = bf:waitFor(function()
			return not root.Anchored
		end, DELAY_SEC + LATE_TOLERANCE_SEC)
		local elapsed = os.clock() - startedAt
		check(woke, "the boss never woke")
		check(elapsed > DELAY_SEC - EARLY_TOLERANCE_SEC, string.format("the boss woke after only %.2f s", elapsed))
		check(bf:boss() == boss, "the boss that woke is not the one that slept")
		check(not Protection.isActive(boss), "the woken boss cannot be hurt")
		check(not bf:tellUp(C.TAG), "the tell stayed up")
		check(bf.bossPoint:GetAttribute(C.ENDS_AT_ATTRIBUTE) == nil, "the end time stayed up")
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.built then
			return false, "no player on the server, or the transfer failed"
		end
		return #ctx.problems == 0, table.concat(ctx.problems, "; ")
	end,

	teardown = function(ctx: any)
		if ctx.bf then
			ctx.bf:cleanup(ctx.player)
		end
	end,
}
