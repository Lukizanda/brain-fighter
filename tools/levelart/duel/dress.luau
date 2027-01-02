-- The two 1v1 duel arenas (Workspace.DuelPads.Duel1 / Duel2), dressed as the
-- school's match court: a plank court with a mirrored duel marking, walls in the
-- hall recipe, a row of tall windows, three roof trusses with pendant lamps, a
-- "home end" behind each spawn (navy west, teal east) and a double door for the
-- way back to the lobby. One description, built from each model's own Floor.
--
-- No greybox part is moved, resized, re-tagged or re-attributed. The walls,
-- pillars and floor are re-coloured and stay visible; the pads and ReturnGlow
-- are made transparent and keep their collision. Art goes into a "Dressing"
-- folder inside each Duel model, rebuilt on every run.
--
-- Run:  return require(game.ServerStorage.LevelArtRun:Clone())("duel/dress.luau")
-- Undo: shared.DuelDressUndo = true
--       return require(game.ServerStorage.LevelArtRun:Clone())("duel/dress.luau")
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())
local CollectionService = game:GetService("CollectionService")

local V3 = Vector3.new
local ARENAS = { "Duel1", "Duel2" }
local FOLDER = "Dressing"
local SEED = 3012
local PART_BUDGET = 350

-- The greybox as it was found, so an undo puts it back and the audit can tell
-- that nothing but colour, material and transparency ever changed. `at` is the
-- offset from the Floor's centre; several parts share a name.
local ORIGINAL = {
	Floor = { mat = "Slate", color = "383a3f", t = 0, size = V3(80, 2, 80), collide = true, at = { V3(0, 0, 0) } },
	Pillar_Corner = {
		mat = "Basalt", color = "2a2b31", t = 0, size = V3(8, 16, 8), collide = true,
		at = { V3(-40, 9, -40), V3(-40, 9, 40), V3(40, 9, -40), V3(40, 9, 40) },
	},
	Wall_West = { mat = "Basalt", color = "494d54", t = 0, size = V3(4, 12, 84), collide = true, at = { V3(-40, 7, 0) } },
	Wall_East = { mat = "Basalt", color = "494d54", t = 0, size = V3(4, 12, 84), collide = true, at = { V3(40, 7, 0) } },
	Wall_South = { mat = "Basalt", color = "494d54", t = 0, size = V3(84, 12, 4), collide = true, at = { V3(0, 7, -40) } },
	Wall_North = { mat = "Basalt", color = "494d54", t = 0, size = V3(84, 12, 4), collide = true, at = { V3(0, 7, 40) } },
	SpawnPad_West = { mat = "Metal", color = "465b46", t = 0, size = V3(6, 1, 6), collide = true, at = { V3(-30, 1.5, 0) }, tag = "PvPArenaSpawn" },
	SpawnPad_East = { mat = "Metal", color = "465b46", t = 0, size = V3(6, 1, 6), collide = true, at = { V3(30, 1.5, 0) }, tag = "PvPArenaSpawn" },
	LobbyReturnPad = {
		mat = "Metal", color = "2b5793", t = 0, size = V3(14, 1, 14), collide = true, at = { V3(0, 1.5, 30) }, tag = "ModePortal",
		attrs = { TargetArenaId = "Lobby", ModeLabel = "door.back_to_lobby" },
	},
	ReturnGlow = { mat = "Neon", color = "57a8ff", t = 0, size = V3(12, 10, 1), collide = false, at = { V3(0, 7, 36) } },
	BlockSpawnVolume = {
		mat = "SmoothPlastic", color = "777777", t = 1, size = V3(50, 20, 50), collide = false, at = { V3(0, 13, 0) },
		tag = "BlockSpawnVolume",
	},
	DeathZone = { mat = "Plastic", color = "a3a3a5", t = 1, size = V3(240, 50, 240), collide = false, at = { V3(0, -99, 0) }, tag = "DeathZone" },
}
local ORIGINAL_LIGHT = { color = "58a8ff", brightness = 1 }
local SOFT_LIGHT_BRIGHTNESS = 0.3

----------------------------------------------------------------------
-- Measures. x east, z north, y over the floor top, origin at the floor centre.
----------------------------------------------------------------------
local FACE = 38 -- inner collision face of every wall
local WALL_T = 4
local CORNER = 40 -- pillar centre, both axes
local PIER_HALF = 4
local PILLAR_TOP = 16
local PIER_FACE = CORNER - PIER_HALF

-- Floor layer tops. Every layer is at least 0.03 above the one it covers.
local BOARD_TOP, PAINT_TOP, LINE_TOP, MARK_TOP, TOP_TOP = 0.04, 0.08, 0.12, 0.16, 0.2
local FLOOR_SINK = -0.15
local BOARD_HALF = 36
local BOARD_ROWS = 12
local BOARD_JOINT = 0.07
local RUNOFF_HALF = 38.2
local LINE_W = 0.6
local COURT_X, COURT_Z = 35.2, 21 -- outer edge of the court lines
local CIRCLE_D = 20
local BOX_X0, BOX_X1, BOX_Z = 14, 25, 9 -- service box, from the middle outward
local SPAWN_X = 30
local CIRCLE_SECTORS = 9 -- the east half of the centre circle
-- The podiums stand in for the hidden pads: same footprint, same height.
local PAD_TOP = 1
local SPAWN_HALF = 3
local EXIT_Z, EXIT_HALF = 30, 7

