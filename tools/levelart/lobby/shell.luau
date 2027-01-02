-- Lobby shell: the court floor and its painted lines, the north, south and west
-- walls, the four corner piers, the roof trusses, pendant lamps and their
-- lights (lobby/README.md). Wall and truss recipes follow the gym kits.
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("lobby/shell.luau")
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local V3 = Vector3.new
local FY = ART.LOBBY_FLOOR_Y

-- The room, from layout.luau: wall centre lines, and the inner collision faces.
local WEST_X, EAST_X, SOUTH_Z, NORTH_Z = -704, -530, -42, 98
local WALL_T = 4
local IN_W, IN_S, IN_N = WEST_X + WALL_T / 2, SOUTH_Z + WALL_T / 2, NORTH_Z - WALL_T / 2
local MID_Z = (SOUTH_Z + NORTH_Z) / 2

-- Floor. All heights are over the collision floor's top.
local BOARD_TOP, PAINT_TOP, LINE_TOP = 0.15, 0.2, 0.25
local INLAY = 0.2
local BOARD_BOTTOM = -0.2
local BORDER = 7 -- from the wall centre line: 5 of it shows inside the walls
local BOARD_ROWS = 28
local BOARD_PIECES = 3
local BOARD_JOINT = 0.06
local DARK_EVERY = 11
local LINE_END_X = -584 -- paint stops here; the doors' side is theirs
local LINE_W = 0.6
local BAYS = { { x0 = -654, x1 = -590, z0 = 44, z1 = 84 }, { x0 = -654, x1 = -590, z0 = -28, z1 = 12 } }
local KEY_DEPTH, KEY_HALF = 10, 8
local SPAWN_X, SPAWN_Z = -655, 28
-- The spawn stands on a basketball centre circle: thin lines on bare boards. No
-- nested discs or studs round the rim: that read as a flying saucer (user, 2026-12-29).
local CIRCLE_DIA = 31 -- outside edge of the painted ring
local CIRCLE_CHORDS = 72
local CHORD_LIFT = 0.01 -- every other chord, so overlapping ends never share a plane
local JUMP_DIA = 9 -- the solid circle in the middle, over its own white line
local AISLE_Z = { 16, 40 }
local AISLE_X0 = -643
local AISLE_BAND = 1.6

-- Walls. `n` is measured inward from the collision face (negative = inside it).
-- `pier` is the half width of the corner pier at the same height band, so a
-- wall layer ends exactly on the pier's matching face.
local LAYER = {
	core = { role = "GymWall", y0 = -0.6, y1 = 32.3, n = -0.3, pier = 4.7 },
	skirting = { role = "GymTimberDark", y0 = -0.4, y1 = 1.4, n = 0.05, pier = 5.05 },
	wainscot = { role = "GymWainscot", y0 = 1.4, y1 = 6.3, n = -0.1, pier = 4.9 },
	rail = { role = "GymTimber", y0 = 6.3, y1 = 7.1, n = 0.1, pier = 5.1 },
	picture = { role = "GymTimber", y0 = 28.6, y1 = 29.2, n = 0.05, pier = 4.7 },
}
local LAYER_BACK = -0.6 -- how far a trim layer is buried in the core
local CAP_Y0, CAP_Y1 = 32, 33.4
local CAP_FRONT = 0.2
local CAP_BACK = -4.3
local POST_W, POST_FRONT = 1.4, 0.15
local POST_BACK = -0.8
local POSTS_X = { -660, -630, -600, -570 } -- north and south walls
local RESERVED_X1 = -660 -- the south wall west of this stays plain
local WINDOW_W, WINDOW_Y0, WINDOW_Y1 = 14, 12, 26
-- Plain wall behind the noticeboards (noticeboard.luau): no window of the north or
-- south wall whose centre lies in this stretch.
local NOTICEBOARD_X0, NOTICEBOARD_X1 = -658, -602
local DOOR_HALF = 13 -- the entrance doors' clear half width
local JAMB_W = 2
local DOOR_H = 19.8
local BOARD_Y1 = 23.8
local HEAD_Y1 = 25.2
local WEST_POSTS_Z = { -13, 69 }
local CLOCK_Y, CLOCK_D = 29, 5.6
-- Nearly opposed, as on the island's clock tower, so they never read as V or L.
local CLOCK_HANDS = {
	{ angle = 210, len = 1.4, width = 0.34, out = 0.68 },
	{ angle = 48, len = 2, width = 0.22, out = 0.76 },
}

