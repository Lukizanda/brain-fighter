--!strict

----------------------------------------------------------------------
-- pootunia_ends — what destroys a plant, and what else ends it
----------------------------------------------------------------------
-- Real casts at real plants, one arena each.
--
--   destroyed   one Fireball, two Firebolts, or any other attack spell; its
--               last health is on the marker before the plant goes
--   untouched   its own caster's shots
--   cover       a boss's shot stops on it, costs it one health whatever it
--               carries, and spares who stands behind
--   ended       a new one, its caster dead, gone or in another arena, the
--               round over, the arena closed
--   blizzard    aimed at a plant, lands at the plant
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local Plants = require(ReplicatedStorage.Shared.Skills.Plants)
local Pootunia = require(ReplicatedStorage.Shared.Skills.Pootunia)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillDelivery = require(ReplicatedStorage.Shared.Skills.SkillDelivery)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local StormConstants = require(ReplicatedStorage.Shared.Skills.StormConstants)
local ArenaLifecycle = require(ServerScriptService.Server.Arena.ArenaLifecycle)
local plantFixture = require(ServerStorage.Tests.Helpers.plantFixture)

local roundEndedEvent = ServerScriptService.Server.GameMode.Events.RoundEnded :: BindableEvent

local ORIGIN = Vector3.new(-900, 900, 1500)
local DUEL, BOSS = "PvPDuel", "PvEBoss"
-- Out of a Fireball's splash.
local ASIDE = Vector3.new(20, 0, 0)
local PLANT_HEALTH = 25
-- Behind its plant, as the boss sees it.
local BEHIND = Vector3.new(0, 0, -10)
local ONE_FIREBOLT = 17.5
local SHOT_SEC = 1.5
-- A Charging Wall stands, shakes and crosses 30 studs.
local WALL_SEC = 4
local SLACK = 0.1
local FRAMES_SEC = 0.15

type Ctx = { stage: plantFixture.Stage?, problems: { string } }

