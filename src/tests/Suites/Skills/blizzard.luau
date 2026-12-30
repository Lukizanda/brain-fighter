--!strict

----------------------------------------------------------------------
-- blizzard — the storm, in a duel and on a boss
----------------------------------------------------------------------
-- Real casts through `CastPipeline`, one arena each, all on one clock and
-- watched every frame. The numbers are the plan's (wiki/design/pvp-spells.md),
-- written out here on purpose.
--
--   duel    lands where the target stood; harmless for 0.6 s; 8 a second for
--           those who stay; leaving ends the damage at once and the slow 1 s
--           later; cover is no help; a shield that holds the ticks stops the
--           slow; two at once hurt twice but slow no longer
--   boss    frozen and weakened after 1 s inside, once per storm, no damage;
--           not under refreeze protection, and not twice by two storms
--   always  never a teammate; gone with its caster, its round or its arena
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BotDuelTags = require(ReplicatedStorage.Shared.BotDuel.BotDuelTags)
local DamageBasis = require(ReplicatedStorage.Shared.Health.DamageBasis)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local SkillBuffs = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillDelivery = require(ReplicatedStorage.Shared.Skills.SkillDelivery)
local SkillEffects = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local Storm = require(ReplicatedStorage.Shared.Skills.Storm)
local StormConstants = require(ReplicatedStorage.Shared.Skills.StormConstants)
local ArenaLifecycle = require(ServerScriptService.Server.Arena.ArenaLifecycle)
local CastPipeline = require(ServerScriptService.Server.SpellCast.CastPipeline)
local EnergyLedger = require(ServerScriptService.Server.Economy.EnergyLedger)

local roundEndedEvent = ServerScriptService.Server.GameMode.Events.RoundEnded :: BindableEvent

local ACTOR_ID = -2000041
local ORIGIN = Vector3.new(-600, 900, 600)
local LANE_STUDS = 60
local TARGET_OFFSET = Vector3.new(0, 0, 40)
local FLOOR_SIZE = Vector3.new(50, 1, 120)
local COVER_OFFSET = Vector3.new(0, 1, 28)
local COVER_SIZE = Vector3.new(24, 8, 4)
local ROOT_HEIGHT = 3
local SETTLE_SEC = 0.2
local FULL_HEALTH = 100
local WALK_SPEED = 16
-- Out of the ring, still on the floor and in the lane.
local STEP_OUT = Vector3.new(12, 0, 0)
-- Inside it, near the edge.
local NEAR_EDGE = Vector3.new(9.5, 0, 0)

local WARN_SEC = 0.6
local STORM_SEC = 4.6
local TICK_DAMAGE = 4
local TICKS = 8
local SLOW_AFTER_SEC = 1
local DWELL_SEC = 1
local FREEZE_SEC = 5
-- A couple of slow frames.
local FRAME_SLACK_SEC = 0.12
local LEAVE_AT_SEC = 1.75
-- Short of the dwell.
local BOSS_LEAVES_AT_SEC = 0.8
local SECOND_CAST_AT_SEC = 2
local PROTECTED_LEAD_SEC = 0.6
local WATCH_SEC = 7
local BIG_SHIELD = 100

local DUEL, BOSS = "PvPDuel", "PvEBoss"

type Lane = {
	name: string, arenaId: string,
	caster: Model, target: Model, humanoid: Humanoid, stoodAt: Vector3,
	hurtAt: { number }, health: number,
	slowedAt: number?, slowEndedAt: number?,
	frozenAt: number?, thawedAt: number?, freezes: number,
}

type Ctx = {
	player: Player?,
	made: { Instance },
	connections: { RBXScriptConnection },
	problems: { string },
}

