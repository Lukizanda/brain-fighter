--!strict

----------------------------------------------------------------------
-- flame_cloak — running through the boss, and into a rival
----------------------------------------------------------------------
-- Real casts through `CastPipeline`, one lane each. The numbers are the plan's
-- (wiki/design/flame-cloak.md), written out here on purpose.
--
--   passes   10% for each run through the boss, twice a cast; staying inside
--            counts once; a jump over it does not count
--   speed    double, and 12 studs of jump; a slow takes half of that, a melt
--            gives it back; all of it back to normal at the end, and on death
--   out      ends inside the boss: put outside, on the floor, unhurt
--   late     running in as it ends: put out as well
--   again    cast again inside the boss: no free hit
--   duel     one ram for 40 ends it; 15 through one Shield tap; 3 s
--   round    gone with its round
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BotDuelTags = require(ReplicatedStorage.Shared.BotDuel.BotDuelTags)
local C = require(ReplicatedStorage.Shared.Skills.FlameCloakConstants)
local DamageBasis = require(ReplicatedStorage.Shared.Health.DamageBasis)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local SkillBuffs = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillEffects = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local CastPipeline = require(ServerScriptService.Server.SpellCast.CastPipeline)
local EnergyLedger = require(ServerScriptService.Server.Economy.EnergyLedger)

local roundEndedEvent = ServerScriptService.Server.GameMode.Events.RoundEnded :: BindableEvent

local ACTOR_ID = -2000061
local ORIGIN = Vector3.new(-1600, 900, -900)
local LANE_STUDS = 120
local FLOOR_SIZE = Vector3.new(100, 1, 100)
local HIP_HEIGHT = 2
local STAND_HEIGHT = 3
local SETTLE_SEC = 0.3
local HEALTH = 1000
local BASIS = 100
local COST = 10

local WALK_SPEED, FAST = 16, 32
local JUMP, HIGH = 7.2, 12
local PASS_DAMAGE = 10
local RAM_DAMAGE = 40
local SHIELD_TAP = 25
local BOSS_SEC = 5
local DUEL_SEC = 3
local SLACK_SEC = 0.3
local TOLERANCE = 0.01

-- Either side of the boss, and how far a runner moves in one frame.
local OUTSIDE = 14
local STRIDE = 2
local OVER = Vector3.new(0, 12, 0)
-- Just short of touching the boss, and running in.
local BRINK = 7
local LINGER_SEC = 0.3

local DUEL, BOSS = "PvPDuel", "PvEBoss"

type Rig = { model: Model, humanoid: Humanoid, root: BasePart }
type Lane = { arenaId: string, at: Vector3, runner: Rig, target: Rig, castAt: number }
type Ctx = { made: { Instance }, problems: { string } }

