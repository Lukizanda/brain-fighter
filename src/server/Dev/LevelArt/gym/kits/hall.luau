-- Gym hall kit: court floor sample, bench rows, wall bays, exit markers, the three
-- exits' ledges, the Overhang landing mat, the slab underneath and the court's edge.
-- Replaces kits/terrain.luau for the school-gym theme (gym/README.md).
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("gym/kits/hall.luau")
--
-- Ridge pieces (lips, wall bays, markers): local +X = playfield face, local Z =
-- length, greybox = (thickness, height, length). Same convention as the rock kit.
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())
local KIT = "Kit_GymHall"
local row = ART.ROWS.GymHall
local FLOOR_Y = ART.FLOOR_Y

local V3 = Vector3.new

local GAP = 12 -- air between assets
local FRONT_Z = row.z - 14 -- floor, ledges, markers, rim
local BACK_Z = row.z + 36 -- bench rows and wall bays
local RAISE_LEDGE = 20 -- ledge tops sit below the stage floor, so lift them
local RAISE_SLAB = 10

-- One art part in the asset's local space. rot is degrees (x, y, z).
-- axisUp turns a Cylinder so its round faces point up and down.
local function put(parent, origin, role, size, pos, rot, opts)
	opts = opts or {}
	local r = rot or Vector3.zero
	local cf = origin * CFrame.new(pos) * CFrame.Angles(math.rad(r.X), math.rad(r.Y), math.rad(r.Z))
	if opts.axisUp then
		cf = cf * CFrame.Angles(0, 0, math.rad(90))
	end
	return ART.prim(parent, {
		role = role,
		size = size,
		cf = cf,
		shape = opts.shape,
		name = opts.name,
		color = opts.color,
		shadow = opts.shadow,
		transparency = opts.transparency,
	})
end

-- A block given by its bottom and top instead of its centre.
local function slab(parent, origin, role, x, width, y0, y1, z, length, name)
	return put(parent, origin, role, V3(width, y1 - y0, length), V3(x, (y0 + y1) / 2, z), nil, { name = name })
end

----------------------------------------------------------------------
-- 1. Court floor sample
----------------------------------------------------------------------
local SWATCH = 60
local SWATCH_BASE = 4
local COURT = 48 -- boards; the rest of the swatch is the run-off border
local BOARD_W = 4
local BOARD_TOP = 0.1
local PAINT_TOP = 0.14
local LINE_TOP = 0.18
local INLAY = 0.2 -- thickness of boards, paint and lines
local LINE_W = 0.5
local BOARD_JOINT = 0.06
local DARK_BOARDS = { [2] = true, [5] = true, [9] = true } -- board pieces in the darker timber
local BOARD_SPLITS = { -7, 11, -15, 3, 17, -2, 13, -11, 6, -18, 9, -5 } -- where each row's butt joint falls
local CIRCLE_R = 8
local CIRCLE_SEGMENTS = 16
local LETTER_Y = 20

local function buildFloor(model: Model, origin: CFrame)
	local rng = Random.new(2101)
	slab(model, origin, "GymRunoff", 0, SWATCH, -SWATCH_BASE, 0, 0, SWATCH, "Runoff")
	local n = 0
	local function inlay(role, top, x, z, w, d, yaw, name, shift)
		put(model, origin, role, V3(w, INLAY, d), V3(x, top - INLAY / 2, z), V3(0, yaw or 0, 0), {
			name = name,
			shadow = false,
			color = if shift then ART.shade(role, shift) else nil,
		})
	end
	-- boards: every piece has the same axes, so the plank grain runs one way
	local half = COURT / 2
	for i = 1, COURT / BOARD_W do
		local z = -half + BOARD_W * (i - 0.5)
		local split = BOARD_SPLITS[i]
		for _, span in { { -half, split }, { split, half } } do
			n += 1
			local role = if DARK_BOARDS[n % 11] then "GymFloorDark" else "GymFloor"
			local w = span[2] - span[1] - BOARD_JOINT
			inlay(role, BOARD_TOP, (span[1] + span[2]) / 2, z, w, BOARD_W - BOARD_JOINT, 0, "Board_" .. n, rng:NextNumber(-0.02, 0.02))
		end
	end
	-- painted key at one end
	inlay("GymPaint", PAINT_TOP, -half + 7, 0, 14, 12, 0, "Key")
	-- boundary, centre line, key outline
	local edge = half - LINE_W / 2
	for _, s in { -1, 1 } do
		inlay("GymLine", LINE_TOP, 0, s * edge, COURT, LINE_W, 0, "Line_Side")
		inlay("GymLine", LINE_TOP, s * edge, 0, LINE_W, COURT - 2 * LINE_W, 0, "Line_End")
		inlay("GymLine", LINE_TOP, -half + 7, s * 6, 14, LINE_W, 0, "Line_KeySide")
	end
	inlay("GymLine", LINE_TOP, 6, 0, LINE_W, COURT - 2 * LINE_W, 0, "Line_Centre")
	inlay("GymLine", LINE_TOP, -half + 14, 0, LINE_W, 12, 0, "Line_KeyEnd")
	local step = math.pi * 2 / CIRCLE_SEGMENTS
	for i = 1, CIRCLE_SEGMENTS do
		local a = step * i
		inlay("GymLine", LINE_TOP + 0.01, 6 + math.cos(a) * CIRCLE_R, math.sin(a) * CIRCLE_R, LINE_W, CIRCLE_R * step + 0.1, -math.deg(a), "Line_Circle_" .. i)
	end

	-- test letters, both palettes high, and a few just above the boards
	local function at(x: number, y: number, z: number): Vector3
		return (origin * CFrame.new(x, y, z)).Position
	end
	local tiles = { "red", "green", "blue", "wild" }
	local glyph = { red = "R", green = "G", blue = "B", wild = "W" }
	for i, tile in tiles do
		local x = -9 + (i - 1) * 6
		ART.letterBlock(model, at(x, LETTER_Y, -8), glyph[tile], tile, "default")
		ART.letterBlock(model, at(x, LETTER_Y, 8), glyph[tile], tile, "high_contrast")
	end
	for i, tile in tiles do
		ART.letterBlock(model, at(-9 + (i - 1) * 6, 2.3, -14), glyph[tile], tile, "default")
	end