-- Corner piers.
local PIER_TOP = 35.6
local PIER_CAP_Y1 = 37.2
local PIER_CAP_HALF = 5.3

-- Roof. Trusses span north-south. None carries lamps east of -600, so nothing
-- hangs across the sight line from the spawn to the door signs (38 over the pads),
-- and none stands between x -568 and the signs for the same reason.
local TRUSS_X = { -690, -660, -630, -600, -570, -538 }
local LAMP_LAST_X = -600
local LAMP_Z = { -8, 28, 64 }
local BEARING_Y1 = 34.6
local CHORD_H, CHORD_W = 1.6, 1.4
local TOP_Y0, TOP_Y1 = 43.4, 44.8
local TOP_W = 1.2
local END_W = 1.4
local PANELS = 8
local UPRIGHT_W = 1
local DIAGONAL_W = 0.9
local DIAGONAL_TRIM = 1.6
local LAMP_BOTTOM = 30
local LIGHT_RANGE, LIGHT_BRIGHTNESS = 48, 0.35

local rng = Random.new(2512)

-- A box from its extents: x and z in the world, y over the floor.
local function box(parent: Instance, role: string, x0, x1, y0, y1, z0, z1, name: string, color: Color3?, shadow: boolean?)
	return ART.prim(parent, {
		role = role,
		name = name,
		size = V3(x1 - x0, y1 - y0, z1 - z0),
		cf = CFrame.new((x0 + x1) / 2, FY + (y0 + y1) / 2, (z0 + z1) / 2),
		color = color,
		shadow = shadow,
	})
end

-- Upright cylinder, a flat disc on the floor.
local function disc(parent: Instance, role: string, x, z, dia: number, y0, y1, name: string, shadow: boolean?)
	return ART.prim(parent, {
		role = role,
		name = name,
		shape = "Cylinder",
		size = V3(y1 - y0, dia, dia),
		cf = CFrame.new(x, FY + (y0 + y1) / 2, z) * CFrame.Angles(0, 0, math.pi / 2),
		shadow = shadow,
	})
end

local function model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