return {
	name = "blizzard",

	setup = function(ctx: Ctx)
		ctx.made = {}
		ctx.connections = {}
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end
		local function near(got: number?, want: number): boolean
			return got ~= nil and math.abs(got - want) <= FRAME_SLACK_SEC
		end
		local function keep(instance: Instance)
			instance.Parent = workspace
			table.insert(ctx.made, instance)
		end
		local function block(size: Vector3, at: Vector3)
			local part = Instance.new("Part")
			part.Anchored = true
			part.Size = size
			part.Position = at
			keep(part)
		end
		local function rig(at: Vector3, arenaId: string, tag: string?): (Model, Humanoid)
			local model = Instance.new("Model")
			model.Name = "BlizzardRig"
			model:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
			local humanoid = Instance.new("Humanoid")
			humanoid.WalkSpeed = WALK_SPEED
			humanoid.Parent = model
			local root = Instance.new("Part")
			root.Name = "HumanoidRootPart"
			root.Anchored = true
			root.CanCollide = false
			root.Position = at
			root.Parent = model
			model.PrimaryPart = root
			model:SetAttribute(HealthConstants.MAX_HEALTH_ATTRIBUTE, FULL_HEALTH)
			DamageBasis.set(model, FULL_HEALTH)
			if tag then
				CollectionService:AddTag(model, HealthConstants.DAMAGEABLE_TAG)
				CollectionService:AddTag(model, tag)
			end
			keep(model)
			return model, humanoid
		end

		local lanes: { [string]: Lane } = {}
		local count = 0
		local function lane(name: string, mode: string, tag: string): Lane
			local arenaId = "Blizzard_" .. name
			local slot = Instance.new("Model")
			slot:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
			slot:SetAttribute(Arena.MODE_ATTRIBUTE, mode)
			CollectionService:AddTag(slot, Arena.SLOT_TAG)
			keep(slot)
			local at = ORIGIN + Vector3.new(count * LANE_STUDS, 0, 0)
			count += 1
			block(FLOOR_SIZE, at + TARGET_OFFSET / 2 - Vector3.new(0, ROOT_HEIGHT + FLOOR_SIZE.Y / 2, 0))
			local caster = rig(at, arenaId, nil)
			local target, humanoid = rig(at + TARGET_OFFSET, arenaId, tag)
			local made: Lane = {
				name = name, arenaId = arenaId, caster = caster, target = target, humanoid = humanoid,
				stoodAt = at + TARGET_OFFSET, hurtAt = {}, health = FULL_HEALTH, freezes = 0,
			}
			lanes[name] = made
			return made
		end
		local function markers(of: Lane): { BasePart }
			local found: { BasePart } = {}
			for _, marker in CollectionService:GetTagged(StormConstants.TAG) do
				if marker:IsA("BasePart") and marker:IsDescendantOf(workspace)
					and (marker.Position - of.stoodAt).Magnitude < LANE_STUDS / 2 then
					table.insert(found, marker)
				end
			end
			return found
		end
		local cost = SpellRegistry.getSpell("blue", 3).cost
		local function cast(of: Lane)
			EnergyLedger.devSetCeiling(ACTOR_ID, "blue", cost)
			local ok, reason = CastPipeline.cast(ACTOR_ID, of.caster, "blue", 3, of.target, nil)
			check(ok, of.name .. " refused: " .. tostring(reason))
		end
		local function move(of: Lane, offset: Vector3)
			of.target:PivotTo(CFrame.new(of.stoodAt + offset))
		end

		local rigTag, bossTag, npcTag = BotDuelTags.RIG_TAG, SkillConstants.BOSS_TAG, "NPC"
		for _, name in { "stays", "steps_away", "edge", "leaves", "covered", "shielded", "melted", "double", "caster_dies", "round_ends", "arena_closes" } do
			lane(name, DUEL, rigTag)
		end
		for _, name in { "boss", "boss_leaves", "boss_protected", "boss_double" } do
			lane(name, BOSS, bossTag)
		end
		-- No refreeze protection of its own, so only the storm can stop a second.
		lane("npc_once", BOSS, npcTag)
		block(COVER_SIZE, (lanes.covered.caster.PrimaryPart :: BasePart).Position + COVER_OFFSET)
		SkillBuffs.grantShield(lanes.shielded.humanoid, BIG_SHIELD)
		task.wait(SETTLE_SEC)

		-- A predicted run places nothing.
		SkillDelivery.deliver(SpellRegistry.getSpell("blue", 3).duelSkill :: any, {
			origin = CFrame.new(ORIGIN), source = lanes.stays.caster, target = lanes.stays.target, mode = "predicted",
		} :: any)
		check(#markers(lanes.stays) == 0, "the predicted run placed a storm")
		check(not SkillDelivery.canDeliver(SpellRegistry.getSpell("blue", 3).skill, nil).ok, "a storm with no target was allowed")

		-- Its freeze ends at once, which starts the protection.
		SkillEffects.apply({ kind = "freeze", durationSec = PROTECTED_LEAD_SEC / 2 } :: any, lanes.boss_protected.humanoid)
		task.wait(PROTECTED_LEAD_SEC)
		check(SkillEffects.refusesFreeze(lanes.boss_protected.humanoid), "no protection after a freeze")

		local startedAt = os.clock()
		for _, each in lanes do
			cast(each)
		end
		cast(lanes.double)
		for name, each in lanes do
			local found = markers(each)
			check(#found == (if name == "double" then 2 else 1), name .. ": " .. #found .. " storms")
			local at = found[1] and found[1].Position
			check(at and (at - (each.stoodAt - Vector3.new(0, ROOT_HEIGHT, 0))).Magnitude < 0.1,
				name .. ": not on the floor under the target: " .. tostring(at))
		end
		move(lanes.steps_away, STEP_OUT)
		move(lanes.edge, NEAR_EDGE)

		-- What changed on each target, and when.
		table.insert(ctx.connections, RunService.Heartbeat:Connect(function()
			local at = os.clock() - startedAt
			for _, each in lanes do
				local health = each.humanoid.Health
				if health < each.health then
					table.insert(each.hurtAt, at)
					each.health = health
				end
				local slowed = SkillEffects.isChilled(each.humanoid)
				if slowed then
					each.slowedAt = each.slowedAt or at
					each.slowEndedAt = nil
				elseif each.slowedAt and not each.slowEndedAt then
					each.slowEndedAt = at
				end
				local frozen = SkillEffects.isFrozen(each.humanoid)
				if frozen and (each.freezes == 0 or each.thawedAt) then
					each.freezes += 1
					each.frozenAt = at
					each.thawedAt = nil
				elseif not frozen and each.frozenAt and not each.thawedAt then
					each.thawedAt = at
				end
			end
		end))
		local function waitUntil(sec: number)
			while os.clock() - startedAt < sec do
				task.wait()
			end
		end

		-- A teammate: the player's own cast, on somebody the arena says is one.
		local character = ctx.player and ctx.player.Character
		if character then
			local mate, mateHumanoid = rig(ORIGIN - Vector3.new(LANE_STUDS, 0, 0), "Blizzard_mates", nil)
			local foe, foeHumanoid = rig(ORIGIN - Vector3.new(LANE_STUDS, 0, 2), "Blizzard_mates", nil)
			local struck: { [Humanoid]: number } = {}
			local storm = Storm.launch(SpellRegistry.getSpell("blue", 3).duelSkill :: any, {
				origin = CFrame.new(ORIGIN), source = character, mode = "authoritative",
			} :: any, (mate.PrimaryPart :: BasePart).Position, {
				hittables = function(): any
					return {
						{ model = mate, hum = mateHumanoid, hrp = mate.PrimaryPart, player = ctx.player },
						{ model = foe, hum = foeHumanoid, hrp = foe.PrimaryPart },
					}
				end,
				applyImpact = function(humanoid: Humanoid): any
					struck[humanoid] = (struck[humanoid] or 0) + 1
					return { ok = true }
				end,
			})
			waitUntil(BOSS_LEAVES_AT_SEC)
			move(lanes.boss_leaves, STEP_OUT)
			waitUntil(WARN_SEC + 0.6)
			check(struck[mateHumanoid] == nil, "a teammate was struck")
			check((struck[foeHumanoid] or 0) >= 1, "the teammate check struck nobody at all")
			storm:Destroy()
		else
			check(false, "no player character")
		end

		waitUntil(1.4)
		check(lanes.boss.humanoid.WalkSpeed == 0 and SkillBuffs.hasBuff(lanes.boss.target, "damageAmp"),
			"the boss is not frozen and weakened")
		check(not SkillBuffs.hasBuff(lanes.stays.target, "damageAmp"), "a duelist was weakened")
		check(lanes.stays.humanoid.WalkSpeed == WALK_SPEED * SkillConstants.CHILL_WALK_SPEED_FACTOR, "no half speed inside")
		SkillEffects.melt(lanes.npc_once.humanoid)

		waitUntil(LEAVE_AT_SEC)
		local gone = {
			caster_dies = function()
				(lanes.caster_dies.caster:FindFirstChildOfClass("Humanoid") :: Humanoid).Health = 0
			end,
			round_ends = function()
				roundEndedEvent:Fire(nil, nil, lanes.round_ends.arenaId)
			end,
			arena_closes = function()
				ArenaLifecycle.closing(lanes.arena_closes.arenaId)
			end,
		} :: { [string]: () -> () }
		for _, stop in gone do
			stop()
		end
		move(lanes.leaves, STEP_OUT)
		-- Out before the next tick, and thawed: nothing may slow it again.
		move(lanes.melted, STEP_OUT)
		SkillEffects.melt(lanes.melted.humanoid)
		task.wait(FRAME_SLACK_SEC)
		for name in gone do
			check(#markers(lanes[name]) == 0, name .. ": the storm is still there")
		end
		check(not SkillEffects.isChilled(lanes.melted.humanoid), "leaving brought a melted slow back")

		waitUntil(SECOND_CAST_AT_SEC)
		cast(lanes.boss_double)

		waitUntil(STORM_SEC - 0.1)
		check(#markers(lanes.stays) == 1, "the storm left early")
		waitUntil(STORM_SEC + FRAME_SLACK_SEC)
		for name, each in lanes do
			if name ~= "boss_double" then
				check(#markers(each) == 0, name .. ": the storm outlived its time")
			end
		end
		waitUntil(WATCH_SEC)

		-- Duel.
		for _, name in { "stays", "edge", "covered" } do
			local each = lanes[name]
			check(near(each.hurtAt[1], WARN_SEC), string.format("%s: first hurt at %s", name, tostring(each.hurtAt[1])))
			check(#each.hurtAt == TICKS and FULL_HEALTH - each.health == TICKS * TICK_DAMAGE,
				string.format("%s: %d hits for %.1f", name, #each.hurtAt, FULL_HEALTH - each.health))
			check(near(each.slowEndedAt, STORM_SEC + SLOW_AFTER_SEC),
				string.format("%s: the slow ended at %s", name, tostring(each.slowEndedAt)))
		end
		check(#lanes.steps_away.hurtAt == 0 and not lanes.steps_away.slowedAt, "it followed a target that stepped away")
		for _, name in { "leaves", "caster_dies", "round_ends", "arena_closes" } do
			local each = lanes[name]
			local last = each.hurtAt[#each.hurtAt]
			check(#each.hurtAt > 0 and last <= LEAVE_AT_SEC, string.format("%s: last hurt at %s", name, tostring(last)))
			check(near(each.slowEndedAt, LEAVE_AT_SEC + SLOW_AFTER_SEC),
				string.format("%s: the slow ended at %s", name, tostring(each.slowEndedAt)))
		end
		local shielded = lanes.shielded
		check(#shielded.hurtAt == 0 and not shielded.slowedAt, "a held tick hurt or slowed")
		check(SkillBuffs.getShield(shielded.humanoid) == BIG_SHIELD - TICKS * TICK_DAMAGE,
			"shield left: " .. SkillBuffs.getShield(shielded.humanoid))
		check(FULL_HEALTH - lanes.double.health == 2 * TICKS * TICK_DAMAGE, "two storms: health " .. lanes.double.health)
		check(near(lanes.double.slowEndedAt, STORM_SEC + SLOW_AFTER_SEC),
			"two storms: the slow ended at " .. tostring(lanes.double.slowEndedAt))

		-- Boss.
		for _, name in { "boss", "boss_leaves", "boss_protected", "boss_double", "npc_once" } do
			check(#lanes[name].hurtAt == 0 and not lanes[name].slowedAt, name .. ": hurt or slowed")
		end
		for _, name in { "boss", "boss_double" } do
			local each = lanes[name]
			check(each.freezes == 1 and near(each.frozenAt, DWELL_SEC) and near(each.thawedAt, DWELL_SEC + FREEZE_SEC),
				string.format("%s: %d freezes, %s to %s", name, each.freezes, tostring(each.frozenAt), tostring(each.thawedAt)))
		end
		check(lanes.boss_leaves.freezes == 0, "a boss that left early was frozen")
		check(lanes.npc_once.freezes == 1, "one storm froze an NPC " .. lanes.npc_once.freezes .. " times")
		local protected = lanes.boss_protected
		-- The protection runs from the first freeze's end, before the cast.
		local protectionEnd = SkillConstants.BOSS_FREEZE_IMMUNITY_SEC - PROTECTED_LEAD_SEC / 2
		check(protected.freezes == 1 and near(protected.frozenAt, protectionEnd),
			string.format("boss_protected: %d freezes, at %s", protected.freezes, tostring(protected.frozenAt)))
	end,

	teardown = function(ctx: Ctx)
		for _, connection in ctx.connections do
			connection:Disconnect()
		end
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
		return true, "warns, hurts and slows a duelist inside; freezes a boss once"
	end,
}
