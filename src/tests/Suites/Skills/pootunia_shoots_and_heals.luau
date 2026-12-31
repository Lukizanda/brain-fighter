--!strict

----------------------------------------------------------------------
-- pootunia_shoots_and_heals — what one plant does in its sixteen seconds
----------------------------------------------------------------------
-- Real casts through `CastPipeline`, one arena each, on one clock. The numbers
-- are the plan's (wiki/design/pvp-spells.md), written out here on purpose.
--
--   stands    a duelist who stands still takes four bombs of 10, and
--             four beats of 3 from the cloud of each
--   walks     one who keeps walking takes none; each bomb is aimed at where
--             they were when it was fired
--   covered   cover is no help
--   close     a rival beside the plant is hit, and its caster is not
--   boss      four bombs, and at the boss, not at the nearer NPC
--   healed    the caster gets 48 in all; out of the ring, nothing
--   friends   in a boss fight a teammate is healed too; two plants heal no
--             faster than one; a duel rival is never healed; a bomb never
--             hurts a teammate
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local PootuniaConstants = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local Pootunia = require(ReplicatedStorage.Shared.Skills.Pootunia)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillDelivery = require(ReplicatedStorage.Shared.Skills.SkillDelivery)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local plantFixture = require(ServerStorage.Tests.Helpers.plantFixture)

local ORIGIN = Vector3.new(-900, 900, 1200)
local FRIENDS_ORIGIN = Vector3.new(-1100, 900, 1200)
local DUEL, BOSS = "PvPDuel", "PvEBoss"

local PLANT_SEC = 16
local FLIGHT_SEC = 1.8
local CLOUD_SEC = 4
local LANDS_AT = { 3.8, 7.8, 11.8, 15.8 }
local BOMBS = #LANDS_AT
local BLAST_STUDS = 7
local DUEL_BLAST = 10
-- With the four beats of its cloud.
local DUEL_BOMB_DAMAGE = 22
local BOSS_BOMB_DAMAGE = 4.1
local HURT_TO = 20
local HEAL_IN_ALL = 48
local WALK_SPEED = 16
local WATCH_SEC = 20
-- A couple of slow frames, and a walker's way in them.
local FRAME_SLACK_SEC = 0.15
local AIM_SLACK_STUDS = 1.5
local SLACK = 0.1
local OUT_OF_RING = Vector3.new(12, 0, 0)
local BESIDE = Vector3.new(4, 0, 0)
local NEARER = Vector3.new(6, 0, 14)
local COVER_OFFSET = Vector3.new(0, 4, 18)
local COVER_SIZE = Vector3.new(24, 14, 4)

-- The heal alone, with a short life: seven beats from 0 to 3 s.
local SHORT_SEC = 3.2
local SHORT_TICKS = 7
-- Its one bomb has landed, and its cloud not yet hurt anyone.
local SHORT_LANDED_SEC = 3.9

type Ctx = {
	player: Player?,
	stage: plantFixture.Stage?,
	connections: { RBXScriptConnection },
	problems: { string },
}

