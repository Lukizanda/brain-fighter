-- Greybox pass: the level's upper bounds (2027-01-01).
--
-- Not art: GAMEPLAY parts, invisible and solid. Two things got players out:
--   * Flame Cloak doubles a player's speed and raises their jump to 12 studs. In
--     the bot duel arena that carried them from 8-stud cover over the 16-stud
--     walls; in both human duel arenas up the window sills and over the windows;
--     on the boss island into a rock well behind the cave with no way out.
--   * An air dash into a wall sometimes flings the body straight up, at normal
--     speed too: 89 studs was measured (DashController's drive has no force
--     limit). No wall is tall enough for that, so every level has a ceiling.
--
-- It makes, all named Fall_Collider like the island's own (greybox/hazards.luau):
--   * an invisible wall on every wall of the three duel arenas and the lobby. Its
--     inner face is the wall's own, so it adds no ledge, and it buries the sills
--     and caps. Sizes are read from the walls: run this again after a layout
--     change;
--   * a ceiling on those walls, and one on the boss island's ring of walls;
--   * a plug in the well, flush with the cave's roof.
-- No BlocksSight: spells see through an invisible part without it. No tags: the
-- camera treats it as it treats the wall below.
--
-- Everything carries `GreyboxPass = "Greybox_Bounds"`, and a re-run deletes those
-- parts first. Self-contained: it can also be pasted into the command bar.
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("greybox/bounds.luau")
-- then greybox/reach_check.luau for each level it touched.
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")

local V3 = Vector3.new

local PASS = "Greybox_Bounds"
local ATTR_PASS = "GreyboxPass"
local ATTR_ARENA = "ArenaId"
local PART_NAME = "Fall_Collider"

-- Studs over the arena's floor. The best a player can stand on is a banner rod
-- at 25, and 12 of jump on top of that is 37.
local WALL_TOP = 50
local CEILING_THICK = 2

-- The well behind the cave, between the cave's side wall and three rocks.
-- Its long side runs along Cave_Ridge_Side.
local WELL_CENTRE = V3(685, 0, 419) -- X and Z, world
local WELL_WIDTH, WELL_LENGTH = 6, 16 -- its edges end inside the rocks
local ISLAND_FLOOR = 202.5
local ISLAND_WALL_MIN_HEIGHT = 60 -- the walls to +70, not the low ones under the floor

local report: { string } = {}

local function clear(scope: Instance)
	for _, d in scope:GetDescendants() do
		if d:GetAttribute(ATTR_PASS) == PASS then
			d:Destroy()
		end
	end
end

local function solid(parent: Instance, size: Vector3, cframe: CFrame, arenaId: any)
	local part = Instance.new("Part")
	part.Name = PART_NAME
	part.Anchored = true
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	part.CFrame = cframe
	part:SetAttribute(ATTR_PASS, PASS)
	part:SetAttribute(ATTR_ARENA, arenaId)
	part.Parent = parent
end

local function ceiling(parent: Instance, low: Vector3, high: Vector3, bottom: number, arenaId: any)
	solid(parent, V3(high.X - low.X, CEILING_THICK, high.Z - low.Z),
		CFrame.new((low.X + high.X) / 2, bottom + CEILING_THICK / 2, (low.Z + high.Z) / 2), arenaId)
end

-- One invisible wall on top of each wall in `walls`, from the wall's top up.
local function raise(arena: Instance, walls: Instance, floor: BasePart)
	local top = floor.Position.Y + floor.Size.Y / 2 + WALL_TOP
	local arenaId = arena:GetAttribute(ATTR_ARENA) or floor:GetAttribute(ATTR_ARENA)
	local raised = 0
	local low, high = V3(math.huge, 0, math.huge), V3(-math.huge, 0, -math.huge)
	for _, wall in walls:GetChildren() do
		if wall:IsA("BasePart") and wall.CanCollide and wall.Name:find("Wall_", 1, true) then
			local from = wall.Position.Y + wall.Size.Y / 2
			local height = top - from
			solid(arena, V3(wall.Size.X, height, wall.Size.Z), wall.CFrame + V3(0, wall.Size.Y / 2 + height / 2, 0),
				arenaId)
			raised += 1
			low = low:Min(wall.Position - wall.Size / 2)
			high = high:Max(wall.Position + wall.Size / 2)
		end
	end
	assert(raised >= 4, arena.Name .. ": found only " .. raised .. " walls")
	-- The walls stand square to the world, so the ceiling is their bounding box.
	ceiling(arena, low, high, top, arenaId)
	table.insert(report, string.format("%s: %d walls raised to +%d, ceiling on them", arena.Name, raised, WALL_TOP))
end

-- The island's walls are the ridge's ring and the three exits' (hazards.luau).
local function coverIsland(island: Instance)
	local low, high = V3(math.huge, 0, math.huge), V3(-math.huge, 0, -math.huge)
	local top = math.huge
	for _, part in island:GetChildren() do
		local tall = part:IsA("BasePart") and part.Size.Y >= ISLAND_WALL_MIN_HEIGHT
		if tall and (part.Name == "Ridge_Collider" or part.Name == PART_NAME) then
			local reach = math.max(part.Size.X, part.Size.Z) / 2
			low = low:Min(part.Position - V3(reach, 0, reach))
			high = high:Max(part.Position + V3(reach, 0, reach))
			top = math.min(top, part.Position.Y + part.Size.Y / 2)
		end
	end
	assert(top < math.huge, "the island has no walls")
	ceiling(island, low, high, top, nil)
	table.insert(report, string.format("IslandReview: ceiling at +%.1f", top - ISLAND_FLOOR))
end

local function plugWell(island: Instance)
	local roof = island:FindFirstChild("Cave_Ridge_Roof", true) :: BasePart
	local side = island:FindFirstChild("Cave_Ridge_Side", true) :: BasePart
	assert(roof and side, "the cave is missing")
	local top = roof.Position.Y + roof.Size.Y / 2
	local size = V3(WELL_WIDTH, top - ISLAND_FLOOR, WELL_LENGTH)
	local at = V3(WELL_CENTRE.X, (top + ISLAND_FLOOR) / 2, WELL_CENTRE.Z)
	solid(island, size, CFrame.new(at) * side.CFrame.Rotation, roof:GetAttribute(ATTR_ARENA))
	table.insert(report, string.format("well plugged up to +%.1f", top - ISLAND_FLOOR))
end

local function run()
	local pads = workspace.DuelPads
	for _, name in { "Duel1", "Duel2" } do
		local arena = pads[name]
		clear(arena)
		raise(arena, arena, arena.Floor)
	end
	local lobby = workspace.Lobby
	clear(lobby)
	raise(lobby, lobby, lobby.Floor)

	local template = ServerStorage.ArenaTemplates.BotDuel
	local pivot = template:GetPivot()
	clear(template)
	raise(template, template.Shell, template.Shell.Floor)
	assert(template:GetPivot() == pivot, "the bot duel template's pivot moved")

	local island = workspace.Arena.IslandReview
	clear(island)
	plugWell(island)
	coverIsland(island)
end

local recording = ChangeHistoryService:TryBeginRecording(PASS)
local ok, err = pcall(run)
if recording then
	ChangeHistoryService:FinishRecording(
		recording,
		if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
	)
end
assert(ok, err)
return PASS .. "\n" .. table.concat(report, "\n")
