--!strict

----------------------------------------------------------------------
-- pootunia_placed — a plant goes where its caster put it
----------------------------------------------------------------------
-- Real casts through CastPipeline with a spot, one arena each. A spot that
-- will not do costs nothing and plants nothing.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local Pootunia = require(ReplicatedStorage.Shared.Skills.Pootunia)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local plantFixture = require(ServerStorage.Tests.Helpers.plantFixture)

local ORIGIN = Vector3.new(-900, 900, 2600)
local FOOT = Vector3.new(0, -plantFixture.ROOT_HEIGHT, 0)
local SPEC = SpellRegistry.getSpell("green", 3)
local AHEAD = Vector3.new(0, 0, SPEC.placeAheadStuds or 0)
local CABINET = Vector3.new(12, 8, 4)
local WALL = Vector3.new(40, 30, 1)
local NEAR = 0.1
local NO_ROOM, TOO_FAR = SkillConstants.NO_ROOM_REFUSAL_REASON, SkillConstants.OUT_OF_RANGE_REFUSAL_REASON

type Case = {
	name: string,
	-- From the caster's root.
	spot: Vector3,
	block: { size: Vector3, at: Vector3 }?,
	-- Nil when the plant should stand at the spot.
	refusal: string?,
}

local CASES: { Case } = {
	{ name = "ahead", spot = AHEAD + FOOT },
	{ name = "from the air", spot = AHEAD + Vector3.new(0, 6, 0) },
	{ name = "behind a cabinet", spot = AHEAD + FOOT, block = { size = CABINET, at = Vector3.new(0, 4, 6) + FOOT } },
	{ name = "in a cabinet", spot = AHEAD + FOOT, block = { size = CABINET, at = AHEAD + Vector3.new(0, 4, 0) + FOOT }, refusal = NO_ROOM },
	{ name = "on a cabinet", spot = AHEAD + Vector3.new(0, 8, 0) + FOOT, block = { size = CABINET, at = AHEAD + Vector3.new(0, 4, 0) + FOOT }, refusal = NO_ROOM },
	{ name = "against a wall", spot = AHEAD + FOOT, block = { size = WALL, at = AHEAD + Vector3.new(0, 15, 1.5) + FOOT }, refusal = NO_ROOM },
	{ name = "through a wall", spot = AHEAD + FOOT, block = { size = WALL, at = Vector3.new(0, 15, 6) + FOOT }, refusal = NO_ROOM },
	{ name = "too far", spot = AHEAD * 2 + FOOT, refusal = TOO_FAR },
	{ name = "off the floor", spot = Vector3.new(0, -40, 5), refusal = NO_ROOM },
	{ name = "nowhere", spot = Vector3.new(0 / 0, 0, 0), refusal = NO_ROOM },
}

type Ctx = { stage: plantFixture.Stage?, problems: { string } }

return {
	name = "pootunia_placed",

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
		for _, case in CASES do
			local lane = stage:lane(case.name, "PvPDuel")
			if case.block then
				stage:block(case.block.size, lane.at + case.block.at)
			end
		end
		local noSpot = stage:lane("no spot", "PvPDuel")
		task.wait(plantFixture.SETTLE_SEC)

		local function footOf(plant: Model): Vector3
			return (plant:FindFirstChild(C.MARKER_NAME) :: BasePart).Position
		end
		for _, case in CASES do
			local lane = stage.lanes[case.name]
			local ok, reason = stage:cast(lane.caster, "green", 3, (lane.at + case.spot) :: any)
			local plant = Pootunia.plantOf(lane.caster.model)
			local left = stage:energyOf(lane.caster, "green")
			if case.refusal then
				check(not ok and reason == case.refusal, `{case.name}: answered {ok} {reason}`)
				check(not plant, case.name .. ": a plant stands")
				check(left == SPEC.cost, `{case.name}: {left} mana left`)
			else
				check(ok, `{case.name}: refused, {reason}`)
				check(left == 0, `{case.name}: {left} mana left`)
				local want = lane.at + Vector3.new(case.spot.X, FOOT.Y, case.spot.Z)
				local off = if plant then (footOf(plant) - want).Magnitude else math.huge
				check(off < NEAR, `{case.name}: stands {off} studs off its spot`)
			end
		end

		-- Whoever is named instead of a spot counts for nothing.
		check(stage:cast(noSpot.caster, "green", 3, noSpot.rival.model), "no spot: refused")
		local plant = Pootunia.plantOf(noSpot.caster.model)
		check(plant and (footOf(plant) - (noSpot.at + FOOT)).Magnitude < NEAR, "no spot: not where the caster stands")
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
		return true, "stands where it was put; a spot that will not do costs nothing"
	end,
}