return {
	name = "pootunia_ends",

	setup = function(ctx: Ctx)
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
		local DUEL_LANES = {
			"fireball", "firebolts", "inferno", "frost", "blizzard", "wall", "own", "replaced",
			"dies", "gone", "leaves", "round", "closes",
		}
		for _, name in DUEL_LANES do
			stage:lane(name, DUEL)
		end
		stage:lane("boss", BOSS, SkillConstants.BOSS_TAG)
		task.wait(plantFixture.SETTLE_SEC)

		local lanes = stage.lanes
		local plants: { [string]: Model } = {}
		local lastHealth: { [string]: number } = {}
		for name, lane in lanes do
			local plant = stage:plant(lane.caster)
			plants[name] = plant
			for _, tag in SkillConstants.DAMAGEABLE_TAGS do
				check(not CollectionService:HasTag(plant, tag), "a plant carries " .. tag)
			end
			local marker = plant:FindFirstChild(C.MARKER_NAME) :: BasePart
			marker:GetAttributeChangedSignal(C.Attribute.HEALTH):Connect(function()
				lastHealth[name] = marker:GetAttribute(C.Attribute.HEALTH) :: number
			end)
			-- A wall goes for the caster, so that one stays behind its plant.
			if name ~= "own" and name ~= "replaced" and name ~= "wall" then
				lane.caster.model:PivotTo(CFrame.new(lane.at + (if name == "boss" then BEHIND else ASIDE)))
			end
		end
		local function healthOf(name: string): number
			local humanoid = plants[name]:FindFirstChildOfClass("Humanoid")
			return if humanoid then humanoid.Health else 0
		end
		local function rivalCasts(name: string, color: string, tier: number)
			local ok, reason = stage:cast(lanes[name].rival, color, tier, plants[name])
			check(ok, name .. " refused: " .. tostring(reason))
		end

		-- Destroyed.
		rivalCasts("fireball", "red", 2)
		rivalCasts("firebolts", "red", 1)
		rivalCasts("inferno", "red", 3)
		rivalCasts("frost", "blue", 2)
		rivalCasts("blizzard", "blue", 3)
		local wallOk = stage:cast(lanes.wall.rival, "green", 2, nil)
		check(wallOk, "wall refused")
		-- The kill is told a frame later.
		task.wait(FRAMES_SEC)
		check(healthOf("inferno") <= 0 and lastHealth.inferno == 0, "Inferno left the plant standing")
		check(plants.inferno.Parent ~= nil, "a kill removed the plant before a client could see its last health")
		check(plants.inferno:FindFirstChild("Humanoid") and not plants.inferno:GetAttribute(SkillConstants.FROZEN_ATTRIBUTE),
			"a plant took more than damage")
		check(Pootunia.plantOf(lanes.inferno.caster.model) == nil, "a dead plant still counts as standing")

		-- Not by its own caster, whose shot goes over it at the rival.
		check(stage:cast(lanes.own.caster, "red", 2, lanes.own.rival.model), "the caster's own Fireball was refused")

		-- Cover from a boss, whose shot is at the caster behind it.
		local bossShot = SpellRegistry.getSpell("red", 2).skill
		SkillDelivery.deliver(bossShot, {
			origin = lanes.boss.rival.root.CFrame, source = lanes.boss.rival.model, target = lanes.boss.caster.model, mode = "authoritative",
		} :: any)

		-- Blizzard is on the plant's spot, not the caster's.
		local stormAt: Vector3? = nil
		for _, marker in CollectionService:GetTagged(StormConstants.TAG) do
			if marker:IsA("BasePart") and (marker.Position - lanes.blizzard.at).Magnitude < plantFixture.LANE_STUDS / 2 then
				stormAt = marker.Position
			end
		end
		local floor = lanes.blizzard.at - Vector3.yAxis * plantFixture.ROOT_HEIGHT
		check(stormAt and (stormAt - floor).Magnitude < 1, "the storm is at " .. tostring(stormAt))

		task.wait(SHOT_SEC)
		check(healthOf("fireball") <= 0, "one Fireball left it at " .. healthOf("fireball"))
		check(math.abs(healthOf("firebolts") - (PLANT_HEALTH - ONE_FIREBOLT)) < SLACK, "one Firebolt left it at " .. healthOf("firebolts"))
		check(healthOf("frost") <= 0, "Frost Nip left it at " .. healthOf("frost"))
		check(healthOf("own") == PLANT_HEALTH, "its own caster's shot hurt it")
		check(lanes.own.rival.humanoid.Health < 100, "the shot over the plant hit nobody")
		check(healthOf("boss") == PLANT_HEALTH - Plants.BOSS_HIT.amount, "a boss's shot left it at " .. healthOf("boss"))
		check(lanes.boss.caster.humanoid.Health == lanes.boss.caster.humanoid.MaxHealth, "a boss's shot went through the plant")
		check(plants.fireball.Parent == nil and plants.inferno.Parent == nil, "a destroyed plant is still in the world")
		rivalCasts("firebolts", "red", 1)

		-- Ended by the rest, at once.
		plants.replacement = stage:plant(lanes.replaced.caster)
		lanes.dies.caster.humanoid.Health = 0
		lanes.gone.caster.model:Destroy()
		lanes.leaves.caster.model:SetAttribute(Arena.ID_ATTRIBUTE, "Plant_elsewhere")
		roundEndedEvent:Fire(nil, nil, lanes.round.arenaId)
		ArenaLifecycle.closing(lanes.closes.arenaId)
		task.wait(FRAMES_SEC)
		for _, name in { "replaced", "dies", "gone", "leaves", "round", "closes" } do
			check(plants[name].Parent == nil, name .. ": the plant still stands")
		end
		check(plants.replacement.Parent ~= nil and Pootunia.plantOf(lanes.replaced.caster.model) == plants.replacement,
			"the new plant did not stand")

		task.wait(WALL_SEC)
		check(healthOf("firebolts") <= 0, "two Firebolts left it at " .. healthOf("firebolts"))
		check(healthOf("wall") <= 0, "a Charging Wall left it at " .. healthOf("wall"))
		check(healthOf("blizzard") <= 0, "a Blizzard left it at " .. healthOf("blizzard"))
	end,

	teardown = function(ctx: Ctx)
		if ctx.stage then
			ctx.stage:close()
		end
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, "destroyed by a rival's spells; stops a boss's shot; gone with its caster, round or arena"
	end,
}