----------------------------------------------------------------------
-- Floor
----------------------------------------------------------------------
local function buildFloor(folder: Instance)
	local m = model(folder, "Floor")
	-- under the boards, so a board joint never shows the sky
	box(m, "GymTimberDark", WEST_X + 0.1, EAST_X - 0.1, -0.8, 0, SOUTH_Z + 0.1, NORTH_Z - 0.1, "Backing")

	local x0, x1 = WEST_X + BORDER, EAST_X - BORDER
	local z0, z1 = SOUTH_Z + BORDER, NORTH_Z - BORDER
	box(m, "GymRunoff", WEST_X, EAST_X, BOARD_BOTTOM, BOARD_TOP, SOUTH_Z, z0, "Border_South")
	box(m, "GymRunoff", WEST_X, EAST_X, BOARD_BOTTOM, BOARD_TOP, z1, NORTH_Z, "Border_North")
	box(m, "GymRunoff", WEST_X, x0, BOARD_BOTTOM, BOARD_TOP, z0, z1, "Border_West")
	box(m, "GymRunoff", x1, EAST_X, BOARD_BOTTOM, BOARD_TOP, z0, z1, "Border_East")

	local width = (z1 - z0) / BOARD_ROWS
	local n = 0
	for row = 1, BOARD_ROWS do
		local za = z0 + width * (row - 1)
		local cuts = { x0 }
		for i = 1, BOARD_PIECES - 1 do
			table.insert(cuts, x0 + (x1 - x0) * i / BOARD_PIECES + rng:NextNumber(-18, 18))
		end
		table.insert(cuts, x1)
		for i = 1, BOARD_PIECES do
			n += 1
			local role = if n % DARK_EVERY == 4 then "GymFloorDark" else "GymFloor"
			box(m, role, cuts[i] + BOARD_JOINT / 2, cuts[i + 1] - BOARD_JOINT / 2, BOARD_BOTTOM, BOARD_TOP,
				za + BOARD_JOINT / 2, za + width - BOARD_JOINT / 2, "Board_" .. n, ART.shade(role, rng:NextNumber(-0.02, 0.02)))
		end
	end

	local lines = model(folder, "CourtLines")
	local function line(a, b, c, d, name)
		box(lines, "GymLine", a, b, LINE_TOP - INLAY, LINE_TOP, c, d, name, nil, false)
	end
	local function paint(a, b, c, d, name)
		box(lines, "GymPaint", a, b, PAINT_TOP - INLAY, PAINT_TOP, c, d, name, nil, false)
	end

	-- boundary of the hall floor, stopping short of the doors' side
	local e0, e1, s0 = z0 + 0.1, z1 - 0.1, x0 + 0.1
	line(s0, LINE_END_X, e0, e0 + LINE_W, "Boundary_South")
	line(s0, LINE_END_X, e1 - LINE_W, e1, "Boundary_North")
	line(s0, s0 + LINE_W, e0 + LINE_W, e1 - LINE_W, "Boundary_West")

	-- the two practice courts
	for i, bay in BAYS do
		local tag = "Bay" .. i .. "_"
		local mid = (bay.z0 + bay.z1) / 2
		line(bay.x0, bay.x1, bay.z0, bay.z0 + LINE_W, tag .. "Side")
		line(bay.x0, bay.x1, bay.z1 - LINE_W, bay.z1, tag .. "Side")
		line(bay.x0, bay.x0 + LINE_W, bay.z0 + LINE_W, bay.z1 - LINE_W, tag .. "End")
		line(bay.x1 - LINE_W, bay.x1, bay.z0 + LINE_W, bay.z1 - LINE_W, tag .. "End")
		local cx = (bay.x0 + bay.x1) / 2
		line(cx - LINE_W / 2, cx + LINE_W / 2, bay.z0 + LINE_W, bay.z1 - LINE_W, tag .. "Centre")
		for _, s in { -1, 1 } do
			local outer = if s < 0 then bay.x0 + LINE_W else bay.x1 - LINE_W
			local inner = outer - s * KEY_DEPTH
			paint(math.min(outer, inner), math.max(outer, inner), mid - KEY_HALF, mid + KEY_HALF, tag .. "Key")
			local edge = inner - s * LINE_W
			line(math.min(inner, edge), math.max(inner, edge), mid - KEY_HALF - LINE_W, mid + KEY_HALF + LINE_W, tag .. "KeyEnd")
			for _, k in { -1, 1 } do
				local za, zb = mid + k * KEY_HALF, mid + k * (KEY_HALF + LINE_W)
				line(math.min(outer, inner), math.max(outer, inner), math.min(za, zb), math.max(za, zb), tag .. "KeySide")
			end
		end
	end

	-- the aisle from the spawn circle to the middle door
	for i, z in AISLE_Z do
		local toCentre = if z < SPAWN_Z then 1 else -1
		paint(AISLE_X0, LINE_END_X, z - AISLE_BAND / 2, z + AISLE_BAND / 2, "Aisle_Band_" .. i)
		local za = z + toCentre * AISLE_BAND / 2
		local zb = za + toCentre * LINE_W
		line(AISLE_X0, LINE_END_X, math.min(za, zb), math.max(za, zb), "Aisle_Line_" .. i)
	end

	-- the centre circle under the spawn. The ring is chords, not a disc, so the
	-- boards show inside it.
	local mid = CIRCLE_DIA / 2 - LINE_W / 2
	local chord = CIRCLE_DIA * math.tan(math.pi / CIRCLE_CHORDS)
	for i = 0, CIRCLE_CHORDS - 1 do
		local top = LINE_TOP + if i % 2 == 0 then 0 else CHORD_LIFT
		ART.prim(lines, {
			role = "GymLine",
			name = "CentreCircle_Ring",
			size = V3(LINE_W, INLAY, chord),
			cf = CFrame.new(SPAWN_X, FY + top - INLAY / 2, SPAWN_Z)
				* CFrame.Angles(0, 2 * math.pi * i / CIRCLE_CHORDS, 0)
				* CFrame.new(mid, 0, 0),
			shadow = false,
		})
	end
	-- the halfway line, from the ring to the jump circle on both sides
	local jump = JUMP_DIA / 2
	for _, s in { -1, 1 } do
		local za, zb = SPAWN_Z + s * (jump - LINE_W / 2), SPAWN_Z + s * (CIRCLE_DIA / 2 - LINE_W)
		line(SPAWN_X - LINE_W / 2, SPAWN_X + LINE_W / 2, math.min(za, zb), math.max(za, zb), "CentreCircle_Halfway")
	end
	local lineTop = LINE_TOP + 0.05
	local paintTop = lineTop + 0.05
	disc(lines, "GymLine", SPAWN_X, SPAWN_Z, JUMP_DIA, lineTop - INLAY, lineTop, "CentreCircle_JumpLine", false)
	disc(lines, "GymPaint", SPAWN_X, SPAWN_Z, JUMP_DIA - 2 * LINE_W, paintTop - INLAY, paintTop, "CentreCircle_Jump", false)
