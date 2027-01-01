--!strict

----------------------------------------------------------------------
-- pootunia_placed — a plant goes to the spot its cast carries
----------------------------------------------------------------------
-- Real casts through CastPipeline with a spot, one arena each. A spot that
-- will not do costs nothing and plants nothing. Then the spot the client picks
-- (PlaceSpot.pick): clear, in front, off to one side, and one the cast takes.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local PlaceSpot = require(ReplicatedStorage.Shared.Skills.PlaceSpot)
local Pootunia = require(ReplicatedStorage.Shared.Skills.Pootunia)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local plantFixture = require(ServerStorage.Tests.Helpers.plantFixture)

local ORIGIN = Vector3.new(-900, 900, 2600)
local FOOT = Vector3.new(0, -plantFixture.ROOT_HEIGHT, 0)
-- As far as the spell's own pick goes.
local SPEC = SpellRegistry.getSpell("green", 3)
local AHEAD = Vector3.new(0, 0, PlaceSpot.pickReach(SPEC.placeNearStuds or 0))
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

local HEADING = Vector3.zAxis
local NEAR_STUDS = SPEC.placeNearStuds or 0
local PLANT_RADIUS = C.BODY_SIZE.X / 2
-- Right, for someone looking along HEADING.
local RIGHT = HEADING:Cross(Vector3.yAxis)

type Pick = {
	name: string,
	blocks: { { size: Vector3, at: Vector3 } },
	-- Somebody standing here, from the caster's root.
	rigAt: Vector3?,
	-- How the caster is running.
	velocity: Vector3?,
	good: (offset: Vector3) -> boolean,
	what: string,
}

local function isAhead(offset: Vector3): boolean
	return offset:Dot(HEADING) > 0
end

-- As the client draws it: see-through this near the line from the camera.
local SEE_THROUGH_STUDS = 3
local RUN_SPEED = 16

local PICKS: { Pick } = {
	{
		name = "pick running at the right one",
		blocks = {},
		velocity = (HEADING + RIGHT).Unit * RUN_SPEED,
		good = function(offset: Vector3): boolean
			return isAhead(offset) and offset:Dot(RIGHT) < -SEE_THROUGH_STUDS
		end,
		what = "on the left, out of their way",
	},
	{
		name = "pick running to the left",
		blocks = {},
		velocity = (HEADING - RIGHT).Unit * RUN_SPEED,
		good = function(offset: Vector3): boolean
			return isAhead(offset) and offset:Dot(RIGHT) > SEE_THROUGH_STUDS
		end,
		what = "on the right, out of their way",
	},
	{
		name = "pick running ahead",
		blocks = {},
		velocity = HEADING * RUN_SPEED,
		good = function(offset: Vector3): boolean
			return math.abs(offset:Dot(RIGHT)) > SEE_THROUGH_STUDS
		end,
		what = "to one side of their way",
	},
	{
		name = "pick in the open",
		blocks = {},
		good = function(offset: Vector3): boolean
			return isAhead(offset) and offset:Dot(RIGHT) > PLANT_RADIUS and offset.Magnitude < SPEC.skill.deliveryParams.healRadiusStuds
		end,
		what = "ahead to the right, inside the heal",
	},
	{
		name = "pick with a wall on the right",
		blocks = { { size = Vector3.new(1, 30, 40), at = RIGHT * 4 + Vector3.new(0, 15, 0) + FOOT } },
		good = function(offset: Vector3): boolean
			return isAhead(offset) and offset:Dot(RIGHT) < 0
		end,
		what = "ahead to the left",
	},
	{
		name = "pick beside somebody",
		blocks = {},
		rigAt = CFrame.Angles(0, -math.rad(40), 0) * (HEADING * NEAR_STUDS),
		good = function(offset: Vector3): boolean
			return isAhead(offset) and offset:Dot(RIGHT) < 0
		end,
		what = "ahead to the left",
	},
	{
		name = "pick with a wall ahead",
		blocks = { { size = Vector3.new(60, 30, 1), at = HEADING * 2 + Vector3.new(0, 15, 0) + FOOT } },
		good = function(offset: Vector3): boolean
			return not isAhead(offset) and math.abs(offset:Dot(RIGHT)) > SEE_THROUGH_STUDS
		end,
		what = "behind, and out of the camera's line",
	},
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
		for _, pick in PICKS do
			local lane = stage:lane(pick.name, "PvPDuel")
			for _, block in pick.blocks do
				stage:block(block.size, lane.at + block.at)
			end
			if pick.rigAt then
				lane.rival.root.Position = lane.at + pick.rigAt
			end
		end
		local boxed = stage:lane("boxed in", "PvPDuel")
		for _, side in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
			local wide = Vector3.new(1, 30, 1) + Vector3.new(math.abs(side.Z), 0, math.abs(side.X)) * 8
			stage:block(wide, boxed.at + side * 3 + Vector3.new(0, 15, 0) + FOOT)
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

		for _, pick in PICKS do
			local lane = stage.lanes[pick.name]
			local spot = PlaceSpot.pick(lane.caster.model, HEADING, NEAR_STUDS, pick.velocity)
			if not spot then
				check(false, pick.name .. ": found none")
				continue
			end
			local offset = spot - (lane.at + FOOT)
			check(pick.good(offset), `{pick.name}: {offset} is not {pick.what}`)
			local ok, reason = stage:cast(lane.caster, "green", 3, spot :: any)
			check(ok, `{pick.name}: the cast refused it, {reason}`)
		end
		check(PlaceSpot.pick(boxed.caster.model, HEADING, NEAR_STUDS) == nil, "boxed in: found a spot")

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
		return true, "stands where its cast says; a bad spot costs nothing; the picked spot is clear and in front"
	end,
}
