--!strict

----------------------------------------------------------------------
-- plant_as_target — aiming at a plant, on both sides of the wire
----------------------------------------------------------------------
-- `AutoTarget` with a plant the player tapped, and the server's own check.
--
--   chosen    the plant, however near the rival; hidden, it stays the answer
--             and is reported unseen; gone, own or untapped, the rival is
--   refused   your own plant, one in a boss fight and one in another arena,
--             before any mana is spent; hidden, for a spell that needs sight
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local AutoTarget = require(ReplicatedStorage.Shared.Skills.AutoTarget)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local SpellCastConstants = require(ServerScriptService.Server.SpellCast.SpellCastConstants)
local plantFixture = require(ServerStorage.Tests.Helpers.plantFixture)

local ORIGIN = Vector3.new(-900, 900, 1800)
local DUEL, BOSS = "PvPDuel", "PvEBoss"
-- The plant's caster steps off, nearer to the rival than the plant is.
local NEARER = Vector3.new(14, 0, 15)
local WALL_OFFSET = Vector3.new(0, 4, 8)
local WALL_SIZE = Vector3.new(14, 16, 2)
local FRAMES_SEC = 0.15

type Ctx = { stage: plantFixture.Stage?, problems: { string } }

return {
	name = "plant_as_target",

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
		local duel = stage:lane("aim_duel", DUEL)
		local other = stage:lane("aim_other", DUEL)
		local boss = stage:lane("aim_boss", BOSS)
		task.wait(plantFixture.SETTLE_SEC)
		local plant = stage:plant(duel.caster)
		local elsewhere = stage:plant(other.caster)
		local bossPlant = stage:plant(boss.caster)
		duel.caster.model:PivotTo(CFrame.new(duel.at + NEARER))

		-- What the rival would lock.
		local function pick(label: string, by: plantFixture.Rig, needsSight: boolean, chosen: Model?, want: Model?, wantSeen: boolean)
			local got, seen = AutoTarget.find(by.model, duel.arenaId, {}, needsSight, chosen)
			check(got == want and seen == wantSeen,
				string.format("%s: %s, seen %s", label, tostring(got), tostring(seen)))
		end
		local rival, caster = duel.rival, duel.caster
		pick("untapped", rival, true, nil, caster.model, true)
		pick("tapped", rival, true, plant, plant, true)
		pick("own", caster, true, plant, rival.model, true)
		pick("in another arena", rival, true, elsewhere, caster.model, true)

		local wall = stage:block(WALL_SIZE, duel.at + WALL_OFFSET)
		task.wait()
		pick("hidden", rival, true, plant, plant, false)
		pick("hidden, for a shot", rival, false, plant, plant, true)

		-- The server's answers. A refusal keeps the mana.
		local cost = SpellRegistry.getSpell("red", 3).cost
		local function refused(label: string, by: plantFixture.Rig, target: Model, want: string)
			local ok, reason = stage:cast(by, "red", 3, target)
			check(not ok and reason == want, label .. ": " .. tostring(ok) .. ", " .. tostring(reason))
			check(stage:energyOf(by, "red") == cost, label .. ": it was charged")
		end
		local notYours = SpellCastConstants.PLANT_TARGET_REFUSAL_REASON
		refused("own plant", caster, plant, notYours)
		refused("plant in another arena", rival, elsewhere, notYours)
		refused("plant in a boss fight", boss.rival, bossPlant, notYours)
		refused("hidden plant", rival, plant, SkillConstants.SIGHT_REFUSAL_REASON)

		wall:Destroy()
		task.wait()
		local ok, reason = stage:cast(rival, "red", 3, plant)
		check(ok, "a rival's plant was refused: " .. tostring(reason))
		task.wait(FRAMES_SEC)
		pick("destroyed", rival, true, plant, caster.model, true)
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
		return true, "a tapped plant is the target until it goes; nobody else's plant is"
	end,
}