end

----------------------------------------------------------------------
-- Walls
----------------------------------------------------------------------
type Place = (role: string, u0: number, u1: number, y0: number, y1: number, n0: number, n1: number, name: string) -> BasePart

-- `u` runs along the wall (world x, or z on the west wall), `n` inward.
local function placer(parent: Instance, side: string): Place
	return function(role, u0, u1, y0, y1, n0, n1, name)
		if side == "South" then
			return box(parent, role, u0, u1, y0, y1, IN_S + n0, IN_S + n1, name)
		elseif side == "North" then
			return box(parent, role, u0, u1, y0, y1, IN_N - n1, IN_N - n0, name)
		end
		return box(parent, role, IN_W + n0, IN_W + n1, y0, y1, u0, u1, name)
	end
end

-- The layered wall between the two corner piers at `lo` and `hi` (their centres).
-- `gap` leaves the lower trim out where the entrance doors stand.
local function wallLayers(put: Place, lo: number, hi: number, gap: { number }?)
	local core = LAYER.core
	put(core.role, lo + core.pier, hi - core.pier, core.y0, core.y1, -WALL_T, core.n, "Wall")
	for _, key in { "skirting", "wainscot", "rail", "picture" } do
		local layer = LAYER[key]
		local spans = { { lo + layer.pier, hi - layer.pier } }
		if gap and layer.y0 < HEAD_Y1 then
			spans = { { lo + layer.pier, gap[1] }, { gap[2], hi - layer.pier } }
		end
		for _, span in spans do
			-- the picture rail has no band on the pier, so it runs into the pier's core
			local sink = if key == "picture" then 0.1 else 0
			put(layer.role, span[1] - (if span[1] == lo + layer.pier then sink else 0),
				span[2] + (if span[2] == hi - layer.pier then sink else 0), layer.y0, layer.y1, LAYER_BACK, layer.n, key)
		end
	end
	put("GymTimber", lo + core.pier - 0.2, hi - core.pier + 0.2, CAP_Y0, CAP_Y1, CAP_BACK, CAP_FRONT, "Cap")
end

local function post(put: Place, u: number)
	put("GymTimber", u - POST_W / 2, u + POST_W / 2, -0.5, LAYER.core.y1 + 0.2, POST_BACK, POST_FRONT, "Post")
end