-- Clerestory: the window row on the wall line, set back into the wall's depth.
local GLASS_Y0, GLASS_Y1 = 13, 28
local BEAM_Y0, BEAM_Y1 = 27.8, 29.6
local GLASS_N = -1.5
local COLUMN_AT = 39.4 -- where the head beams end, inside the piers
local NS_POSTS = { -22, 0, 22 } -- also the truss lines
local EW_POSTS = { -20, 20 }

-- Roof.
local CHORD_Y0, CHORD_Y1 = 29.5, 30.7
local TOP_Y0, TOP_Y1 = 35, 36
local TRUSS_HALF = 39.6
local TRUSS_PANELS = 6
local LAMP_Y = 26
local LAMP_Z = { -13, 13 }

local TEAMS = { West = "GymPaint", East = "GymWainscot" }
-- Teal reads paler than navy, so the east end's cloth and paint go a step down.
local EAST_WEIGHT = -0.06

----------------------------------------------------------------------
-- Builders
----------------------------------------------------------------------
type Ctx = { folder: Instance, origin: CFrame }

local function teamColor(side: string): Color3?
	return if side == "East" then ART.shade(TEAMS.East, EAST_WEIGHT) else nil
end

-- Nearly opposed, as on the island's clock tower, so they never read as V or L.
local CLOCK_HANDS = {
	{ angle = 210, len = 1.6, width = 0.36, out = 0.87 },
	{ angle = 48, len = 2.3, width = 0.24, out = 0.95 },
}

-- The player's camera only stops at parts that collide and are less than 0.25
-- transparent. Art on the wall line that did neither let it sit behind a crest
-- board, so a duel opened on a screen of plywood (playtest, 2026-12-30). These
-- groups collide, by name prefix. Not WallBars: a player could climb them.
local SOLID_GROUPS = { "Wall_", "CornerPier", "Windows_", "HomeEnd_", "ExitDoor", "MatchBoard" }
local GLASS_CLEAR = 0.2