end

----------------------------------------------------------------------
-- The wall recipe (the bot duel arena's walls, measured)
----------------------------------------------------------------------
local SKIRT_H = 0.9
local WAINSCOT_TOP = 5.6
local RAIL_H = 0.6
local CAP_H = 0.8
local RIB_W = 1.2
-- how far each layer's face sits from the greybox face (negative = inside)
local WALL_FACE = -0.3
local WAINSCOT_FACE = -0.1
local SKIRT_FACE = 0.05
local RAIL_FACE = 0.1
local RIB_FACE = 0.15
local CAP_FACE = 0.2

-- Every layer is one block through the whole thickness, so both faces and both
-- ends carry the recipe, and the cream block is the solid core of the bay.
local function wallBay(model: Model, origin: CFrame, T: number, H: number, L: number, ribs: number, role: string?)
	local function layer(r, face, y0, y1, length, name)
		slab(model, origin, r, 0, T + 2 * face, y0, y1, 0, length, name)
	end
	layer(role or "GymWall", WALL_FACE, 0, H - CAP_H, L - 0.24, "Wall")
	layer("GymTimberDark", SKIRT_FACE, 0, SKIRT_H, L - 0.08, "Skirting")
	layer("GymWainscot", WAINSCOT_FACE, SKIRT_H, WAINSCOT_TOP, L - 0.16, "Wainscot")
	layer("GymTimber", RAIL_FACE, WAINSCOT_TOP, WAINSCOT_TOP + RAIL_H, L - 0.08, "Rail")
	layer("GymTimber", CAP_FACE, H - CAP_H, H, L, "Cap")
	local first = -L / 2 + RIB_W / 2
	for i = 1, ribs do
		local z = first + (L - RIB_W) * (i - 1) / (ribs - 1)
		slab(model, origin, "GymTimber", 0, T + 2 * RIB_FACE, 0, H - CAP_H, z, RIB_W, "Rib_" .. i)
	end
end

local function wallFaceX(T: number): number
	return T / 2 + WALL_FACE
end

-- high windows, one between each pair of ribs
local function buildWindows(model: Model, origin: CFrame)
	local T, H, L = 10, 24, 42
	wallBay(model, origin, T, H, L, 4)
	local face = wallFaceX(T)
	local pitch = (L - RIB_W) / 3
	local y0, y1 = 13, 20.5
	for i = -1, 1 do
		local z = i * pitch
		local w = pitch - 4
		slab(model, origin, "GymTimber", face + 0.15, 0.3, y0, y1, z, w, "Frame_" .. (i + 2))
		put(model, origin, "Crystal", V3(0.2, y1 - y0 - 1, w - 1), V3(face + 0.35, (y0 + y1) / 2, z), nil, { name = "Glass_" .. (i + 2) })
		slab(model, origin, "GymTimber", face + 0.45, 0.2, y0 + 0.3, y1 - 0.3, z, 0.45, "Mullion_" .. (i + 2))
		slab(model, origin, "GymTimber", face + 0.4, 0.8, y0 - 0.5, y0, z, w + 0.8, "Sill_" .. (i + 2))
	end
end

-- wall bars: two timber ladder frames flat on the wall
local BAR_TOP = 12.5
local BAR_RUNGS = 7
local function buildBars(model: Model, origin: CFrame)
	local T, H, L = 9, 16, 47
	wallBay(model, origin, T, H, L, 4)
	local x = T / 2 + RAIL_FACE -- in front of the rail
	local pitch = (L - RIB_W) / 3
	for s = -1, 1, 2 do
		local zc = s * pitch
		local w = 10
		for k = -1, 1, 2 do
			slab(model, origin, "GymTimber", x + 0.35, 0.5, 0, BAR_TOP, zc + k * w / 2, 0.8, "Upright")
		end
		for i = 1, BAR_RUNGS do
			local y = 1.6 + (i - 1) * (BAR_TOP - 2.4) / (BAR_RUNGS - 1)
			slab(model, origin, "GymTimberDark", x + 0.2, 0.4, y, y + 0.45, zc, w, "Rung")
		end
	end
end

-- backboard and hoop (steel rim, blank board)
local HOOP_SIDES = 8
local HOOP_R = 1.2
local function buildHoop(model: Model, origin: CFrame)
	local T, H, L = 10, 21, 25
	wallBay(model, origin, T, H, L, 2, "GymWallLight")
	local face = wallFaceX(T)
	local y0, y1, w = 12, 19.4, 12
	slab(model, origin, "GymPaint", face + 0.25, 0.5, y0, y1, 0, w, "BoardFrame")
	slab(model, origin, "GymLine", face + 0.55, 0.2, y0 + 0.5, y1 - 0.5, 0, w - 1, "Board")
	local front = face + 0.7
	local q0, q1, qw = 14, 17, 4.4
	slab(model, origin, "GymPaint", front, 0.12, q0, q0 + 0.4, 0, qw, "Square_Bottom")
	slab(model, origin, "GymPaint", front, 0.12, q1 - 0.4, q1, 0, qw, "Square_Top")
	for k = -1, 1, 2 do
		slab(model, origin, "GymPaint", front, 0.12, q0 + 0.4, q1 - 0.4, k * (qw - 0.4) / 2, 0.4, "Square_Side")
	end
	local rimY = 13.8
	slab(model, origin, "GymSteel", face + 0.8, 0.4, rimY - 0.5, rimY + 0.2, 0, 1.6, "Bracket")
	local cx = face + 0.65 + HOOP_R
	local side = 2 * HOOP_R * math.tan(math.pi / HOOP_SIDES) + 0.2
	for i = 1, HOOP_SIDES do
		local a = math.pi * 2 * i / HOOP_SIDES
		put(model, origin, "GymSteel", V3(0.3, 0.3, side), V3(cx + math.cos(a) * HOOP_R, rimY, math.sin(a) * HOOP_R), V3(0, -math.deg(a), 0), { name = "Rim_" .. i })
	end
end

-- plain bay for the long and odd ridge segments
local function buildPlain(model: Model, origin: CFrame)
	wallBay(model, origin, 8, 19, 24, 3)
end

local function buildSmall(model: Model, origin: CFrame)
	wallBay(model, origin, 6, 18, 8, 2)
end

----------------------------------------------------------------------
-- Bench rows (ridge lips)
----------------------------------------------------------------------
-- Two benches on steel legs: the main seat (BENCH_DROP under the box top) with a
-- backrest that carries the lip's top height, and a low front bench. Both are open
-- underneath, with a dark recess behind, so the row never reads as two steps.
-- The main seat's front edge stays BENCH_INSET inside the court face.
local BENCH_DROP = 0.8
local BENCH_INSET = 0.9
local SEAT_T = 0.45
local PLANK_GAP = 0.25
local END_W = 0.8
local FRAME_PITCH = 13
local FRONT_SEAT_SHARE = 0.48 -- front bench height, as a share of the main seat's
local FRONT_SEAT_W = 1.4
local REST_RISE = 0.35 -- backrest top over the box top (real lips stay <= +6)
local REST_H = 0.7
local RECESS_DEPTH = 1.7 -- the dark wall, behind the main seat's front edge

local function buildBench(model: Model, origin: CFrame, T: number, H: number, L: number)
	local seatTop = H - BENCH_DROP
	local under = seatTop - SEAT_T
	local front = T / 2 - BENCH_INSET -- main seat's front edge
	local back = -T / 2 + 0.7
	local inner = L - 2 * END_W
	local plankW = (front - back - 2 * PLANK_GAP) / 3
	for i = 1, 3 do
		local x = front - plankW / 2 - (i - 1) * (plankW + PLANK_GAP)
		slab(model, origin, "GymTimber", x, plankW, under, seatTop, 0, inner, "Seat_" .. i)
	end
	slab(model, origin, "GymTimber", -T / 2 + 0.3, 0.5, H + REST_RISE - REST_H, H + REST_RISE, 0, inner, "Backrest")
	slab(model, origin, "GymWall", -T / 2 + 0.2, 0.5, 0, under, 0, inner, "Back")
	slab(model, origin, "GymPaint", front - RECESS_DEPTH, 0.3, 0, under, 0, inner, "Recess")
	local lowTop = seatTop * FRONT_SEAT_SHARE
	slab(model, origin, "GymTimber", front + FRONT_SEAT_W / 2, FRONT_SEAT_W, lowTop - SEAT_T, lowTop, 0, inner, "FrontSeat")
	-- ends closed with a cream panel behind the front bench
	for s = -1, 1, 2 do
		slab(model, origin, "GymWall", (-T / 2 + front) / 2, front + T / 2, 0, seatTop, s * (L - END_W) / 2, END_W, "End")
	end
	local frames = math.clamp(math.floor(L / FRAME_PITCH), 2, 4)
	for i = 1, frames do
		local z = -L / 2 + L * i / (frames + 1)
		slab(model, origin, "GymSteelLight", front - 0.35, 0.5, 0, under, z, 0.6, "Leg_" .. i)
		slab(model, origin, "GymSteelLight", front + FRONT_SEAT_W - 0.45, 0.5, 0, lowTop - SEAT_T, z, 0.6, "FrontLeg_" .. i)
		slab(model, origin, "GymSteel", -T / 2 + 0.3, 0.45, seatTop, H + REST_RISE - REST_H, z, 0.6, "RestPost_" .. i)
	end
end

-- the low-wall variant: wainscot and timber cap only
local function buildLowWall(model: Model, origin: CFrame, T: number, H: number, L: number)
	slab(model, origin, "GymTimberDark", 0, T + 2 * SKIRT_FACE, 0, SKIRT_H, 0, L - 0.08, "Skirting")
	slab(model, origin, "GymWainscot", 0, T + 2 * WAINSCOT_FACE, SKIRT_H, H - CAP_H, 0, L - 0.16, "Wainscot")
	slab(model, origin, "GymTimber", 0, T + 2 * CAP_FACE, H - CAP_H, H, 0, L, "Cap")
	for i = -1, 1 do
		slab(model, origin, "GymTimber", 0, T + 2 * RIB_FACE, 0, H - CAP_H, i * (L - RIB_W) / 2, RIB_W, "Rib_" .. (i + 2))
	end
end

----------------------------------------------------------------------
-- Exit markers: a plain wall bay with one silhouette on it
----------------------------------------------------------------------
local MARKER_T, MARKER_H, MARKER_L = 10, 18, 26

local function markerSpit(model: Model, origin: CFrame)
	local top = MARKER_H
	put(model, origin, "GymSteel", V3(0.8, 4, 4), V3(0, top + 0.4, -3), nil, { shape = "Cylinder", axisUp = true, name = "PoleFoot" })
	put(model, origin, "GymSteelLight", V3(10.2, 0.9, 0.9), V3(0, top + 5.1, -3), nil, { shape = "Cylinder", axisUp = true, name = "Pole" })
	put(model, origin, "GymSteelLight", V3(1.4, 1.4, 1.4), V3(0, top + 10.3, -3), nil, { shape = "Ball", name = "Finial" })
	-- pennant: two wedges make the triangle, tall edge on the pole
	local len, half = 9, 2.6
	for i, hang in { false, true } do
		ART.wedge(model, {
			role = "GymVinyl",
			name = "Pennant_" .. i,
			width = 0.4,
			height = half,
			run = len,
			center = origin:PointToWorldSpace(V3(0, top + 6.9 + (if hang then -half / 2 else half / 2), -3 + len / 2 + 0.3)),
			highToward = origin:VectorToWorldSpace(V3(0, 0, -1)),
			hang = hang,
		})
	end
end

local function markerStones(model: Model, origin: CFrame)
	local d = 5.6
	local balls = {
		{ "GymVinyl", V3(0, MARKER_H + d / 2 - 0.1, -d / 2) },
		{ "GymWainscot", V3(0, MARKER_H + d / 2 - 0.1, d / 2) },
		{ "GymMatDark", V3(0, MARKER_H + d / 2 - 0.1 + d * 0.866, 0) },
	}
	for i, b in balls do
		put(model, origin, b[1], V3(d, d, d), b[2], nil, { shape = "Ball", name = "Ball_" .. i })
		put(model, origin, "GymTimberDark", V3(0.6, d + 0.12, d + 0.12), b[2], nil, { shape = "Cylinder", axisUp = true, name = "Band_" .. i })
	end
end

local function markerOverhang(model: Model, origin: CFrame)
	local h, w, lean = 9.4, 4.6, 17 -- narrow enough to stand between two corner posts
	local rise = math.cos(math.rad(lean)) * h
	local reach = math.sin(math.rad(lean)) * h / 2
	for s = -1, 1, 2 do
		local pos = V3(0, MARKER_H + rise / 2 + 0.3, s * (reach + w / 2 - 0.4))
		local rot = V3(-s * lean, 0, 0) -- tops lean together
		put(model, origin, "GymSteelLight", V3(0.9, h, w), pos, rot, { name = "Frame" })
		put(model, origin, "GymPaint", V3(1.1, h - 1.8, w - 1.6), pos, rot, { name = "Bed" })
		put(model, origin, "GymSteel", V3(3.6, 0.6, 1.4), V3(0, MARKER_H + 0.3, s * (reach * 2 + w / 2 - 0.4)), nil, { name = "Foot" })
	end
	put(model, origin, "GymSteel", V3(1.2, 1.2, 3.4), V3(0, MARKER_H + rise - 0.2, 0), nil, { name = "Hinge" })
end

----------------------------------------------------------------------
-- The Stones: three podium drums, each its own Model pivoted on its top disc
----------------------------------------------------------------------
local PAD_T = 0.8
local DRUM_DEPTH = 4 -- the greybox cylinder
local SLATS = 6

local function drum(model: Model, origin: CFrame, cx: number, d: number, top: number)
	local sub = Instance.new("Model")
	sub.Name = "Drum_" .. d
	sub.WorldPivot = origin * CFrame.new(cx, top - DRUM_DEPTH / 2, 0)
	sub.Parent = model
	local function disc(role, diameter, y0, y1, name)
		put(sub, origin, role, V3(y1 - y0, diameter, diameter), V3(cx, (y0 + y1) / 2, 0), nil, { shape = "Cylinder", axisUp = true, name = name })
	end
	disc("GymVinyl", d, top - PAD_T, top, "Pad")
	disc("GymTimber", d - 0.5, top - DRUM_DEPTH, top - PAD_T, "Side")
	disc("GymTimberDark", d, top - DRUM_DEPTH - 0.6, top - DRUM_DEPTH, "Base")
	for i = 1, SLATS do
		local a = math.pi * 2 * (i - 0.5) / SLATS
		local r = d / 2 - 0.4
		put(sub, origin, "GymTimberDark", V3(0.6, DRUM_DEPTH - PAD_T, 1), V3(cx + math.cos(a) * r, top - PAD_T - (DRUM_DEPTH - PAD_T) / 2, math.sin(a) * r), V3(0, -math.deg(a), 0), { name = "Slat_" .. i })
	end
	-- steel stem under the drum
	disc("GymSteel", d * 0.55, top - 6, top - 4.6, "Collar")
	disc("GymSteel", d * 0.24, top - 12, top - 6, "Stem")
	disc("GymSteelLight", d * 0.4, top - 12.8, top - 12, "Foot")
end

local function buildStones(model: Model, origin: CFrame)
	drum(model, origin, 0, 14, -1)
	drum(model, origin, 19.5, 11, -2)
	drum(model, origin, 40, 16, -3)
end

----------------------------------------------------------------------
-- The Spit: a springboard run. Each piece: top face of its box = local y 0.
----------------------------------------------------------------------
local BOARD_PITCH = 3.5
local function buildSpitPiece(model: Model, origin: CFrame, box: Vector3, springs: boolean)
	local w, len = box.X, box.Z
	local boards = math.floor(len / BOARD_PITCH + 0.5)
	local bl = len / boards
	for i = 1, boards do
		local role = if i == boards or i == 1 then "GymTimberDark" else "GymTimber"
		slab(model, origin, role, 0, w, -0.7, 0, -len / 2 + bl * (i - 0.5), bl - 0.12, "Board_" .. i)
	end
	slab(model, origin, "GymTimberDark", 0, w - 0.3, -1.1, -0.6, 0, len - 0.2, "Backing")
	for s = -1, 1, 2 do
		slab(model, origin, "GymSteel", s * (w / 2 - 0.5), 1, -3, -1.1, 0, len - 0.4, "Beam")
	end
	for i = -1, 1 do
		slab(model, origin, "GymSteelLight", 0, w - 2, -2.4, -1.5, i * (len / 2 - 1.5), 0.8, "Cross")
	end
	if springs then
		for s = -1, 1, 2 do
			for k = 0, 2 do
				put(model, origin, "GymSteelLight", V3(0.5, 2.6 - k % 2 * 0.6, 2.6 - k % 2 * 0.6), V3(s * (w / 2 - 2), -3.3 - k * 0.8, len / 2 - 3), nil, { shape = "Cylinder", axisUp = true, name = "Spring" })
			end
			slab(model, origin, "GymSteel", s * (w / 2 - 2), 2.8, -6.2, -5.3, len / 2 - 3, 2.8, "SpringFoot")
		end
	end
end

----------------------------------------------------------------------
-- Return steps: a timber plinth, box sits on the floor
----------------------------------------------------------------------
local RETURN_BOX = V3(7, 8, 6.8)
local function buildReturn(model: Model, origin: CFrame)
	local w, H, len = RETURN_BOX.X, RETURN_BOX.Y, RETURN_BOX.Z
	slab(model, origin, "GymTimberDark", 0, w - 0.6, 0, H - 0.6, 0, len - 0.6, "Core")
	local courses = 3
	local ch = (H - 0.8) / courses
	for i = 1, courses do
		slab(model, origin, "GymTimber", 0, w, ch * (i - 1) + 0.15, ch * i - 0.15, 0, len, "Course_" .. i)
	end
	slab(model, origin, "GymTimber", 0, w + 0.3, H - 0.8, H, 0, len + 0.3, "Top")
end

----------------------------------------------------------------------
-- Overhang slab: one giant landing mat (breakable floor)
----------------------------------------------------------------------
local SLAB = V3(34, 3, 30)
local SLAB_SINK = 7
local function buildSlab(body: BasePart, origin: CFrame)
	local top = SLAB.Y / 2 - SLAB_SINK + SLAB.Y / 2 -- -4
	local bottom = top - SLAB.Y
	local hx, hz = SLAB.X / 2, SLAB.Z / 2
	local n = 0
	local function deco(role, size, pos)
		n += 1
		put(body, origin, role, size, pos, nil, { name = "Deco_" .. n })
	end
	-- strap bands across the top
	for _, x in { -10, 0, 10 } do
		deco("GymMatDark", V3(2.4, 0.2, SLAB.Z + 0.2), V3(x, top, 0))
	end
	-- darker edge piping round the top (clear of the glyph square on the sides)
	for s = -1, 1, 2 do
		deco("GymMatDark", V3(SLAB.X + 0.5, 0.45, 0.6), V3(0, top - 0.17, s * (hz - 0.05)))
		deco("GymMatDark", V3(0.6, 0.45, SLAB.Z - 0.6), V3(s * (hx - 0.05), top - 0.17, 0))
	end
	-- reinforced corners
	for sx = -1, 1, 2 do
		for sz = -1, 1, 2 do
			deco("GymMatDark", V3(2.4, SLAB.Y - 0.3, 2.4), V3(sx * (hx - 1), bottom + (SLAB.Y - 0.3) / 2, sz * (hz - 1)))
		end
	end
end

----------------------------------------------------------------------
-- The slab the hall stands on (a slice: +Z is the outward edge)
----------------------------------------------------------------------
local function buildUnderside(model: Model, origin: CFrame)
	local rng = Random.new(8802)
	-- court edge strip and the concrete slab
	slab(model, origin, "GymRunoff", 0, 60, -0.6, 0, 0.1, 20.2, "FloorTop")
	slab(model, origin, "GymTimber", 0, 60, -1.2, -0.05, 10.3, 0.8, "Kerb")
	slab(model, origin, "GymConcrete", 0, 60, -5, -0.6, 0, 20.4, "Slab")
	slab(model, origin, "GymConcreteDark", 0, 59.6, -6, -5, -0.3, 19.6, "SlabFoot")
	-- tapering steps under it, deepest at the middle
	local steps = {
		{ w = 46, y0 = -12, y1 = -6, z0 = -10, z1 = 6 },
		{ w = 32, y0 = -20, y1 = -12, z0 = -10, z1 = 2 },
		{ w = 20, y0 = -29, y1 = -20, z0 = -9, z1 = -1 },
		{ w = 10, y0 = -36, y1 = -29, z0 = -8, z1 = -3 },
	}
	for i, s in steps do
		local role = if i % 2 == 0 then "GymConcreteDark" else "GymConcrete"
		slab(model, origin, role, 0, s.w, s.y0, s.y1, (s.z0 + s.z1) / 2, s.z1 - s.z0, "Step_" .. i)
		local nextW = if steps[i + 1] then steps[i + 1].w else 2
		-- sloped shoulders, thick end up and toward the middle
		for side = -1, 1, 2 do
			local run = (s.w - nextW) / 2
			local h = math.min(6, if steps[i + 1] then steps[i + 1].y1 - steps[i + 1].y0 else 5)
			ART.wedge(model, {
				role = "GymConcreteDark",
				name = "Shoulder_" .. i,
				width = (s.z1 - s.z0) * 0.7,
				height = h,
				run = run,
				center = origin:PointToWorldSpace(V3(side * (nextW / 2 + run / 2), s.y0 - h / 2 + 0.05, (s.z0 + s.z1) / 2 - 1)),
				highToward = origin:VectorToWorldSpace(V3(-side, 0, 0)),
				hang = true,
			})
		end
	end
	-- steel joists poking out to the edge
	for _, x in { -27, -18, -9, 0, 9, 18, 27 } do
		slab(model, origin, "GymSteel", x, 1.6, -8, -6, 0.4, 20.4, "Joist")
		slab(model, origin, "GymSteel", x, 2.6, -8.4, -8, 0.4, 20.4, "JoistFlange")
	end
	-- ducts along the edge, hung on straps
	for _, d in { { x = -12, len = 30, y = -10.6, z = 8, dia = 3.2 }, { x = 17, len = 20, y = -9.8, z = 8.6, dia = 2 } } do
		put(model, origin, "GymSteelLight", V3(d.len, d.dia, d.dia), V3(d.x, d.y, d.z), nil, { shape = "Cylinder", name = "Duct" })
		for k = -1, 1, 2 do
			slab(model, origin, "GymSteel", d.x + k * d.len * 0.35, 0.8, d.y - d.dia / 2 - 0.2, -6, d.z, d.dia + 0.5, "Strap")
		end
	end
	-- down pipes
	for _, x in { -22, -5, 12, 24 } do
		local len, z = rng:NextNumber(9, 17), rng:NextNumber(4.5, 6.5)
		put(model, origin, "GymSteelLight", V3(len, 1, 1), V3(x, -6 - len / 2, z), nil, { shape = "Cylinder", axisUp = true, name = "Pipe" })
		put(model, origin, "GymSteel", V3(0.8, 1.6, 1.6), V3(x, -6 - len, z), nil, { shape = "Cylinder", axisUp = true, name = "PipeCap" })
	end
end

----------------------------------------------------------------------
-- The court's edge: timber kerb over the concrete slab edge (+X = outward)
----------------------------------------------------------------------
local RIM = V3(3, 4, 24)
local function buildRim(model: Model, origin: CFrame)
	slab(model, origin, "GymConcrete", -0.2, 2.6, -RIM.Y, -0.3, 0, RIM.Z, "Edge")
	slab(model, origin, "GymTimber", 0.3, 2.4, -0.4, 0.2, 0, RIM.Z, "Kerb")
	slab(model, origin, "GymTimberDark", 1.25, 0.4, -1.3, -0.4, 0, RIM.Z, "Fascia")
	slab(model, origin, "GymConcreteDark", -0.3, 2.8, -RIM.Y - 0.6, -RIM.Y, 0, RIM.Z - 0.1, "Foot")
	for i = -1, 1 do
		slab(model, origin, "GymSteel", 1.2, 0.5, -RIM.Y, -1.3, i * 8, 1.2, "Bracket_" .. (i + 2))
	end
end

----------------------------------------------------------------------
-- Layout and run
----------------------------------------------------------------------
ART.run("LevelArt: gym hall kit", function()
	ART.folder(KIT):ClearAllChildren()
	local signs = ART.folder("_Signs")
	for _, s in signs:GetChildren() do
		if s.Name:match("^" .. KIT .. "%.") then
			s:Destroy()
		end
	end

	local x = 172
	-- front row: each entry takes `width` studs of strip, its origin `lead` studs in
	local function front(width: number, lead: number): number
		assert(x + width <= row.xMax, "front row ran off the strip")
		local at = x + lead
		x += width + GAP
		return at
	end

	ART.asset({
		kit = KIT,
		name = "Floor_Swatch",
		at = V3(front(SWATCH, SWATCH / 2), FLOOR_Y, FRONT_Z + 6),
		greybox = V3(SWATCH, SWATCH_BASE, SWATCH),
		refOffset = V3(0, -SWATCH_BASE / 2, 0),
		class = "Floor",
		note = "Boards +0.1, paint +0.14, lines +0.18; border = run-off",
		build = buildFloor,
	})
	task.wait()
	ART.asset({
		kit = KIT,
		name = "Ledge_Stones",
		at = V3(front(55, 7), FLOOR_Y + RAISE_LEDGE, FRONT_Z),
		greybox = V3(14, 4, 14),
		refOffset = V3(0, -3, 0),
		class = "Ledge",
		note = "Tops -1 / -2 / -3, gaps 7. Each drum is a sub-Model. Mounted +20",
		build = buildStones,
	})
	for _, d in { { "Ledge_Spit_Ramp", V3(22, 3, 24.5), false }, { "Ledge_Spit_Mid", V3(15, 3, 22), false }, { "Ledge_Spit_Tip", V3(9, 3, 21), true } } do
		local box = d[2]
		ART.asset({
			kit = KIT,
			name = d[1],
			at = V3(front(box.Z, box.Z / 2), FLOOR_Y + RAISE_LEDGE, FRONT_Z),
			yaw = 90,
			greybox = box,
			refOffset = V3(0, -box.Y / 2, 0),
			class = "Ledge",
			note = "Top face = local y 0. Mounted +20",
			build = function(m, o)
				buildSpitPiece(m, o, box, d[3])
			end,
		})
	end
	ART.asset({
		kit = KIT,
		name = "Ledge_Return",
		at = V3(front(RETURN_BOX.X, RETURN_BOX.X / 2), FLOOR_Y, FRONT_Z),
		greybox = RETURN_BOX,
		class = "Ledge",
		note = "Timber plinth; stretch to each return step",
		build = buildReturn,
	})
	ART.breakable({
		kit = KIT,
		name = "Overhang_Slab",
		at = V3(front(SLAB.X, SLAB.X / 2), FLOOR_Y + RAISE_SLAB, FRONT_Z),
		size = SLAB,
		sink = SLAB_SINK,
		bodyRole = "GymMat",
		class = "Gate",
		note = "Landing mat, top -4; raised +10",
		build = buildSlab,
	})
	task.wait()
	for _, m in {
		{ "Ridge_Marker_Spit", markerSpit, "Flagpole" },
		{ "Ridge_Marker_Stones", markerStones, "Medicine balls" },
		{ "Ridge_Marker_Overhang", markerOverhang, "Folded trampoline" },
	} do
		ART.asset({
			kit = KIT,
			name = m[1],
			at = V3(front(MARKER_L, MARKER_L / 2), FLOOR_Y, FRONT_Z),
			yaw = 90,
			greybox = V3(MARKER_T, MARKER_H, MARKER_L),
			class = "Ridge",
			note = m[3] .. ". yaw 90: playfield face = -Z",
			build = function(model, origin)
				wallBay(model, origin, MARKER_T, MARKER_H, MARKER_L, 2)
				-- its own sub-Model: the dress pass can lift it onto any bay unstretched
				local silhouette = Instance.new("Model")
				silhouette.Name = "Silhouette"
				silhouette.Parent = model
				m[2](silhouette, origin)
			end,
		})
	end
	ART.asset({
		kit = KIT,
		name = "Rim_Strip",
		at = V3(front(RIM.Z, RIM.Z / 2), FLOOR_Y + 6, FRONT_Z),
		yaw = 90,
		greybox = RIM,
		refOffset = V3(0, -RIM.Y / 2, 0),
		class = "Rim",
		note = "Court edge; +X outward, top at floor. Raised +6",
		build = buildRim,
	})
	task.wait()

	local bx = 180
	local function back(name: string, greybox: Vector3, note: string, build)
		ART.asset({
			kit = KIT,
			name = name,
			at = V3(bx + greybox.Z / 2, FLOOR_Y, BACK_Z),
			yaw = 90,
			greybox = greybox,
			class = "Ridge",
			note = note,
			build = build,
		})
		bx += greybox.Z + GAP
		task.wait()
	end
	back("Ridge_Lip_A", V3(9, 5, 45), "Bench row", function(m, o)
		buildBench(m, o, 9, 5, 45)
	end)
	back("Ridge_Lip_B", V3(6, 3.2, 26), "Low wall", function(m, o)
		buildLowWall(m, o, 6, 3.2, 26)
	end)
	back("Ridge_Lip_C", V3(8, 4.5, 68), "Long bench row", function(m, o)
		buildBench(m, o, 8, 4.5, 68)
	end)
	back("Ridge_Mass_A", V3(10, 24, 42), "Wall bay: high windows", buildWindows)
	back("Ridge_Mass_B", V3(9, 16, 47), "Wall bay: wall bars", buildBars)
	back("Ridge_Mass_C", V3(10, 21, 25), "Wall bay: backboard", buildHoop)
	back("Ridge_Mass_Small", V3(6, 18, 8), "Wall bay: plain", buildSmall)
	back("Ridge_Mass_Plain", V3(8, 19, 24), "Wall bay: plain, mid length", buildPlain)

	ART.asset({
		kit = KIT,
		name = "Island_Underside",
		at = V3(596, FLOOR_Y, BACK_Z),
		greybox = V3(60, 4, 20),
		refOffset = V3(0, -2, 0),
		class = "Underside",
		note = "+Z = outward edge; view from +Z / below",
		build = buildUnderside,
	})
end)
return ART.report(KIT)
