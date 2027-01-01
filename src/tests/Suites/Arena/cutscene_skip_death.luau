--!strict

----------------------------------------------------------------------
-- cutscene_skip_death — skipping the boss's death lets the players go
----------------------------------------------------------------------
-- A real animated boss killed in an arena with no round. Nothing can be
-- skipped before the players are held; once everyone asks they are let go at
-- once, and the corpse still gets its time, for a friend who is watching.
-- How much sooner the round ends is skip_shortens_intermission's.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local C = require(ReplicatedStorage.Shared.Boss.BossDeathConstants)
local SkipBallot = require(ServerScriptService.Server.Boss.Scripts.SkipBallot)
local bossEntranceFixture = require(ServerStorage.Tests.Helpers.bossEntranceFixture)

local SPAWN_TIMEOUT_SEC = 10
local SETTLE_SEC = 0.15

local function held(player: Player): boolean
	return (player.Character :: Model):GetAttribute(Arena.START_HOLD_ATTRIBUTE) ~= nil
end

return {
	name = "cutscene_skip_death",
	timeoutSec = 30,

	setup = function(ctx: any)
		ctx.problems = {}
		ctx.fixture = bossEntranceFixture.new()
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		local fixture = ctx.fixture
		local brain = BossConfig.BOSS_TYPES.Brain :: any
		if not player or not fixture:build(player, {
			configureSpec = function(spec: any)
				spec.body = brain.body
				spec.rigName = brain.rigName
			end,
		}) then
			return
		end
		ctx.ran = true
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end

		fixture:startRound()
		fixture:waitFor(function()
			return fixture:boss() ~= nil
		end, SPAWN_TIMEOUT_SEC)
		local boss = fixture:boss()
		if not boss then
			check(false, "no boss to kill")
			return
		end
		task.wait(SETTLE_SEC)
		check(not SkipBallot.vote(player), "a vote was taken with nothing to skip")

		;(boss:FindFirstChildOfClass("Humanoid") :: Humanoid).Health = 0
		task.wait(C.HOLD_AFTER_SEC + SETTLE_SEC)
		check(held(player), "not held for the cutscene")
		check(SkipBallot.vote(player), "the vote was not taken")
		task.wait(SETTLE_SEC)
		check(not held(player), "still held after the skip")
		check(boss.Parent ~= nil, "the skip took the corpse away")
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.ran then
			return false, "no player on the server, or the arena refused them"
		end
		return #ctx.problems == 0, table.concat(ctx.problems, "; ")
	end,

	teardown = function(ctx: any)
		ctx.fixture:cleanup(ctx.player)
	end,
}
