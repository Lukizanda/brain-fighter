--!strict

----------------------------------------------------------------------
-- sight_blocks_only_cover — what LineOfSight.canSee stops at
----------------------------------------------------------------------
-- The one function the server check and the client prediction share, on a
-- fixture pair: it answers the same both ways round a wall; a bystander, a
-- letter block, an invisible part and a non-colliding volume do not block; an
-- invisible part marked as blocking sight does, until it stops colliding;
-- and a target whose top shows over low cover is still seen. The body
-- measured is the jointed one: a loose part under the rig (a client-drawn
-- effect) sticking out past a wall does not make it visible, a jointed limb
-- does.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local LineOfSight  = require(ReplicatedStorage.Shared.Skills.LineOfSight)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)

local ORIGIN = Vector3.new(800, 800, 0)
local TARGET_OFFSET = Vector3.new(0, 0, 40)
local TALL_WALL = Vector3.new(30, 30, 2)
-- A screen between the pair that hides the small caster-sized rig.
local OBSTACLE = Vector3.new(30, 12, 2)
-- How far to the side of the pair a limb or loose part clears TALL_WALL.
local PAST_WALL = Vector3.new(40, 0, 0)
local LIMB_SIZE = Vector3.new(8, 8, 8)
-- Tall body: its top shows over OBSTACLE.
local BIG_BODY = Vector3.new(6, 30, 6)

type Ctx = {
	created: { Instance },
	results: { [string]: boolean },
}

local function makePart(ctx: Ctx, size: Vector3, at: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.Size = size
	part.Position = at
	part.Parent = parent
	table.insert(ctx.created, part)
	return part
end

local function makeRig(ctx: Ctx, at: Vector3, size: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "SightRig"
	Instance.new("Humanoid").Parent = model
	local root = makePart(ctx, size, at, model)
	root.Name = "HumanoidRootPart"
	root.CanCollide = true
	model.PrimaryPart = root
	model.Parent = workspace
	table.insert(ctx.created, model)
	return model
end

return {
	name = "sight_blocks_only_cover",

	setup = function(ctx: Ctx)
		ctx.created = {}
		ctx.results = {}
	end,

	run = function(ctx: Ctx)
		local small = Vector3.new(2, 2, 1)
		local a = makeRig(ctx, ORIGIN, small)
		local b = makeRig(ctx, ORIGIN + TARGET_OFFSET, small)
		local middle = ORIGIN + TARGET_OFFSET / 2
		local results = ctx.results

		local function withObstacle(label: string, obstacle: Instance)
			results[label] = LineOfSight.canSee(a, b)
			obstacle:Destroy()
		end

		results.open = LineOfSight.canSee(a, b)

		local wall = makePart(ctx, TALL_WALL, middle, workspace)
		results.wallForward = LineOfSight.canSee(a, b)
		results.wallBack = LineOfSight.canSee(b, a)
		local loose = makePart(ctx, LIMB_SIZE, ORIGIN + TARGET_OFFSET + PAST_WALL, b)
		results.loosePart = LineOfSight.canSee(a, b)
		local joint = Instance.new("Motor6D")
		joint.Part0 = b.PrimaryPart
		joint.Part1 = loose
		joint.C0 = CFrame.new(PAST_WALL)
		joint.Parent = loose
		results.jointedLimb = LineOfSight.canSee(a, b)
		loose:Destroy()
		wall:Destroy()

		withObstacle("bystander", makeRig(ctx, middle, OBSTACLE))

		local hidden = makePart(ctx, OBSTACLE, middle, workspace)
		hidden.Transparency = 1
		withObstacle("invisible", hidden)

		local marked = makePart(ctx, OBSTACLE, middle, workspace)
		marked.Transparency = 1
		marked:SetAttribute(SkillConstants.BLOCKS_SIGHT_ATTRIBUTE, true)
		results.markedInvisible = LineOfSight.canSee(a, b)
		marked.CanCollide = false
		withObstacle("markedNotColliding", marked)

		local volume = makePart(ctx, OBSTACLE, middle, workspace)
		volume.CanCollide = false
		withObstacle("volume", volume)

		local block = Instance.new("Model")
		block.Parent = workspace
		table.insert(ctx.created, block)
		makePart(ctx, OBSTACLE, middle, block)
		CollectionService:AddTag(block, LetterBlocks.TAG)
		withObstacle("letterBlock", block)

		local low = makePart(ctx, OBSTACLE, middle, workspace)
		results.lowCoverSmall = LineOfSight.canSee(a, b)
		local big = makeRig(ctx, ORIGIN + TARGET_OFFSET + Vector3.xAxis * BIG_BODY.X, BIG_BODY)
		results.lowCoverBig = LineOfSight.canSee(a, big)
		low:Destroy()
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		local expected = {
			open = true,
			wallForward = false,
			wallBack = false,
			loosePart = false,
			jointedLimb = true,
			bystander = true,
			invisible = true,
			markedInvisible = false,
			markedNotColliding = true,
			volume = true,
			letterBlock = true,
			lowCoverSmall = false,
			lowCoverBig = true,
		}
		for label, want in expected do
			if ctx.results[label] ~= want then
				return false, string.format("%s: canSee=%s, expected %s", label, tostring(ctx.results[label]), tostring(want))
			end
		end
		return true, "cover blocks both ways; rigs, letters, invisibles and volumes do not; a tall body shows over low cover"
	end,

	teardown = function(ctx: Ctx)
		for _, inst in ctx.created or {} do
			inst:Destroy()
		end
	end,
}
