--!strict

----------------------------------------------------------------------
-- bot_duel_layout_fits_the_bot — the authored arena and the bot's numbers
----------------------------------------------------------------------
-- The template is place-file content and the bot's ground, waypoints and home
-- zones are constants on disk, so either can change without the other.
-- Checked on a copy of the template's solid parts: the duel opens face to
-- face with nothing between and cover a short run away, on both sides; the
-- waypoints stand clear and join up; the home zones are where the bot thinks
-- they are. Without the template it is skipped.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local PvPBotDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPBotDuel)
local TestConstants = require(ReplicatedStorage.TestHarness.TestConstants)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local BotDuelConstants = require(ServerScriptService.Server.BotDuel.BotDuelConstants)
local BotMovement = require(ServerScriptService.Server.BotDuel.BotMovement)

local TEST_POSITION = Vector3.new(0, 4000, 3000)
-- The user asked for at least twice the first arena's 136 x 96 floor.
local MIN_FLOOR_AREA = 136 * 96 * 2
local BODY_LIFT = Vector3.new(0, 3, 0)
-- Head and shin height: cover has to hide both.
local SIGHT_HEIGHTS = { 1, 5 }
local FACING_DOT = 0.99
-- About two seconds' run.
local MAX_COVER_RUN_STUDS = 32
local COVER_HEADINGS = 24
local COVER_STEP_STUDS = 2

type Ctx = { model: Model?, problems: { string }, skipped: boolean? }

local function taggedPad(root: Instance, tag: string): BasePart?
	for _, instance in root:GetDescendants() do
		if instance:IsA("BasePart") and instance:HasTag(tag) then
			return instance
		end
	end
	return nil
end

local function blocked(from: Vector3, to: Vector3): boolean
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	return workspace:Raycast(from, to - from, params) ~= nil
end

local function isHidden(from: Vector3, floorPoint: Vector3): boolean
	for _, height in SIGHT_HEIGHTS do
		if not blocked(from, floorPoint + Vector3.yAxis * height) then
			return false
		end
	end
	return true
end

-- The shortest clear run from `start` to somewhere `rival` cannot see.
local function coverRun(start: Vector3, rival: Vector3): number
	local best = math.huge
	for index = 1, COVER_HEADINGS do
		local angle = 2 * math.pi * index / COVER_HEADINGS
		local heading = Vector3.new(math.cos(angle), 0, math.sin(angle))
		for distance = COVER_STEP_STUDS, MAX_COVER_RUN_STUDS, COVER_STEP_STUDS do
			local point = start + heading * distance
			if not BotMovement.isClear(start + BODY_LIFT, point + BODY_LIFT, {}) then
				break
			end
			if isHidden(rival + BODY_LIFT, point) then
				best = math.min(best, distance)
				break
			end
		end
	end
	return best
end

local function checkOpening(ctx: Ctx, human: BasePart, bot: BasePart)
	local across = (bot.Position - human.Position) * Vector3.new(1, 0, 1)
	if human.CFrame.LookVector:Dot(across.Unit) < FACING_DOT or bot.CFrame.LookVector:Dot(-across.Unit) < FACING_DOT then
		table.insert(ctx.problems, "the two pads do not face each other")
	end
	for _, height in SIGHT_HEIGHTS do
		local lift = Vector3.yAxis * height
		if blocked(human.Position + lift, bot.Position + lift) then
			table.insert(ctx.problems, "something stands between the two pads")
			break
		end
	end
	if coverRun(human.Position, bot.Position) == math.huge then
		table.insert(ctx.problems, string.format("no cover within %d studs of the human pad", MAX_COVER_RUN_STUDS))
	end
	if coverRun(bot.Position, human.Position) == math.huge then
		table.insert(ctx.problems, string.format("no cover within %d studs of the bot pad", MAX_COVER_RUN_STUDS))
	end
end