return {
	name = "pootunia_shoots_and_heals",

	setup = function(ctx: Ctx)
		ctx.connections = {}
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end
		local stage = plantFixture.open(ORIGIN)
		ctx.stage = stage
		local stands = stage:lane("stands", DUEL)
		local walks = stage:lane("walks", DUEL)
		local covered = stage:lane("covered", DUEL)
		local close = stage:lane("close", DUEL)
		local boss = stage:lane("boss", BOSS, SkillConstants.BOSS_TAG)
		local away = stage:lane("away", DUEL)
		local rivalBeside = stage:lane("rival_beside", DUEL)
		stage:block(COVER_SIZE, covered.at + COVER_OFFSET)
		local bystander = stage:rig(boss.at + NEARER, boss.arenaId, { HealthConstants.DAMAGEABLE_TAG })
		task.wait(plantFixture.SETTLE_SEC)

		-- A predicted run plants nothing.
		SkillDelivery.deliver(SpellRegistry.getSpell("green", 3).skill, {
			origin = CFrame.new(ORIGIN), source = stands.caster.model, mode = "predicted",
		} :: any)
		check(Pootunia.plantOf(stands.caster.model) == nil, "the predicted run planted one")

		stands.caster.humanoid.Health = HURT_TO
		away.caster.humanoid.Health = HURT_TO
		rivalBeside.rival.humanoid.Health = HURT_TO

		-- Every bomb in the walker's lane, against where they were just then.
		local aimed = 0
		table.insert(ctx.connections, CollectionService:GetInstanceAddedSignal(PootuniaConstants.BOMB_TAG):Connect(function(bomb)
			local names = PootuniaConstants.BombAttribute
			local offset = (bomb :: BasePart).Position - walks.rival.root.Position
			if not bomb:IsDescendantOf(workspace) or offset.Magnitude > plantFixture.LANE_STUDS / 2 then
				return
			end
			aimed += 1
			check((offset + Vector3.yAxis * plantFixture.ROOT_HEIGHT).Magnitude < AIM_SLACK_STUDS,
				"a bomb is aimed " .. tostring(offset) .. " from its target")
			check(bomb:GetAttribute(names.RADIUS) == BLAST_STUDS, "blast " .. tostring(bomb:GetAttribute(names.RADIUS)))
			local flight = (bomb:GetAttribute(names.LANDS_AT) :: number) - (bomb:GetAttribute(names.FIRED_AT) :: number)
			check(math.abs(flight - FLIGHT_SEC) < SLACK, "in the air for " .. flight)
			local cloud = (bomb:GetAttribute(names.CLOUD_ENDS_AT) :: number) - (bomb:GetAttribute(names.LANDS_AT) :: number)
			check(math.abs(cloud - CLOUD_SEC) < SLACK, "a cloud of " .. cloud)
			local from = bomb:GetAttribute(names.FROM) :: Vector3
			check((from - walks.at).Magnitude < PootuniaConstants.TIP_HEIGHT_STUDS, "it left from " .. tostring(from))
		end))
		local casterHurt = false
		local casterHealth = close.caster.humanoid.Health
		table.insert(ctx.connections, close.caster.humanoid.HealthChanged:Connect(function(health: number)
			casterHurt = casterHurt or health < casterHealth
			casterHealth = health
		end))
		close.rival.model:PivotTo(CFrame.new(close.at + BESIDE))

		local startedAt = os.clock()
		local plants: { [string]: Model } = {}
		for name, lane in stage.lanes do
			plants[name] = stage:plant(lane.caster)
			local marker = plants[name]:FindFirstChild(PootuniaConstants.MARKER_NAME) :: BasePart?
			local floor = lane.at - Vector3.yAxis * plantFixture.ROOT_HEIGHT
			check(marker and (marker.Position - floor).Magnitude < SLACK, name .. ": not on the floor at the caster")
		end
		away.caster.model:PivotTo(CFrame.new(away.at + OUT_OF_RING))
		rivalBeside.rival.model:PivotTo(CFrame.new(rivalBeside.at + BESIDE))
		task.wait()
		-- The first beat came as it was planted.
		local awayFrom = away.caster.humanoid.Health

		-- When each bomb hurt, and the walker's walk: round the plant.
		local landed: { number } = {}
		local last = stands.rival.humanoid.Health
		local radius = plantFixture.RIVAL_OFFSET.Magnitude
		table.insert(ctx.connections, RunService.Heartbeat:Connect(function()
			local at = os.clock() - startedAt
			local health = stands.rival.humanoid.Health
			if last - health > DUEL_BLAST - SLACK then
				table.insert(landed, at)
			end
			last = health
			local angle = at * WALK_SPEED / radius
			walks.rival.model:PivotTo(CFrame.new(walks.at + Vector3.new(math.sin(angle), 0, math.cos(angle)) * radius))
		end))

		-- Friends, with hooks of the test's own: the player stands in for a
		-- teammate, as a second one would need a second client.
		local character = ctx.player and ctx.player.Character
		if character and ctx.player then
			local short = table.clone(SpellRegistry.getSpell("green", 3).skill)
			short.deliveryParams = table.clone(short.deliveryParams)
			short.deliveryParams.durationSec = SHORT_SEC
			-- How often a plant by each of `casters` healed the player and a
			-- plain enemy, both beside it.
			local function healsBeside(offset: Vector3, casters: { Model }, arenaId: string): { mate: number, foe: number }
				local mate = stage:rig(FRIENDS_ORIGIN + offset, arenaId, {})
				local foe = stage:rig(FRIENDS_ORIGIN + offset + BESIDE, arenaId, {})
				mate.humanoid.Health = HURT_TO
				foe.humanoid.Health = HURT_TO
				local healed = { mate = 0, foe = 0 }
				for _, caster in casters do
					Pootunia.launch(short, {
						origin = CFrame.new(FRIENDS_ORIGIN + offset), source = caster, mode = "authoritative",
					} :: any, {
						hittables = function(): any
							return {
								{ model = mate.model, hum = mate.humanoid, hrp = mate.root, player = ctx.player } :: any,
								{ model = foe.model, hum = foe.humanoid, hrp = foe.root },
							}
						end,
						applyImpact = function(humanoid: Humanoid)
							if humanoid == mate.humanoid then
								healed.mate += 1
							else
								healed.foe += 1
							end
						end,
						applyBlast = function() end,
						applyCloud = function() end,
					})
				end
				return healed
			end
			local one = stage:rig(FRIENDS_ORIGIN, "Plant_friends", {})
			local two = stage:rig(FRIENDS_ORIGIN + BESIDE, "Plant_friends", {})
			local friends = healsBeside(Vector3.zero, { one.model, two.model }, "Plant_friends")
			-- The same player as a duel rival, beside the plant.
			local duelist = healsBeside(Vector3.new(-60, 0, 0), { rivalBeside.rival.model }, rivalBeside.arenaId)
			-- The player's own plant, a teammate and an enemy under its one bomb.
			local foe = stage:rig(FRIENDS_ORIGIN + Vector3.new(0, 0, 60), "Plant_friends", {})
			local mate = stage:rig(foe.root.Position + BESIDE, "Plant_friends", {})
			local blasts = { mate = 0, foe = 0 }
			Pootunia.launch(short, { origin = character:GetPivot(), source = character, mode = "authoritative" } :: any, {
				hittables = function(): any
					return {
						{ model = foe.model, hum = foe.humanoid, hrp = foe.root } :: any,
						{ model = mate.model, hum = mate.humanoid, hrp = mate.root, player = ctx.player },
					}
				end,
				applyImpact = function() end,
				applyBlast = function(humanoid: Humanoid)
					if humanoid == mate.humanoid then
						blasts.mate += 1
					else
						blasts.foe += 1
					end
				end,
				applyCloud = function() end,
			})
			task.wait(SHORT_LANDED_SEC)
			check(blasts.foe == 1, "the bomb hit the enemy " .. blasts.foe .. " times")
			check(blasts.mate == 0, "the bomb hurt a teammate")
			check(friends.mate == SHORT_TICKS,
				string.format("a teammate beside two plants got %d beats, not %d", friends.mate, SHORT_TICKS))
			check(friends.foe == 0, "an enemy beside the plant was healed")
			check(duelist.mate == 0, "a rival player beside the plant was healed")
		else
			check(false, "no player character")
		end

		while os.clock() - startedAt < PLANT_SEC - 2 * SLACK do
			task.wait()
		end
		for name, plant in plants do
			check(plant.Parent, name .. ": the plant left early")
		end
		while os.clock() - startedAt < WATCH_SEC do
			task.wait()
		end
		for name, plant in plants do
			check(plant.Parent == nil, name .. ": the plant outlived its time")
		end

		local function lost(rig: plantFixture.Rig): number
			return 100 - rig.humanoid.Health
		end
		local function near(got: number, want: number): boolean
			return math.abs(got - want) < SLACK
		end
		check(near(lost(stands.rival), BOMBS * DUEL_BOMB_DAMAGE), "standing still cost " .. lost(stands.rival))
		check(#landed == BOMBS, #landed .. " bombs hurt")
		for index, want in LANDS_AT do
			local at = landed[index]
			check(at and at > want - SLACK and at < want + FRAME_SLACK_SEC, string.format("bomb %d hurt at %s", index, tostring(at)))
		end
		check(aimed == BOMBS, aimed .. " bombs at the walker")
		check(lost(walks.rival) == 0, "walking cost " .. lost(walks.rival))
		check(near(lost(covered.rival), BOMBS * DUEL_BOMB_DAMAGE), "behind cover it cost " .. lost(covered.rival))
		check(near(lost(close.rival), BOMBS * DUEL_BOMB_DAMAGE), "beside the plant it cost " .. lost(close.rival))
		check(not casterHurt, "a bomb hurt its own caster")
		check(near(lost(boss.rival), BOMBS * BOSS_BOMB_DAMAGE), "the boss lost " .. lost(boss.rival))
		check(bystander.humanoid.Health == 100, "it shot at somebody else than the boss")
		check(near(stands.caster.humanoid.Health, HURT_TO + HEAL_IN_ALL), "healed to " .. stands.caster.humanoid.Health)
		check(away.caster.humanoid.Health == awayFrom, "healed outside the ring")
		check(rivalBeside.rival.humanoid.Health <= HURT_TO, "the rival was healed")
	end,

	teardown = function(ctx: Ctx)
		for _, connection in ctx.connections do
			connection:Disconnect()
		end
		if ctx.stage then
			ctx.stage:close()
		end
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, "four bombs, dodged by walking and not by cover; 48 health for friends only"
	end,
}