local function isSolid(part: BasePart): boolean
	local owner = part.Parent :: Instance
	for _, prefix in SOLID_GROUPS do
		if owner.Name:sub(1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local function makeSolid(folder: Instance)
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") and isSolid(d) then
			d.CanCollide = true
			d.CanQuery = true
		end
	end
end

local function group(ctx: Ctx, name: string): Ctx
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = ctx.folder
	return { folder = model, origin = ctx.origin }
end

local function box(ctx: Ctx, role, name, x0, x1, y0, y1, z0, z1, color: Color3?, shadow: boolean?)
	return ART.prim(ctx.folder, {
		role = role,
		name = name,
		size = V3(x1 - x0, y1 - y0, z1 - z0),
		cf = ctx.origin * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		color = color,
		shadow = shadow,
	})
end

-- A flat disc lying on the floor.
local function disc(ctx: Ctx, role, name, x, z, dia, y0, y1, shadow: boolean?)
	return ART.prim(ctx.folder, {
		role = role,
		name = name,
		shape = "Cylinder",
		size = V3(y1 - y0, dia, dia),
		cf = ctx.origin * CFrame.new(x, (y0 + y1) / 2, z) * CFrame.Angles(0, 0, math.pi / 2),
		shadow = shadow,
	})
end

-- Wall space: `u` runs along the wall (x on north/south, z on east/west), `n`
-- is measured inward from the collision face (negative = into the wall).
local function wallPoint(side: string, u, y, n): Vector3
	if side == "North" then
		return V3(u, y, FACE - n)
	elseif side == "South" then
		return V3(u, y, -FACE + n)
	elseif side == "East" then
		return V3(FACE - n, y, u)
	end
	return V3(-FACE + n, y, u)
end

local function onWall(ctx: Ctx, side, role, name, u0, u1, y0, y1, n0, n1, color: Color3?)
	local a, b = wallPoint(side, u0, y0, n0), wallPoint(side, u1, y1, n1)
	local lo, hi = a:Min(b), a:Max(b)
	return box(ctx, role, name, lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z, color)
end

local function alongWall(side: string): Vector3
	return if side == "North" or side == "South" then V3(1, 0, 0) else V3(0, 0, 1)
end

-- A triangle pointing down, flat on a wall: two hanging wedges.
local function point(ctx: Ctx, side, role, name, u, yTop, half, drop, n0, n1, color: Color3?)
	for _, s in { -1, 1 } do
		local at = wallPoint(side, u + s * half / 2, yTop - drop / 2, (n0 + n1) / 2)
		ART.wedge(ctx.folder, {
			role = role,
			name = name,
			width = n1 - n0,
			height = drop,
			run = half,
			center = ctx.origin:PointToWorldSpace(at),
			highToward = ctx.origin:VectorToWorldSpace(alongWall(side) * -s),
			hang = true,
			color = color,
		})
	end
end

----------------------------------------------------------------------
-- Floor and court
----------------------------------------------------------------------
local function buildFloor(ctx: Ctx)
	local m = group(ctx, "Court")
	local rng = Random.new(SEED)
	local width = BOARD_HALF * 2 / BOARD_ROWS
	-- boards run from end to end, the way the duel runs
	for row = 1, BOARD_ROWS do
		local z0 = -BOARD_HALF + width * (row - 1)
		local cut = rng:NextNumber(-20, 20)
		for i, span in { { -BOARD_HALF, cut }, { cut, BOARD_HALF } } do
			local role = if (row * 5 + i) % 11 == 0 then "GymFloorDark" else "GymFloor"
			box(m, role, "Board", span[1] + BOARD_JOINT / 2, span[2] - BOARD_JOINT / 2, FLOOR_SINK, BOARD_TOP,
				z0 + BOARD_JOINT / 2, z0 + width - BOARD_JOINT / 2, ART.shade(role, rng:NextNumber(-0.02, 0.02)))
		end
	end
	for _, s in { -1, 1 } do
		box(m, "GymRunoff", "Runoff_NS", -RUNOFF_HALF, RUNOFF_HALF, FLOOR_SINK, BOARD_TOP,
			math.min(s * BOARD_HALF, s * RUNOFF_HALF), math.max(s * BOARD_HALF, s * RUNOFF_HALF))
		box(m, "GymRunoff", "Runoff_EW", math.min(s * BOARD_HALF, s * RUNOFF_HALF), math.max(s * BOARD_HALF, s * RUNOFF_HALF),
			FLOOR_SINK, BOARD_TOP, -BOARD_HALF, BOARD_HALF)
	end

	local function line(x0, x1, z0, z1, name)
		box(m, "GymLine", name, x0, x1, FLOOR_SINK, LINE_TOP, z0, z1, nil, false)
	end
	local inner = COURT_Z - LINE_W
	line(-COURT_X, COURT_X, -COURT_Z, -inner, "Court_Side")
	line(-COURT_X, COURT_X, inner, COURT_Z, "Court_Side")
	line(-LINE_W / 2, LINE_W / 2, -inner, inner, "Halfway")

	-- navy west half, teal east half: a navy disc, the east half laid over it
	-- as a fan of wedges, and a line down the middle
	disc(m, "GymLine", "Circle_Ring", 0, 0, CIRCLE_D, FLOOR_SINK, MARK_TOP - 0.02, false)
	local radius = CIRCLE_D / 2 - LINE_W
	disc(m, "GymPaint", "Circle_Fill", 0, 0, radius * 2, FLOOR_SINK, MARK_TOP, false)
	local step = math.pi / CIRCLE_SECTORS
	local run = radius * math.tan(step / 2)
	local top = TOP_TOP - 0.02
	for i = 0, CIRCLE_SECTORS - 1 do
		local a = -math.pi / 2 + step * (i + 0.5)
		local d, t = V3(math.cos(a), 0, math.sin(a)), V3(-math.sin(a), 0, math.cos(a))
		for _, k in { -1, 1 } do
			local at = d * (radius / 2) + t * (k * run / 2) + V3(0, (top + FLOOR_SINK) / 2, 0)
			local up, back = -d, t * -k
			ART.prim(m.folder, {
				role = TEAMS.East,
				name = "Circle_East",
				shape = "Wedge",
				size = V3(top - FLOOR_SINK, radius, run),
				cf = m.origin * CFrame.fromMatrix(at, up:Cross(back), up, back),
				color = teamColor("East"),
				shadow = false,
			})
		end
	end
	box(m, "GymLine", "Circle_Split", -LINE_W / 2, LINE_W / 2, FLOOR_SINK, TOP_TOP, -radius, radius, nil, false)

	for team, role in TEAMS do
		local s = if team == "West" then -1 else 1
		local function mirrored(x0, x1): (number, number)
			return math.min(s * x0, s * x1), math.max(s * x0, s * x1)
		end
		-- end line
		local a, b = mirrored(COURT_X - LINE_W, COURT_X)
		line(a, b, -inner, inner, "Court_End")
		-- service box in front of the spawn, in the end's colour
		a, b = mirrored(BOX_X0, BOX_X1)
		box(m, role, "Service_Fill", a, b, FLOOR_SINK, PAINT_TOP, -BOX_Z, BOX_Z, teamColor(team), false)
		for _, z in { -1, 1 } do
			line(a, b, math.min(z * BOX_Z, z * (BOX_Z + LINE_W)), math.max(z * BOX_Z, z * (BOX_Z + LINE_W)), "Service_Side")
		end
		for _, x in { BOX_X0, BOX_X1 } do
			local c, d = mirrored(x - LINE_W / 2, x + LINE_W / 2)
			line(c, d, -BOX_Z, BOX_Z, "Service_End")
		end
		-- the axis: from the box to the centre circle
		a, b = mirrored(CIRCLE_D / 2 - 0.2, BOX_X0 - LINE_W / 2)
		line(a, b, -LINE_W / 2, LINE_W / 2, "Axis")
	end
end

----------------------------------------------------------------------
-- Podiums: the hidden pads made visible, so feet meet a surface
----------------------------------------------------------------------
-- A timber block with a white top edge; what is painted on it stays within
-- 0.05 above the pad's top.
local function podium(ctx: Ctx, x, z, half)
	box(ctx, "GymTimberDark", "Podium_Skirt", x - half, x + half, -0.1, PAD_TOP - 0.12, z - half, z + half)
	box(ctx, "GymLine", "Podium_Edge", x - half, x + half, PAD_TOP - 0.12, PAD_TOP - 0.01, z - half, z + half)
end

local function buildSpawnPodium(ctx: Ctx, side: string)
	local m = group(ctx, "Podium_" .. side)
	local x = if side == "West" then -SPAWN_X else SPAWN_X
	local role = TEAMS[side]
	podium(m, x, 0, SPAWN_HALF)
	local f = SPAWN_HALF - 0.35
	box(m, role, "Podium_Fill", x - f, x + f, PAD_TOP - 0.06, PAD_TOP + 0.01, -f, f, teamColor(side))
	disc(m, "GymLine", "Podium_Target", x, 0, 4.4, PAD_TOP - 0.06, PAD_TOP + 0.03, false)
	disc(m, role, "Podium_Spot", x, 0, 2.6, PAD_TOP - 0.06, PAD_TOP + 0.05, false).Color = teamColor(side) or ART.PAL[role][2]
end

-- The way out: a neutral panel and one big arrow at the door.
local function buildExitPodium(ctx: Ctx)
	local m = group(ctx, "Podium_Exit")
	podium(m, 0, EXIT_Z, EXIT_HALF)
	local f = EXIT_HALF - 0.8
	box(m, "GymVinyl", "Podium_Fill", -f, f, PAD_TOP - 0.06, PAD_TOP + 0.01, EXIT_Z - f, EXIT_Z + f)
	local base, tip, half = 30.5, 35.2, 4.8
	local y0, y1 = PAD_TOP - 0.06, PAD_TOP + 0.045
	box(m, "GymLine", "Arrow_Shaft", -1.5, 1.5, y0, y1, 25.2, base, nil, false)
	for _, s in { -1, 1 } do
		ART.prim(m.folder, {
			role = "GymLine",
			name = "Arrow_Head",
			shape = "Wedge",
			size = V3(y1 - y0, tip - base, half),
			cf = m.origin * CFrame.fromMatrix(V3(s * half / 2, (y0 + y1) / 2, (base + tip) / 2), V3(0, -s, 0), V3(0, 0, 1), V3(-s, 0, 0)),
			shadow = false,
		})
	end
end

----------------------------------------------------------------------
-- Walls, piers, slab edge
----------------------------------------------------------------------
-- half = the corner pier's half width at the same height, where the layer ends.
local LAYERS = {
	{ name = "Skirting", role = "GymTimberDark", y0 = 0, y1 = 1, n0 = -0.5, n1 = 0.35, half = 4.35 },
	{ name = "Wainscot", role = "GymWainscot", y0 = 1, y1 = 4.8, n0 = -0.5, n1 = 0.2, half = 4.2 },
	{ name = "Rail", role = "GymTimber", y0 = 4.8, y1 = 5.4, n0 = -0.5, n1 = 0.35, half = 4.35 },
	{ name = "Cap", role = "GymTimber", y0 = 11.5, y1 = 12.6, n0 = -WALL_T - 0.3, n1 = 0.3, half = 4.3 },
	{ name = "OuterPlinth", role = "GymTimberDark", y0 = -0.05, y1 = 1.2, n0 = -WALL_T - 0.35, n1 = -WALL_T + 0.5, half = 4.35 },
	-- the hall's wainscot carried round outside, so the piers' bands meet it
	{ name = "OuterWainscot", role = "GymWainscot", y0 = 1.2, y1 = 4.8, n0 = -WALL_T - 0.2, n1 = -WALL_T + 0.5, half = 4.2 },
}

local function buildWalls(ctx: Ctx)
	for _, side in { "North", "South", "East", "West" } do
		local m = group(ctx, "Wall_" .. side)
		for _, layer in LAYERS do
			local role = layer.role
			if side == "West" and layer.role == "GymWainscot" then
				role = TEAMS.West
			end
			local reach = CORNER - layer.half + 0.05
			onWall(m, side, role, layer.name, -reach, reach, layer.y0, layer.y1, layer.n0, layer.n1)
		end
	end
end

local function buildPiers(ctx: Ctx)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local m = group(ctx, "CornerPier")
			local x, z = sx * CORNER, sz * CORNER
			local function square(role, name, half, y0, y1)
				box(m, role, name, x - half, x + half, y0, y1, z - half, z + half)
			end
			square("GymTimberDark", "Skirting", 4.35, -0.02, 1.04)
			square(if sx < 0 then TEAMS.West else "GymWainscot", "Wainscot", 4.2, 1.04, 4.84)
			square("GymTimber", "Rail", 4.35, 4.84, 5.44)
			square("GymTimber", "Collar", 4.3, 11.46, 12.64)
			-- the pillar carried up at its own width, so there is no step
			square("GymWall", "Column", PIER_HALF, PILLAR_TOP, BEAM_Y1 + 0.1)
			square("GymTimber", "ColumnCap", PIER_HALF + 0.4, BEAM_Y1 + 0.1, BEAM_Y1 + 1.3)
		end
	end
end

-- The floor slab's edge, out under the wall's outer face.
local function buildSlabEdge(ctx: Ctx)
	local m = group(ctx, "SlabEdge")
	local a, b = 40, 42.15
	for _, s in { -1, 1 } do
		box(m, "GymConcrete", "Edge_NS", -b, b, -2.2, -0.05, math.min(s * a, s * b), math.max(s * a, s * b))
		box(m, "GymConcrete", "Edge_EW", math.min(s * a, s * b), math.max(s * a, s * b), -2.2, -0.05, -a, a)
	end
	box(m, "GymConcreteDark", "Underside", -37, 37, -3.4, -2, -37, 37)
end

----------------------------------------------------------------------
-- Windows
----------------------------------------------------------------------
local function buildWindows(ctx: Ctx)
	for _, side in { "North", "South", "East", "West" } do
		local m = group(ctx, "Windows_" .. side)
		local posts = if side == "North" or side == "South" then NS_POSTS else EW_POSTS
		-- the glass stops at the piers' faces: run through them it ghosts them
		onWall(m, side, "Crystal", "Glass", -PIER_FACE - 0.02, PIER_FACE + 0.02, GLASS_Y0, GLASS_Y1, GLASS_N - 0.2, GLASS_N).Transparency = GLASS_CLEAR
		onWall(m, side, "GymTimber", "Sill", -38.5, 38.5, 12.55, 13.2, GLASS_N - 0.8, -0.3)
		onWall(m, side, "GymTimber", "HeadBeam", -COLUMN_AT, COLUMN_AT, BEAM_Y0, BEAM_Y1, -2.4, -0.4)
		onWall(m, side, "GymTimber", "Transom", -38.5, 38.5, 21.6, 22.3, GLASS_N - 0.3, GLASS_N + 0.35)
		for _, u in posts do
			onWall(m, side, "GymTimber", "Post", u - 0.8, u + 0.8, 12.6, BEAM_Y0 + 0.1, -2.2, -0.45)
		end
		local marks = { -PIER_FACE }
		for _, u in posts do
			table.insert(marks, u)
		end
		table.insert(marks, PIER_FACE)
		for i = 1, #marks - 1 do
			local span = marks[i + 1] - marks[i]
			local lights = math.max(1, math.round(span / 12))
			for k = 1, lights - 1 do
				local u = marks[i] + span * k / lights
				onWall(m, side, "GymTimber", "Mullion", u - 0.25, u + 0.25, 13.1, BEAM_Y0 + 0.1, GLASS_N - 0.1, GLASS_N + 0.2)
			end
		end
	end
end

----------------------------------------------------------------------
-- Home ends (behind each spawn)
----------------------------------------------------------------------
local function buildHomeEnd(ctx: Ctx, side: string)
	local role = TEAMS[side]
	local m = group(ctx, "HomeEnd_" .. side)
	-- a solid cream bay behind the board, in front of the windows
	onWall(m, side, "GymWall", "Breast", -9, 9, 12.5, 23, -2, 0.25)
	onWall(m, side, "GymTimber", "BreastCap", -9.6, 9.6, 22.9, 23.9, -2.3, 0.45)
	onWall(m, side, "GymTimber", "BoardFrame", -7.6, 7.6, 6.4, 21.4, 0.2, 0.55)
	onWall(m, side, role, "Board", -6.9, 6.9, 7.1, 20.7, 0.4, 0.65)
	-- a plain solid shield, like the match board's
	onWall(m, side, "GymLine", "Shield", -4.4, 4.4, 13, 19, 0.6, 0.85)
	point(m, side, "GymLine", "Shield_Point", 0, 13, 4.4, 4.4, 0.6, 0.85)
	for _, u in EW_POSTS do
		onWall(m, side, "GymTimberDark", "Rod", u - 3.4, u + 3.4, 24.6, 25.1, 0.35, 0.85)
		onWall(m, side, "GymTimberDark", "Bracket", u - 0.3, u + 0.3, 24.65, 25.05, -0.6, 0.45)
		onWall(m, side, role, "Banner", u - 2.8, u + 2.8, 11, 24.7, 0.45, 0.65, teamColor(side))
		point(m, side, role, "Banner_Point", u, 11, 2.8, 3.2, 0.45, 0.65, teamColor(side))
		onWall(m, side, "GymLine", "Banner_Stripe", u - 2.85, u + 2.85, 21.2, 22.6, 0.4, 0.72)
	end
end

----------------------------------------------------------------------
-- North (the door out) and south (the match board)
----------------------------------------------------------------------
local function buildDoor(ctx: Ctx)
	local m = group(ctx, "ExitDoor")
	local function d(role, name, u0, u1, y0, y1, n0, n1)
		return onWall(m, "North", role, name, u0, u1, y0, y1, n0, n1)
	end
	d("GymPaint", "Backing", -6.05, 6.05, -0.03, 10.05, -0.4, 0.45)
	for _, s in { -1, 1 } do
		local function side(role, name, a, b, y0, y1, n0, n1)
			d(role, name, math.min(s * a, s * b), math.max(s * a, s * b), y0, y1, n0, n1)
		end
		side("GymPaint", "Jamb", 6, 7.6, -0.04, 10.1, -0.3, 0.9)
		side("GymTimberDark", "Plinth", 5.9, 7.85, -0.06, 1.3, -0.3, 1.05)
		side("GymDoor", "Leaf", 0.12, 5.7, 0.25, 9.6, 0.3, 0.65)
		side("GymPaint", "Window", 1, 2.7, 5.6, 8.6, 0.6, 0.75)
		side("GymSteel", "PushBar", 0.7, 4.8, 4.1, 4.7, 0.85, 1.05)
		side("GymSteel", "BarMount", 1, 1.4, 4.15, 4.65, 0.6, 0.9)
		side("GymSteel", "BarMount", 4.1, 4.5, 4.15, 4.65, 0.6, 0.9)
		side("GymDoorDark", "KickPlate", 0.6, 5.2, 0.55, 2.2, 0.6, 0.72)
	end
	d("GymPaint", "Head", -7.8, 7.8, 10, 11.45, -0.3, 1)
	d("GymTimber", "HeadCap", -8.4, 8.4, 11.4, 12.75, -0.3, 1.2)
	-- a clock over the door: ticks and hands, no digits
	d("GymWall", "Breast", -6, 6, 12.5, 22, -2, 0.25)
	d("GymTimber", "BreastCap", -6.6, 6.6, 21.9, 22.9, -2.3, 0.45)
	local at = wallPoint("North", 0, 17.3, 0)
	local function drum(role, name, dia, n0, n1)
		ART.prim(m.folder, {
			role = role,
			name = name,
			shape = "Cylinder",
			size = V3(n1 - n0, dia, dia),
			cf = m.origin * CFrame.new(at - V3(0, 0, (n0 + n1) / 2)) * CFrame.Angles(0, math.pi / 2, 0),
		})
	end
	drum("GymTimber", "ClockRim", 7.2, 0.2, 0.6)
	drum("GymLine", "ClockFace", 6.2, 0.3, 0.72)
	for i = 0, 11 do
		local len = if i % 3 == 0 then 0.9 else 0.45
		ART.prim(m.folder, {
			role = "GymPaint",
			name = "ClockTick",
			size = V3(0.25, len, 0.2),
			cf = m.origin * CFrame.new(at - V3(0, 0, 0.74)) * CFrame.Angles(0, 0, math.rad(i * 30))
				* CFrame.new(0, 6.2 / 2 - 0.3 - len / 2, 0),
		})
	end
	for _, hand in CLOCK_HANDS do
		ART.prim(m.folder, {
			role = "GymPaint",
			name = "ClockHand",
			size = V3(hand.width, hand.len, 0.1),
			cf = m.origin * CFrame.new(at - V3(0, 0, hand.out)) * CFrame.Angles(0, 0, math.rad(hand.angle)) * CFrame.new(0, hand.len / 2, 0),
		})
	end
	drum("GymSteel", "ClockHub", 0.55, 0.7, 1.05)
end

local function buildMatchBoard(ctx: Ctx)
	local m = group(ctx, "MatchBoard")
	local function s(role, name, u0, u1, y0, y1, n0, n1)
		return onWall(m, "South", role, name, u0, u1, y0, y1, n0, n1)
	end
	s("GymWall", "Breast", -10, 10, 12.5, 21, -2, 0.25)
	s("GymTimber", "BreastCap", -10.6, 10.6, 20.9, 21.9, -2.3, 0.45)
	s("GymTimber", "Frame", -8.6, 8.6, 7, 19.4, 0.2, 0.6)
	-- blank, split in the two ends' colours, each on its own end's side
	s(TEAMS.West, "Half_West", -7.9, -0.3, 7.7, 18.7, 0.45, 0.75)
	s(TEAMS.East, "Half_East", 0.3, 7.9, 7.7, 18.7, 0.45, 0.75)
	s("GymLine", "Divider", -0.35, 0.35, 7.6, 18.8, 0.5, 0.85)
	-- a solid white crest on each half: no outlines, which read as zeros
	for _, u in { -4.1, 4.1 } do
		s("GymLine", "Crest", u - 2.1, u + 2.1, 13, 16.2, 0.7, 0.9)
		point(m, "South", "GymLine", "Crest_Point", u, 13, 2.1, 2.4, 0.7, 0.9)
	end
end

local function buildWallBars(ctx: Ctx)
	for _, side in { "North", "South" } do
		for _, u in { -22, 22 } do
			local m = group(ctx, "WallBars")
			for _, s in { -1, 0, 1 } do
				onWall(m, side, "GymTimber", "Upright", u + s * 5 - 0.35, u + s * 5 + 0.35, 0.1, 10.4, 0.3, 0.8)
			end
			for i = 0, 4 do
				local y = 2.1 + i * 1.8
				onWall(m, side, "GymTimberDark", "Rung", u - 5.2, u + 5.2, y, y + 0.3, 0.4, 0.7)
			end
		end
	end
end

----------------------------------------------------------------------
-- Roof
----------------------------------------------------------------------
local function buildRoof(ctx: Ctx)
	for _, x in NS_POSTS do
		local m = group(ctx, "Truss")
		local function beam(role, name, w, y0, y1, z0, z1)
			box(m, role, name, x - w / 2, x + w / 2, y0, y1, z0, z1, nil, false)
		end
		beam("GymTimber", "BottomChord", 1.2, CHORD_Y0, CHORD_Y1, -TRUSS_HALF, TRUSS_HALF)
		beam("GymTimber", "TopChord", 1, TOP_Y0, TOP_Y1, -TRUSS_HALF, TRUSS_HALF)
		local first, last = -TRUSS_HALF + 0.7, TRUSS_HALF - 0.7
		local panel = (last - first) / TRUSS_PANELS
		for i = 0, TRUSS_PANELS do
			local z = first + panel * i
			beam("GymTimber", "Upright", 0.9, CHORD_Y1 - 0.1, TOP_Y0 + 0.1, z - 0.45, z + 0.45)
		end
		local rise = TOP_Y0 - CHORD_Y1
		for i = 0, TRUSS_PANELS - 1 do
			local z = first + panel * (i + 0.5)
			local dir = if i < TRUSS_PANELS / 2 then 1 else -1
			ART.prim(m.folder, {
				role = "GymTimberDark",
				name = "Diagonal",
				size = V3(0.7, 0.7, math.sqrt(panel ^ 2 + rise ^ 2) - 1.2),
				cf = m.origin * CFrame.new(x, (CHORD_Y1 + TOP_Y0) / 2, z) * CFrame.Angles(dir * math.atan2(rise, panel), 0, 0),
				shadow = false,
			})
		end
		for _, z in LAMP_Z do
			local y = LAMP_Y
			disc(m, "GymLamp", "LampGlow", x, z, 3.6, y, y + 0.4, false)
			ART.lampShade(m.folder, m.origin * CFrame.new(x, y - 0.05, z), 4.8, 1.75)
			disc(m, "GymTimberDark", "LampCord", x, z, 0.3, y + 1.65, CHORD_Y0 + 0.1, false)
		end
	end
end

----------------------------------------------------------------------
-- The greybox: recolour, hide, restore
----------------------------------------------------------------------
local function greyParts(model: Instance): { BasePart }
	local found = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			table.insert(found, child)
		end
	end
	return found
end

local function restore(model: Instance)
	for _, part in greyParts(model) do
		local was = ORIGINAL[part.Name]
		if was then
			part.Material = (Enum.Material :: any)[was.mat]
			part.Color = Color3.fromHex(was.color)
			part.Transparency = was.t
		end
	end
	local light = model:FindFirstChild("ReturnGlow") and (model :: any).ReturnGlow:FindFirstChildOfClass("PointLight")
	if light then
		light.Color = Color3.fromHex(ORIGINAL_LIGHT.color)
		light.Brightness = ORIGINAL_LIGHT.brightness
	end
end

local function reskin(model: Instance)
	local function paint(part: BasePart, role: string)
		part.Material = ART.PAL[role][1]
		part.Color = ART.PAL[role][2]
	end
	for _, part in greyParts(model) do
		if part.Name == "Floor" then
			paint(part, "GymTimberDark") -- shows only in the board joints
		elseif part.Name:match("^Wall_") or part.Name == "Pillar_Corner" then
			paint(part, "GymWall")
		elseif part.Name:match("^SpawnPad_") or part.Name == "LobbyReturnPad" then
			part.Transparency = 1 -- under 2 studs tall: no BlocksSight needed
		elseif part.Name == "ReturnGlow" then
			part.Transparency = 1
			local light = part:FindFirstChildOfClass("PointLight")
			if light then
				light.Color = ART.PAL.GymLine[2]
				light.Brightness = SOFT_LIGHT_BRIGHTNESS
			end
		end
	end
end

----------------------------------------------------------------------
-- Audit
----------------------------------------------------------------------
local function extents(part: BasePart, origin: CFrame): (Vector3, Vector3)
	local rel = origin:ToObjectSpace(part.CFrame)
	local s = part.Size / 2
	local r, u, l = rel.XVector, rel.YVector, rel.ZVector
	local half = V3(
		math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
		math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
		math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
	)
	return rel.Position - half, rel.Position + half
end

-- Over a pad's footprint and no higher than its podium.
local function onPodium(lo: Vector3, hi: Vector3): boolean
	for _, p in { { -SPAWN_X, 0, SPAWN_HALF }, { SPAWN_X, 0, SPAWN_HALF }, { 0, EXIT_Z, EXIT_HALF } } do
		local x, z, half = p[1], p[2], p[3] + 0.001
		if lo.X >= x - half and hi.X <= x + half and lo.Z >= z - half and hi.Z <= z + half and hi.Y <= PAD_TOP + 0.051 then
			return true
		end
	end
	return false
end

local function checkGreybox(model: Instance, problem: (string) -> ())
	local floor = model:FindFirstChild("Floor") :: BasePart
	local seen: { [string]: number } = {}
	for _, part in greyParts(model) do
		if part:GetAttribute("GreyboxPass") then
			continue -- the invisible walls of greybox/bounds.luau
		end
		local was = ORIGINAL[part.Name]
		if not was then
			problem("unknown greybox part " .. part.Name)
			continue
		end
		seen[part.Name] = (seen[part.Name] or 0) + 1
		local offset = part.Position - floor.Position
		local placed = false
		for _, at in was.at do
			placed = placed or (offset - at).Magnitude < 0.001
		end
		local _, _, _, r00, _, _, _, r11, _, _, _, r22 = part.CFrame:GetComponents()
		if not placed or r00 < 0.9999 or r11 < 0.9999 or r22 < 0.9999 then
			problem(part.Name .. ": CFrame changed")
		end
		if (part.Size - was.size).Magnitude > 0.001 then
			problem(part.Name .. ": Size changed")
		end
		if part.CanCollide ~= was.collide or not part.CanQuery or not part.Anchored then
			problem(part.Name .. ": collision changed")
		end
		local tags = table.concat(CollectionService:GetTags(part), ",")
		if tags ~= (was.tag or "") then
			problem(part.Name .. ": tags are " .. tags)
		end
		local expect = { ArenaId = model.Name }
		for key, value in was.attrs or {} do
			expect[key] = value
		end
		local attrs = part:GetAttributes()
		attrs.BlocksSight = nil
		for key, value in attrs do
			if expect[key] ~= value then
				problem(part.Name .. ": attribute " .. key .. " changed")
			end
		end
		for key in expect do
			if attrs[key] == nil then
				problem(part.Name .. ": attribute " .. key .. " missing")
			end
		end
		if part.CanCollide and part.Transparency >= 1 and part.Size.Y > 2 and not part:GetAttribute("BlocksSight") then
			problem(part.Name .. ": hidden, tall and without BlocksSight")
		end
	end
	for name, was in ORIGINAL do
		if seen[name] ~= #was.at then
			problem(string.format("%s: %d of %d present", name, seen[name] or 0, #was.at))
		end
	end
end

-- Two axis-aligned boxes with faces looking the same way on one plane, where
-- nothing else covers the shared patch, would flicker.
local function checkCoplanar(boxes, problem: (string) -> ())
	local function covered(p: Vector3, a, b): boolean
		for _, c in boxes do
			if c ~= a and c ~= b and c.lo.X < p.X and c.hi.X > p.X and c.lo.Y < p.Y and c.hi.Y > p.Y and c.lo.Z < p.Z and c.hi.Z > p.Z then
				return true
			end
		end
		return false
	end
	local axes = { "X", "Y", "Z" }
	local found = {}
	for i = 1, #boxes do
		local a = boxes[i]
		for j = i + 1, #boxes do
			local b = boxes[j]
			for k, axis in axes do
				for _, side in { "lo", "hi" } do
					local va = a[side][axis]
					if math.abs(va - b[side][axis]) < 0.004 then
						local p, q = axes[k % 3 + 1], axes[(k + 1) % 3 + 1]
						local p0, p1 = math.max(a.lo[p], b.lo[p]), math.min(a.hi[p], b.hi[p])
						local q0, q1 = math.max(a.lo[q], b.lo[q]), math.min(a.hi[q], b.hi[q])
						if p1 - p0 > 0.02 and q1 - q0 > 0.02 then
							local at = { [axis] = va + (if side == "hi" then 0.002 else -0.002), [p] = (p0 + p1) / 2, [q] = (q0 + q1) / 2 }
							-- the underside of the floor layers is inside the slab
							if not covered(V3(at.X, at.Y, at.Z), a, b) then
								local key = a.name .. " / " .. b.name .. " (" .. axis .. " " .. side .. ")"
								if not found[key] then
									found[key] = true
									problem("coplanar faces: " .. key .. string.format(" at %.1f, %.1f, %.1f", at.X, at.Y, at.Z))
								end
							end
						end
					end
				end
			end
		end
	end
end

local function audit(model: Instance, origin: CFrame): string
	local problems: { string } = {}
	local function problem(text: string)
		if #problems < 30 then
			table.insert(problems, text)
		end
	end
	checkGreybox(model, problem)
	local folder = model:FindFirstChild(FOLDER) :: Instance
	local parts = 0
	local boxes = {}
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
			local solid = isSolid(d)
			if d.CanCollide ~= solid or d.CanQuery ~= solid or d.CanTouch or not d.Anchored then
				problem(d.Name .. " has the wrong collision, touches or is loose")
			end
			if #CollectionService:GetTags(d) > 0 or next(d:GetAttributes()) ~= nil then
				problem(d.Name .. " carries a tag or an attribute")
			end
			if (d:IsA("MeshPart") and not ART.isMeshProp(d)) or d:IsA("UnionOperation") then
				problem(d.Name .. " is not a primitive or a mesh prop")
			end
			local lo, hi = extents(d, origin)
			if d.Material == Enum.Material.Neon and (d.Name ~= "LampGlow" or lo.Y < 25.99) then
				problem(d.Name .. " is neon where it must not be")
			end
			-- the open floor: above 0.2 and under +24 only within 2.5 of a wall
			-- (the corner trim stands 0.35 off the pillars, which already reach 2)
			if not onPodium(lo, hi) and hi.Y > 0.201 and lo.Y < 24 and lo.X < 35.5 and hi.X > -35.5 and lo.Z < 35.5 and hi.Z > -35.5 then
				problem(string.format("%s stands in the open floor (y %.2f..%.2f)", d.Name, lo.Y, hi.Y))
			end
			if d:IsA("Part") and d.Shape == Enum.PartType.Block then
				local r = origin:ToObjectSpace(d.CFrame)
				if math.max(math.abs(r.XVector.X), math.abs(r.XVector.Y), math.abs(r.XVector.Z)) > 0.9999
					and math.max(math.abs(r.YVector.X), math.abs(r.YVector.Y), math.abs(r.YVector.Z)) > 0.9999
				then
					table.insert(boxes, { name = d.Name, lo = lo, hi = hi })
				end
			end
		elseif d:IsA("Light") then
			problem("unexpected light " .. d:GetFullName())
		end
	end
	for _, part in greyParts(model) do
		if part.Transparency < 1 then
			local lo, hi = extents(part, origin)
			table.insert(boxes, { name = part.Name, lo = lo, hi = hi })
		end
	end
	checkCoplanar(boxes, problem)
	if parts > PART_BUDGET then
		problem("over the part budget")
	end
	local lines = { string.format("%s: %d art parts, 0 lights", model.Name, parts), "problems: " .. #problems }
	for _, text in problems do
		table.insert(lines, "  " .. text)
	end
	return table.concat(lines, "\n")
end

----------------------------------------------------------------------
-- `shared` is how an execute_luau call passes the undo flag in (see the header).
-- selene: allow(global_usage)
local undo = shared.DuelDressUndo == true
-- selene: allow(global_usage)
shared.DuelDressUndo = nil

local pads = workspace:FindFirstChild("DuelPads")
assert(pads, "Workspace.DuelPads is missing")

local reports = {}
ART.run(if undo then "Duel undress" else "Duel dress", function()
	for _, name in ARENAS do
		local model = pads:FindFirstChild(name)
		assert(model, "Workspace.DuelPads." .. name .. " is missing")
		local old = model:FindFirstChild(FOLDER)
		if old then
			old:Destroy()
		end
		restore(model)
		if undo then
			continue
		end
		local floor = model:FindFirstChild("Floor") :: BasePart
		local origin = floor.CFrame * CFrame.new(0, floor.Size.Y / 2, 0)
		local folder = Instance.new("Folder")
		folder.Name = FOLDER
		local ctx: Ctx = { folder = folder, origin = origin }
		buildFloor(ctx)
		buildSpawnPodium(ctx, "West")
		buildSpawnPodium(ctx, "East")
		buildExitPodium(ctx)
		buildWalls(ctx)
		buildPiers(ctx)
		buildSlabEdge(ctx)
		buildWindows(ctx)
		buildHomeEnd(ctx, "West")
		buildHomeEnd(ctx, "East")
		buildDoor(ctx)
		buildMatchBoard(ctx)
		buildWallBars(ctx)
		buildRoof(ctx)
		makeSolid(folder)
		folder.Parent = model
		reskin(model)
		table.insert(reports, audit(model, origin))
		task.wait()
	end
end)

return if undo then "Duel arenas restored to greybox" else table.concat(reports, "\n")
