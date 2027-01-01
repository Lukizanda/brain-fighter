--!strict

----------------------------------------------------------------------
-- boss_death_is_watched — what the server does while a boss's death plays
----------------------------------------------------------------------
-- Kills a real animated boss through its Humanoid, in an arena with no round.
-- It must be stamped and pinned, stay past its burst and then go; the player
-- must be unhurt by a hit that lands after it, be held, and be let go when the
-- cutscene ends; and the next boss must not appear over it. A boss without the
-- animated body does none of that and goes on its configured delay.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local C = require(ReplicatedStorage.Shared.Boss.BossDeathConstants)
local Protection = require(ReplicatedStorage.Shared.Health.Protection)
local applyDamage = require(ServerScriptService.Server.Health.Scripts.HealthService.applyDamage)
local bossEntranceFixture = require(ServerStorage.Tests.Helpers.bossEntranceFixture)

local SPAWN_TIMEOUT_SEC = 10
local RESPAWN_SEC = 1
local HIT_DAMAGE = 30
local HIT_CAUSE = "BossDeathTest"
local SLACK_SEC = 0.4
-- Enough for the Died handler and its deferred signals.
local SETTLE_SEC = 0.15

local function held(player: Player): boolean
	return (player.Character :: Model):GetAttribute(Arena.START_HOLD_ATTRIBUTE) ~= nil
end

local function kill(boss: Model): number
	(boss:FindFirstChildOfClass("Humanoid") :: Humanoid).Health = 0
	return os.clock()
end

return {
	name = "boss_death_is_watched",
	timeoutSec = 60,

	setup = function(ctx: any)
		ctx.problems = {}
		ctx.fixture = bossEntranceFixture.new()
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		if not player then
			return
		end
		local fixture = ctx.fixture
		local brain = BossConfig.BOSS_TYPES.Brain :: any
		local useBrain = true
		local function configure(spec: any)
			spec.respawnDelaySec = RESPAWN_SEC
			if useBrain then
				spec.body = brain.body
				spec.rigName = brain.rigName
			end
		end
		if not fixture:build(player, { configureSpec = configure }) then
			return
		end
		ctx.ran = true
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end
		local function waitUntil(at: number)
			task.wait(math.max(0, at - os.clock()))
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

		local humanoid = (player.Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
		local root = boss:FindFirstChild("HumanoidRootPart") :: BasePart
		-- Arriving protects the player too; this is about the death.
		Protection.clear(player.Character :: Model)
		local killedAt = kill(boss)
		task.wait(SETTLE_SEC)
		local stamp = boss:GetAttribute(C.DIED_AT_ATTRIBUTE)
		check(typeof(stamp) == "number" and math.abs(workspace:GetServerTimeNow() - stamp) < SLACK_SEC, "its death is not stamped")
		check(root.Anchored, "the corpse is not pinned")

		local healthBefore = humanoid.Health
		applyDamage.process({ targetHumanoid = humanoid, baseDamage = HIT_DAMAGE, cause = HIT_CAUSE } :: any)
		check(humanoid.Health == healthBefore, "the player was hurt after the boss died")

		waitUntil(killedAt + C.HOLD_AFTER_SEC + SLACK_SEC)
		check(held(player), "the player is not held for the cutscene")
		waitUntil(killedAt + C.BURST_AT_SEC + SLACK_SEC)
		check(boss.Parent ~= nil, "the corpse went before it burst")
		waitUntil(killedAt + C.CORPSE_SEC + SLACK_SEC)
		check(boss.Parent == nil, "the corpse is still there")
		waitUntil(killedAt + C.END_SEC - SLACK_SEC)
		check(held(player), "the player was let go before the cutscene ended")
		check(fixture:boss() == nil, "the next boss came during the cutscene")
		waitUntil(killedAt + C.END_SEC + SLACK_SEC / 2)
		check(not held(player), "the player was never let go")

		-- The next one, as a boss without the animated body.
		useBrain = false
		fixture:endRound()
		task.wait(SETTLE_SEC)
		local left = fixture:boss()
		if left then
			left:Destroy()
		end
		local spec: any = (BossConfig.BOSS_TYPES :: any)[fixture.bossPoint:GetAttribute("BossType")]
		spec.body = (BossConfig.BOSS_TYPES.Wizard :: any).body
		spec.rigName = (BossConfig.BOSS_TYPES.Wizard :: any).rigName
		fixture:startRound()
		fixture:waitFor(function()
			return fixture:boss() ~= nil
		end, SPAWN_TIMEOUT_SEC)
		local plain = fixture:boss()
		if not plain then
			check(false, "no plain boss to kill")
			return
		end
		task.wait(SETTLE_SEC)
		killedAt = kill(plain)
		waitUntil(killedAt + C.HOLD_AFTER_SEC + SLACK_SEC)
		check(plain:GetAttribute(C.DIED_AT_ATTRIBUTE) == nil, "a plain boss has a cutscene")
		check(not held(player), "a plain boss's death holds the player")
		local nextCame = fixture:waitFor(function()
			local boss2 = fixture:boss()
			return boss2 ~= nil and boss2 ~= plain
		end, RESPAWN_SEC + SLACK_SEC)
		check(nextCame ~= nil, "a plain boss's respawn waited for a cutscene it has not got")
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