local function window(put: Place, u: number)
	local h = WINDOW_W / 2
	local y0, y1 = WINDOW_Y0, WINDOW_Y1
	put("GymTimber", u - h, u + h, y0, y1, -0.5, -0.1, "WindowFrame")
	put("Crystal", u - h + 0.6, u + h - 0.6, y0 + 0.6, y1 - 0.6, -0.4, 0, "WindowGlass")
	put("GymTimber", u - 0.25, u + 0.25, y0 + 0.4, y1 - 0.4, -0.35, 0.1, "Mullion")
	put("GymTimber", u - h + 0.4, u + h - 0.4, y1 - 4.5, y1 - 4, -0.3, 0.05, "Transom")
	put("GymTimber", u - h - 0.5, u + h + 0.5, y0 - 0.6, y0 + 0.1, -0.45, 0.35, "Sill")
	put("GymTimber", u - h - 0.3, u + h + 0.3, y1 - 0.1, y1 + 0.6, -0.45, 0.2, "Lintel")
end

local function buildSideWall(folder: Instance, side: string)
	local m = model(folder, "Wall_" .. side)
	local put = placer(m, side)
	wallLayers(put, WEST_X, EAST_X)
	for _, x in POSTS_X do
		post(put, x)
	end
	local bounds = { WEST_X + LAYER.core.pier }
	for _, x in POSTS_X do
		table.insert(bounds, x)
	end
	table.insert(bounds, EAST_X - LAYER.core.pier)
	for i = 1, #bounds - 1 do
		local centre = (bounds[i] + bounds[i + 1]) / 2
		local isReserved = side == "South" and centre < RESERVED_X1
		local isBehindBoard = centre > NOTICEBOARD_X0 and centre < NOTICEBOARD_X1
		if not (isReserved or isBehindBoard) then
			window(put, centre)
		end
	end
end

-- The school's front entrance: a shut pair of doors, no glow.
local function buildEntrance(folder: Instance)
	local m = model(folder, "Entrance")
	local d = placer(m, "West")
	local c = MID_Z
	for _, s in { -1, 1 } do
		local function span(a: number, b: number): (number, number)
			return math.min(c + s * a, c + s * b), math.max(c + s * a, c + s * b)
		end
		local a, b = span(DOOR_HALF, DOOR_HALF + JAMB_W)
		d("GymTimber", a, b, -0.5, HEAD_Y1, -0.6, 0.6, "Jamb")
		a, b = span(0.1, DOOR_HALF)
		d("GymTimber", a, b, -0.3, DOOR_H, -0.6, 0, "Leaf")
		a, b = span(1.4, DOOR_HALF - 1.6)
		d("GymTimberDark", a, b, 10.4, 18, -0.5, 0.1, "PaneFrame")
		a, b = span(2, DOOR_HALF - 2.2)
		d("Crystal", a, b, 11, 17.4, -0.4, 0.15, "Pane")
		a, b = span(1.4, DOOR_HALF - 1.6)
		d("GymTimberDark", a, b, 2.6, 6, -0.5, 0.1, "Panel")
		a, b = span(0.6, DOOR_HALF - 0.6)
		d("GymSteel", a, b, 0.5, 1.9, -0.5, 0.15, "KickPlate")
		a, b = span(1, DOOR_HALF - 1)
		d("GymSteelLight", a, b, 7.6, 8.3, 0.35, 0.7, "PushBar")
		for _, at in { 1.6, DOOR_HALF - 2.2 } do
			a, b = span(at, at + 0.6)
			d("GymSteel", a, b, 7.4, 8.5, -0.3, 0.45, "BarMount")
		end
	end
	d("GymPaint", c - 0.2, c + 0.2, -0.45, DOOR_H - 0.1, -0.7, -0.15, "MeetingGap")
	d("GymSteel", c - DOOR_HALF - 0.1, c + DOOR_HALF + 0.1, -0.1, 0.35, -0.5, 0.8, "Threshold")
	d("GymTimber", c - DOOR_HALF, c + DOOR_HALF, DOOR_H, DOOR_H + 0.9, -0.6, 0.4, "Transom")
	d("GymPaint", c - DOOR_HALF, c + DOOR_HALF, DOOR_H + 0.9, BOARD_Y1, -0.6, 0.15, "LintelBoard")
	d("GymTimber", c - DOOR_HALF - JAMB_W - 0.6, c + DOOR_HALF + JAMB_W + 0.6, BOARD_Y1, HEAD_Y1 + 0.4, -0.5, 0.75, "Head")

	-- a clock over the doors: ticks and hands, no digits
	local at = V3(IN_W, FY + CLOCK_Y, c)
	local function drum(role, dia, n0, n1, name)
		ART.prim(m, {
			role = role,
			name = name,
			shape = "Cylinder",
			size = V3(n1 - n0, dia, dia),
			cf = CFrame.new(at + V3((n0 + n1) / 2, 0, 0)),
		})
	end
	drum("GymTimber", CLOCK_D + 0.8, -0.3, 0.45, "ClockRim")
	drum("GymLine", CLOCK_D, -0.2, 0.55, "ClockFace")
	for i = 0, 11 do
		local long = i % 3 == 0
		local len = if long then 0.8 else 0.45
		ART.prim(m, {
			role = "GymPaint",
			name = "ClockTick",
			size = V3(0.2, len, 0.22),
			cf = CFrame.new(at + V3(0.55, 0, 0)) * CFrame.Angles(math.rad(i * 30), 0, 0) * CFrame.new(0, CLOCK_D / 2 - 0.25 - len / 2, 0),
		})
	end
	for _, hand in CLOCK_HANDS do
		ART.prim(m, {
			role = "GymPaint",
			name = "ClockHand",
			size = V3(0.1, hand.len, hand.width),
			cf = CFrame.new(at + V3(hand.out, 0, 0)) * CFrame.Angles(math.rad(hand.angle), 0, 0) * CFrame.new(0, hand.len / 2, 0),
		})
	end
	drum("GymSteel", 0.5, 0.5, 0.85, "ClockHub")