local function checkWaypoints(ctx: Ctx, frame: CFrame, botPad: Vector3)
	local movement = BotMovement.new(frame, Random.new(1))
	local reached = 0
	for _, offset in BotDuelConstants.WAYPOINTS do
		local goal = frame:PointToWorldSpace(offset) + BODY_LIFT
		local route = movement:route(botPad + BODY_LIFT, function(point: Vector3): number
			return (point - goal).Magnitude
		end, {})
		local last = route and route[#route]
		if last and (last - goal).Magnitude < 1 then
			reached += 1
		else
			table.insert(ctx.problems, "the bot cannot walk to waypoint " .. tostring(offset))
		end
	end
	if reached == 0 then
		table.insert(ctx.problems, "no waypoint can be reached")
	end
end

local function checkHomeZones(ctx: Ctx, model: Model, frame: CFrame)
	local expected = BotDuelConstants.HUMAN_HOME_ZONES
	local half = BotDuelConstants.HUMAN_HOME_HALF_SIZE
	local found = 0
	for _, zone in model:GetDescendants() do
		if not zone:IsA("BasePart") or zone:GetAttribute("HomeOf") ~= "Human" then
			continue
		end
		found += 1
		local offset = frame:PointToObjectSpace(zone.Position)
		local covered = false
		for _, centre in expected do
			covered = covered or (math.abs(offset.X - centre.X) + zone.Size.X / 2 <= half.X
				and math.abs(offset.Z - centre.Z) + zone.Size.Z / 2 <= half.Z)
		end
		if not covered then
			table.insert(ctx.problems, zone.Name .. " is not one of HUMAN_HOME_ZONES")
		end
	end
	if found ~= #expected then
		table.insert(ctx.problems, string.format("%d human home zones, the bot knows %d", found, #expected))
	end
end

return {
	name = "bot_duel_layout_fits_the_bot",

	run = function(ctx: Ctx)
		ctx.problems = {}
		local template = ArenaInstancer.findTemplate((PvPBotDuel :: any).getConfig().arenaTemplate)
		local human = template and taggedPad(template, Arena.SpawnTags.PvPArena)
		local bot = template and taggedPad(template, Arena.SpawnTags.BotDuel)
		if not template or not human or not bot then
			ctx.skipped = true
			return
		end

		-- Untagged, so no service takes the copy for an arena.
		local model = template:Clone()
		for _, instance in model:GetDescendants() do
			for _, tag in instance:GetTags() do
				instance:RemoveTag(tag)
			end
		end
		for _, tag in model:GetTags() do
			model:RemoveTag(tag)
		end
		-- Pads are walked over, not into.
		for _, pad in model:GetDescendants() do
			if pad:IsA("BasePart") and (pad.Name == human.Name or pad.Name == bot.Name) then
				pad.CanCollide = false
			end
		end
		local toCopy = CFrame.new(TEST_POSITION) * template:GetPivot():Inverse()
		model:PivotTo(CFrame.new(TEST_POSITION) * template:GetPivot().Rotation)
		model.Parent = workspace
		ctx.model = model

		local frame = model:GetPivot()
		local floor = model:FindFirstChild("Floor", true)
		if not floor or not floor:IsA("BasePart") then
			table.insert(ctx.problems, "no Floor part")
		elseif floor.Size.X * floor.Size.Z < MIN_FLOOR_AREA then
			table.insert(ctx.problems, "the floor is under twice the first arena's")
		end

		local humanAt, botAt = human:Clone(), bot:Clone()
		humanAt.CFrame = toCopy * human.CFrame
		botAt.CFrame = toCopy * bot.CFrame
		checkOpening(ctx, humanAt, botAt)
		checkWaypoints(ctx, frame, botAt.Position)
		checkHomeZones(ctx, model, frame)
		humanAt:Destroy()
		botAt:Destroy()
	end,

	verify = function(ctx: Ctx): (boolean | "SKIP", string?)
		if ctx.skipped then
			return TestConstants.SKIP, "no bot duel template with both pads in this place"
		end
		return #ctx.problems == 0, if #ctx.problems > 0 then table.concat(ctx.problems, "; ") else nil
	end,

	teardown = function(ctx: Ctx)
		if ctx.model then
			ctx.model:Destroy()
		end
	end,
}