return {
	name = "flame_cloak",

	setup = function(ctx: Ctx)
		ctx.made = {}
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end
		local function keep(instance: Instance)
			instance.Parent = workspace
			table.insert(ctx.made, instance)
		end
		local function rig(name: string, at: Vector3, arenaId: string, tag: string?, anchored: boolean): Rig
			local model = Instance.new("Model")
			model.Name = name
			model:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
			model:SetAttribute(HealthConstants.MAX_HEALTH_ATTRIBUTE, HEALTH)
			local humanoid = Instance.new("Humanoid")
			humanoid.MaxHealth = HEALTH
			humanoid.Health = HEALTH
			humanoid.WalkSpeed = WALK_SPEED
			humanoid.UseJumpPower = false
			humanoid.JumpHeight = JUMP
			humanoid.HipHeight = HIP_HEIGHT
			humanoid.Parent = model
			local root = Instance.new("Part")
			root.Name = "HumanoidRootPart"
			root.Size = Vector3.new(2, 2, 1)
			root.Anchored = anchored
			root.Position = at
			root.Parent = model
			model.PrimaryPart = root
			DamageBasis.set(model, BASIS)
			if tag then
				CollectionService:AddTag(model, tag)
			end
			keep(model)
			return { model = model, humanoid = humanoid, root = root }
		end
		local laneCount = 0
		local function lane(name: string, mode: string, loose: boolean?): Lane
			local arenaId = "FlameCloak_" .. name
			local at = ORIGIN + Vector3.new(laneCount * LANE_STUDS, 0, 0)
			laneCount += 1
			local slot = Instance.new("Model")
			slot:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
			slot:SetAttribute(Arena.MODE_ATTRIBUTE, mode)
			CollectionService:AddTag(slot, Arena.SLOT_TAG)
			keep(slot)
			local floor = Instance.new("Part")
			floor.Anchored = true
			floor.Size = FLOOR_SIZE
			floor.Position = at - Vector3.yAxis * (STAND_HEIGHT + FLOOR_SIZE.Y / 2)
			keep(floor)
			local tag = if mode == BOSS then SkillConstants.BOSS_TAG else HealthConstants.DAMAGEABLE_TAG
			return {
				arenaId = arenaId,
				at = at,
				runner = rig("CloakRunner", at + Vector3.zAxis * OUTSIDE, arenaId, nil, not loose),
				target = rig("CloakTarget", at, arenaId, tag, true),
				castAt = 0,
			}
		end
		local function cast(l: Lane)
			EnergyLedger.devSetCeiling(ACTOR_ID, "red", COST)
			local ok, reason = CastPipeline.cast(ACTOR_ID, l.runner.model, "red", 2, nil, nil)
			l.castAt = os.clock()
			check(ok, l.arenaId .. " refused: " .. tostring(reason))
		end
		-- Runs in a straight line to `z` from the lane's middle, a stride a frame.
		local function runTo(l: Lane, z: number, lift: Vector3?)
			local up = lift or Vector3.zero
			local from = l.runner.root.Position.Z - l.at.Z
			local way = math.sign(z - from)
			while from ~= z do
				from = if math.abs(z - from) <= STRIDE then z else from + way * STRIDE
				l.runner.model:PivotTo(CFrame.new(l.at + Vector3.zAxis * from + up))
				task.wait()
			end
			task.wait()
			task.wait()
		end
		local function lost(l: Lane): number
			return HEALTH - l.target.humanoid.Health
		end
		local function cloaked(l: Lane): boolean
			return l.runner.model:GetAttribute(SkillConstants.CLOAKED_ATTRIBUTE) == true
		end
		local function expectLost(l: Lane, want: number, when: string)
			check(math.abs(lost(l) - want) <= TOLERANCE, string.format("%s: lost %.2f, not %.2f", when, lost(l), want))
		end
		local function expectGait(l: Lane, speed: number, jump: number, when: string)
			local h = l.runner.humanoid
			check(h.WalkSpeed == speed and math.abs(h.JumpHeight - jump) <= TOLERANCE,
				string.format("%s: speed %.1f jump %.1f, not %.1f and %.1f", when, h.WalkSpeed, h.JumpHeight, speed, jump))
		end
		local function waitUntil(at: number)
			task.wait(math.max(0, at - os.clock()))
		end

		local passes, over, slowed = lane("passes", BOSS), lane("over", BOSS), lane("slowed", BOSS)
		local out, again = lane("out", BOSS, true), lane("again", BOSS)
		local late = lane("late", BOSS, true)
		local dies, round = lane("dies", BOSS), lane("round", BOSS)
		local ram, shielded, misses = lane("ram", DUEL), lane("shielded", DUEL), lane("misses", DUEL)
		task.wait(SETTLE_SEC)

		-- Passes.
		cast(passes)
		check(cloaked(passes), "no cloak on the caster")
		expectGait(passes, FAST, HIGH, "cloaked")
		runTo(passes, -OUTSIDE)
		expectLost(passes, PASS_DAMAGE, "one pass")
		runTo(passes, 0)
		task.wait(LINGER_SEC)
		expectLost(passes, PASS_DAMAGE * 2, "staying inside")
		runTo(passes, OUTSIDE)
		runTo(passes, -OUTSIDE)
		expectLost(passes, PASS_DAMAGE * 2, "a third pass")
		check(passes.runner.humanoid.Health == HEALTH, "the runner was hurt")

		-- Over its head.
		cast(over)
		over.runner.model:PivotTo(CFrame.new(over.at + Vector3.zAxis * OUTSIDE + OVER))
		runTo(over, -OUTSIDE, OVER)
		expectLost(over, 0, "a jump over it")

		-- Slow, freeze and melt under it.
		cast(slowed)
		SkillEffects.apply({ kind = "freeze", durationSec = BOSS_SEC } :: any, slowed.runner.humanoid)
		check(slowed.runner.humanoid.WalkSpeed == 0, "a freeze did not stop it")
		SkillEffects.melt(slowed.runner.model)
		expectGait(slowed, FAST, HIGH, "melted")
		-- As a duelist, which a chill slows instead of freezing.
		CollectionService:AddTag(slowed.runner.model, BotDuelTags.RIG_TAG)
		SkillEffects.apply({ kind = "chill", durationSec = BOSS_SEC } :: any, slowed.runner.humanoid)
		expectGait(slowed, FAST * SkillConstants.CHILL_WALK_SPEED_FACTOR, HIGH, "slowed")
		SkillEffects.melt(slowed.runner.model)
		expectGait(slowed, FAST, HIGH, "slow melted")

		-- Its round ends, its caster dies.
		cast(round)
		cast(dies)
		roundEndedEvent:Fire(nil, nil, round.arenaId)
		dies.runner.humanoid.Health = 0
		task.wait(SETTLE_SEC)
		check(not cloaked(round), "a cloak outlived its round")
		expectGait(round, WALK_SPEED, JUMP, "round over")
		check(not cloaked(dies), "a cloak outlived its caster")

		-- Cast again inside.
		cast(again)
		runTo(again, 0)
		expectLost(again, PASS_DAMAGE, "before casting again")
		cast(again)
		task.wait(LINGER_SEC)
		expectLost(again, PASS_DAMAGE, "cast again inside")
		check(cloaked(again), "casting again ended the cloak")
		runTo(again, OUTSIDE)
		runTo(again, 0)
		expectLost(again, PASS_DAMAGE * 2, "a pass after casting again")

		-- Put out. It runs in toward -Z, stops just past the middle, and waits.
		cast(out)
		runTo(out, -1)
		local healthInside = out.runner.humanoid.Health
		check(out.runner.root:FindFirstChild(C.PASS_THROUGH_NAME) ~= nil, "the boss is solid to its runner")
		waitUntil(out.castAt + BOSS_SEC - SLACK_SEC)
		check(cloaked(out), "the cloak ended early")
		check((out.runner.root.Position - out.at).Magnitude < C.BOSS_HALF_WIDTH_STUDS, "the runner was out before the end")

		-- Held at the brink with a run's speed on it until its cloak ends.
		cast(late)

		-- A rival, met once.
		cast(ram)
		runTo(ram, 0)
		expectLost(ram, RAM_DAMAGE, "a ram")
		check(not cloaked(ram), "a ram did not end the cloak")
		expectGait(ram, WALK_SPEED, JUMP, "after a ram")
		SkillBuffs.grantShield(shielded.target.humanoid, SHIELD_TAP)
		cast(shielded)
		runTo(shielded, 0)
		expectLost(shielded, RAM_DAMAGE - SHIELD_TAP, "a ram into a Shield")
		cast(misses)

		waitUntil(out.castAt + BOSS_SEC + C.EJECT_GRACE_SEC + SLACK_SEC)
		check(not cloaked(out), "the cloak did not end")
		local offset = out.runner.root.Position - out.at
		local across = Vector3.new(offset.X, 0, offset.Z).Magnitude
		check(across >= C.BOSS_HALF_WIDTH_STUDS + C.RUNNER_HALF_WIDTH_STUDS, string.format("still %.1f studs from the boss's middle", across))
		check(offset.Z < 0, "it was not put out the way it ran")
		check(math.abs(offset.Y) < 1, string.format("it is %.1f studs off the floor", offset.Y))
		check(out.runner.humanoid.Health == healthInside, "being put out hurt")
		check(out.runner.root:FindFirstChild(C.PASS_THROUGH_NAME) == nil, "the boss stayed open to it")
		expectGait(out, WALK_SPEED, JUMP, "after the end")

		waitUntil(misses.castAt + DUEL_SEC - SLACK_SEC)
		check(cloaked(misses), "a duel's cloak ended early")
		waitUntil(misses.castAt + DUEL_SEC + SLACK_SEC)
		check(not cloaked(misses), "a duel's cloak lasts longer than 3 s")

		while cloaked(late) and os.clock() - late.castAt < BOSS_SEC + SLACK_SEC do
			late.runner.model:PivotTo(CFrame.new(late.at + Vector3.zAxis * BRINK))
			late.runner.root.AssemblyLinearVelocity = -Vector3.zAxis * FAST
			task.wait()
		end
		task.wait(C.EJECT_GRACE_SEC)
		local lateBy = (late.runner.root.Position - late.at) * Vector3.new(1, 0, 1)
		check(lateBy.Magnitude >= C.BOSS_HALF_WIDTH_STUDS + C.RUNNER_HALF_WIDTH_STUDS,
			string.format("running in at the end, it was left %.1f studs from the boss's middle", lateBy.Magnitude))
	end,

	teardown = function(ctx: Ctx)
		for _, instance in ctx.made do
			instance:Destroy()
		end
		EnergyLedger.forget(ACTOR_ID)
		CastPipeline.forget(ACTOR_ID)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, "two passes, one ram, put out of the boss, and back to normal"
	end,
}