end

local function buildWestWall(folder: Instance)
	local m = model(folder, "Wall_West")
	local put = placer(m, "West")
	local doorOuter = DOOR_HALF + JAMB_W
	wallLayers(put, SOUTH_Z, NORTH_Z, { MID_Z - doorOuter, MID_Z + doorOuter })
	for _, z in WEST_POSTS_Z do
		post(put, z)
	end
	local lo, hi = SOUTH_Z + LAYER.core.pier, NORTH_Z - LAYER.core.pier
	for _, span in {
		{ lo, WEST_POSTS_Z[1] },
		{ WEST_POSTS_Z[1], MID_Z - doorOuter },
		{ MID_Z + doorOuter, WEST_POSTS_Z[2] },
		{ WEST_POSTS_Z[2], hi },
	} do
		window(put, (span[1] + span[2]) / 2)
	end
	buildEntrance(folder)
end

----------------------------------------------------------------------
-- Corner piers
----------------------------------------------------------------------
local function buildPier(folder: Instance, x: number, z: number)
	local m = model(folder, "CornerPier")
	local function square(role, half, y0, y1, name)
		box(m, role, x - half, x + half, y0, y1, z - half, z + half, name)
	end
	square(LAYER.core.role, LAYER.core.pier, LAYER.core.y0, PIER_TOP, "Core")
	for _, key in { "skirting", "wainscot", "rail" } do
		local layer = LAYER[key]
		square(layer.role, layer.pier, layer.y0, layer.y1, key)
	end
	square("GymTimber", LAYER.picture.pier + 0.2, PIER_TOP - 2.4, PIER_TOP - 1.8, "Collar")
	square("GymTimber", PIER_CAP_HALF, PIER_TOP, PIER_CAP_Y1 - 0.5, "Cap")
	square("GymTimberDark", PIER_CAP_HALF - 1, PIER_CAP_Y1 - 0.5, PIER_CAP_Y1, "CapTop")
	-- a timber post down the corner that looks into the room
	local sx = if x < (WEST_X + EAST_X) / 2 then 1 else -1
	local sz = if z < MID_Z then 1 else -1
	local cx, cz = x + sx * (LAYER.core.pier - 0.35), z + sz * (LAYER.core.pier - 0.35)
	box(m, "GymTimber", cx - 0.65, cx + 0.65, -0.5, PIER_TOP - 0.2, cz - 0.65, cz + 0.65, "CornerPost")
end

----------------------------------------------------------------------
-- Roof
----------------------------------------------------------------------
local function buildTruss(folder: Instance, x: number)
	local m = model(folder, "Truss")
	local function beam(role, w, y0, y1, z0, z1, name)
		return box(m, role, x - w / 2, x + w / 2, y0, y1, z0, z1, name, nil, false)
	end
	local chordY1 = BEARING_Y1 + CHORD_H
	-- the ends rest on the wall caps
	beam("GymTimberDark", 2.6, CAP_Y1, BEARING_Y1, SOUTH_Z, IN_S + 0.4, "Bearing")
	beam("GymTimberDark", 2.6, CAP_Y1, BEARING_Y1, IN_N - 0.4, NORTH_Z, "Bearing")
	beam("GymTimber", CHORD_W, BEARING_Y1, chordY1, SOUTH_Z - 0.2, NORTH_Z + 0.2, "BottomChord")
	beam("GymTimber", TOP_W, TOP_Y0, TOP_Y1, SOUTH_Z, NORTH_Z, "TopChord")
	local first, last = SOUTH_Z + 1, NORTH_Z - 1
	beam("GymTimber", END_W + 0.4, chordY1, TOP_Y0, first - 0.7, first + 0.7, "EndPost")
	beam("GymTimber", END_W + 0.4, chordY1, TOP_Y0, last - 0.7, last + 0.7, "EndPost")
	local panel = (last - first) / PANELS
	for i = 1, PANELS - 1 do
		local z = first + panel * i
		beam("GymTimber", UPRIGHT_W, chordY1, TOP_Y0, z - UPRIGHT_W / 2, z + UPRIGHT_W / 2, "Upright")
	end
	local rise = TOP_Y0 - chordY1
	for i = 0, PANELS - 1 do
		local z = first + panel * (i + 0.5)
		local dir = if i < PANELS / 2 then 1 else -1
		ART.prim(m, {
			role = "GymTimberDark",
			name = "Diagonal",
			size = V3(DIAGONAL_W, DIAGONAL_W, math.sqrt(panel ^ 2 + rise ^ 2) - DIAGONAL_TRIM),
			cf = CFrame.new(x, FY + (chordY1 + TOP_Y0) / 2, z) * CFrame.Angles(dir * math.atan2(rise, panel), 0, 0),
			shadow = false,
		})
	end
	if x > LAMP_LAST_X then
		return
	end
	for _, z in LAMP_Z do
		local lamp = model(m, "PendantLamp")
		local y = LAMP_BOTTOM
		local glow = disc(lamp, "GymLamp", x, z, 5, y, y + 0.5, "LampGlow", false)
		ART.lampShade(lamp, CFrame.new(x, FY + y - 0.05, z), 6.2, 3.2)
		disc(lamp, "GymTimberDark", x, z, 0.4, y + 3.1, BEARING_Y1 + 0.1, "LampCord", false)
		local light = Instance.new("PointLight")
		light.Color = ART.PAL.GymLamp[2]
		light.Range = LIGHT_RANGE
		light.Brightness = LIGHT_BRIGHTNESS
		light.Shadows = false
		light.Parent = glow
	end
end

----------------------------------------------------------------------
return ART.lobbyPass("Lobby_Shell", function(folder)
	local lobby = ART.lobby()
	for _, name in { "Floor", "Wall_North", "Wall_South", "Wall_West" } do
		ART.lobbyHide(lobby:FindFirstChild(name) :: BasePart)
	end
	for _, child in lobby:GetChildren() do
		if child.Name == "Pillar_Corner" then
			ART.lobbyHide(child :: BasePart)
		end
	end
	buildFloor(folder)
	task.wait()
	buildSideWall(folder, "South")
	buildSideWall(folder, "North")
	buildWestWall(folder)
	for _, x in { WEST_X, EAST_X } do
		for _, z in { SOUTH_Z, NORTH_Z } do
			buildPier(folder, x, z)
		end
	end
	task.wait()
	for _, x in TRUSS_X do
		buildTruss(folder, x)
	end
end)
