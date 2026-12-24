local ART = require(game.ServerStorage.LevelArtPrelude:Clone())
local KIT = "Kit_GymCover"
local row = ART.ROWS.GymCover

-- Gym cover kit: breakable padding (crash mats, padded columns), permanent slate-blue
-- vinyl cores on dark steel, and the two gates (double doors, roller shutter).
-- All coordinates are in the local space of the greybox (origin = footprint centre at
-- floor level). Wedge convention: the vertical wall is on local +Z, the slope faces -Z
-- (yaw 90 puts the wall on +X; yaw -90 on -X). A Cylinder's axis is its local X
-- (rot Z 90 stands it up, rot Y 90 lays it along Z).

local SINK = 1
local GAP = 14 -- air between assets
local PAIR_GAP = 6 -- Core_A beside Cover_Low_A
local LANE2_DZ = 30 -- the second showcase lane, behind the first (signs need the room)
local GLYPH_GAP = 0.25 -- air between the glyph square and the nearest child
local SEAM_W = 0.32
local NARROW_ALLOW = 0.55 -- extra air for a variant that is squeezed in X on the island

local V = Vector3.new
local MAT, LIGHT, DARK = "GymMat", "GymMatLight", "GymMatDark"

-- Part helper: position and rotation (degrees) are local to the asset origin.
local function pr(parent, origin, role, shape, name, size, pos, rot)
	rot = rot or Vector3.zero
	return ART.prim(parent, {
		role = role,
		shape = shape,
		name = name,
		size = size,
		cf = origin * CFrame.new(pos) * CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z)),
	})
end

-- Deco_<n> / Seam_<n> adders bound to a body.
local function adder(body, origin, prefix)
	local n = 0
	return function(role, shape, size, pos, rot)
		n += 1
		return pr(body, origin, role, shape, prefix .. n, size, pos, rot)
	end
end

-- A block given by its extents on X and Y, `depth` deep and centred on Z.
local function span(deco, role, x0, x1, y0, y1, depth)
	return deco(role, "Block", V(x1 - x0, y1 - y0, depth), V((x0 + x1) / 2, (y0 + y1) / 2, 0))
end

----------------------------------------------------------------------
-- Low cover: crash mats. The Body is the stack; children draw the layers as
-- horizontal bands beside and above the glyph square. Top stays flat.
----------------------------------------------------------------------
-- half side of the glyph square (plus air) and the lowest y a full-width piece may have
local function glyphLimits(W, H)
	local half = 0.35 * math.min(W, H)
	return half + GLYPH_GAP, H / 2 - SINK + half + 0.03
end

-- The top mat, in layers: a dark binding edge under two pale pads with a gap between
-- them and a step in height, so the top and the ends read as stacked padding.
local function topMats(deco, x0, x1, y0, y1, depth, gapX)
	span(deco, DARK, x0, x1, y0, y0 + 0.35, depth)
	span(deco, LIGHT, x0 + 0.25, gapX - 0.15, y0 + 0.35, y1, depth - 0.3)
	span(deco, LIGHT, gapX + 0.15, x1 - 0.25, y0 + 0.35, y1 - 0.15, depth - 0.3)
end

-- Three thick mats, two strap bands, a layered top mat.
local function stackA(deco, W, H, D)
	local sx, full = glyphLimits(W, H)
	local top = H - SINK
	local layers = { { 0, 1.5, LIGHT, 0.7 }, { 1.75, 3.25, DARK, 0.35 }, { 3.5, full - 0.02, LIGHT, 0.75 } }
	for _, l in layers do
		span(deco, l[3], -W / 2 - l[4], -sx, l[1], l[2], D + l[4])
		span(deco, l[3], sx, W / 2 + l[4], l[1], l[2], D + l[4])
	end
	topMats(deco, -W / 2 - 0.5, W / 2 + 0.5, full, top + 0.3, D + 1.1, 0.6)
	for _, side in { -1, 1 } do
		local x = side * W * 0.31
		span(deco, DARK, x - 0.55, x + 0.55, -0.2, top + 0.45, D + 1.4)
	end
end

-- Folded panel mat: panels step in and out in plan (the accordion), dark folds.
local function accordionB(deco, W, H, D)
	local sx = glyphLimits(W, H)
	local top = H - SINK
	local fold1, fold2 = sx + 0.35, W * 0.33
	for _, side in { -1, 1 } do
		-- proud middle panel, flatter end panel
		local a, b = side * fold1, side * fold2
		span(deco, LIGHT, math.min(a, b), math.max(a, b), -0.2, top + 0.3, D + 1.8)
		local c, e = side * fold2, side * (W / 2 + 0.6)
		span(deco, DARK, math.min(c, e), math.max(c, e), -0.2, top + 0.15, D + 0.3)
		-- the folds
		span(deco, DARK, a - 0.3, a + 0.3, -0.2, top + 0.4, D + 0.6)
		span(deco, LIGHT, b - 0.3, b + 0.3, -0.2, top + 0.45, D + 2)
		-- carry handle on the end panel
		local h = side * (W * 0.42)
		span(deco, LIGHT, h - 1.1, h + 1.1, 3.3, 3.9, D + 1.1)
	end
end

-- Two stacks side by side: a full-height one on the left, a short proud one on the right.
local function twinC(deco, W, H, D)
	local sx, full = glyphLimits(W, H)
	local top = H - SINK
	local xe = W / 2 + 0.9
	span(deco, DARK, -xe, -sx, 0, 1.8, D + 1.2)
	span(deco, LIGHT, -xe + 0.3, -sx, 2.05, 3.85, D + 0.8)
	span(deco, DARK, -xe, -sx, 4.1, full - 0.02, D + 1.2)
	topMats(deco, -xe + 0.2, 0.9, full, top + 0.4, D + 1.5, -2.2)
	span(deco, DARK, sx, xe, 0, 1.6, D + 1.8)
	span(deco, LIGHT, sx, xe - 0.3, 1.8, 3.4, D + 1.5)
	span(deco, DARK, -4.6, -3.7, -0.2, top + 0.5, D + 1.7)
	span(deco, DARK, 3.6, 4.5, -0.2, 3.6, D + 2)
end

-- A landing wedge leaning on a stack: its triangle reads on both broad faces and
-- its slope closes one end.
local function wedgeD(deco, W, H, D)
	local sx, full = glyphLimits(W, H)
	-- this one also dresses walls that are narrower and taller than it is, so its end
	-- pieces stand further off the square
	sx += NARROW_ALLOW
	local top = H - SINK
	for _, z in { -1, 1 } do
		deco(DARK, "Wedge", V(0.7, full, W / 2 - sx + 0.5), V((sx + W / 2 + 0.5) / 2, full / 2, z * D / 2), V(0, -90, 0))
	end
	deco(DARK, "Wedge", V(D + 0.4, full, 1), V(-W / 2 - 0.45, full / 2, 0), V(0, 90, 0))
	span(deco, DARK, -W / 2 - 0.2, -sx, 1.7, 2.05, D + 0.4)
	span(deco, DARK, -W / 2 - 0.2, -sx, 3.5, 3.85, D + 0.4)
	topMats(deco, -W / 2 - 0.5, W / 2 + 0.5, full, top + 0.4, D + 1.1, 0.8)
	span(deco, LIGHT, -4.8, -3.9, -0.2, top + 0.5, D + 1.3)
end

-- Rolled mats stacked at both ends under a flat top mat.
local function rollsE(deco, W, H, D)
	local _, full = glyphLimits(W, H)
	local top = H - SINK
	local dia = 2.7
	for _, side in { -1, 1 } do
		for _, y in { 1.35, 4.05 } do
			local pos = V(side * (W / 2 - 0.4), y, 0)
			deco(LIGHT, "Cylinder", V(D + 1.4, dia, dia), pos, V(0, 90, 0))
			deco(DARK, "Cylinder", V(D + 1.7, 1.1, 1.1), pos, V(0, 90, 0))
		end
	end
	span(deco, DARK, -W / 2 + 1.5, W / 2 - 1.5, full, full + 0.35, D + 1.1)
	span(deco, LIGHT, -W / 2 + 1.75, W / 2 - 1.75, full + 0.35, top + 0.35, D + 0.8)
	for _, side in { -1, 1 } do
		local x = side * 4.6
		span(deco, DARK, x - 0.5, x + 0.5, -0.2, top + 0.5, D + 1.3)
	end
end

-- One fat crash mat overhanging a narrower pile, with carry handles.
local function crashF(deco, W, H, D)
	local sx, full = glyphLimits(W, H)
	local top = H - SINK
	topMats(deco, -W / 2 - 0.95, W / 2 + 0.95, full, top + 0.48, D + 1.9, -0.7)
	for _, side in { -1, 1 } do
		local a, b = side * sx, side * (W / 2 + 0.6)
		span(deco, DARK, math.min(a, b), math.max(a, b), 0, 1.9, D + 1.2)
		local c = side * (W / 2 + 0.25)
		span(deco, LIGHT, math.min(a, c), math.max(a, c), 2.15, 3.1, D + 0.6)
		local x = side * (sx + W / 2) / 2
		span(deco, DARK, x - 0.7, x + 0.7, 3.3, 3.85, D + 0.9)
	end
end

local function cover(name, at, W, H, D, build, note)
	return ART.breakable({
		kit = KIT,
		name = name,
		at = at,
		size = V(W, H, D),
		sink = SINK,
		bodyRole = MAT,
		class = "Cover",
		note = note,
		build = function(body, origin)
			build(adder(body, origin, "Deco_"), W, H, D)
		end,
	})
end

----------------------------------------------------------------------
-- Tall cover: mats stood on end.
----------------------------------------------------------------------
-- An upright folded mat: three rounded folds on top, two straps with buckles.
local function tallFolded(deco, W, H, D)
	local sx = glyphLimits(W, H)
	local top = H - SINK
	for _, x in { -4.35, 0, 4.35 } do
		deco(LIGHT, "Cylinder", V(D + 0.8, 4, 4), V(x, top, 0), V(0, 90, 0))
	end
	for _, side in { -1, 1 } do
		local a, b = side * sx, side * (W / 2 + 0.7)
		span(deco, LIGHT, math.min(a, b), math.max(a, b), -0.2, top - 0.2, D + 0.7)
		local f = side * (sx + 0.15)
		span(deco, DARK, f - 0.2, f + 0.2, -0.2, top, D + 1)
	end
	for _, y in { 1.7, 14 } do
		span(deco, DARK, -W / 2 - 0.95, W / 2 + 0.95, y - 0.75, y + 0.75, D + 1.6)
		span(deco, "GymSteelLight", -1.2, 1.2, y - 0.55, y + 0.55, D + 1.9)
	end
end

-- A rack of mats on edge: uneven mat tops, light steel posts and rails.
local function tallRack(deco, W, H, D)
	local top = H - SINK
	-- { z, width, x, height over the box top }
	for _, m in { { -3.3, 11.4, -0.5, 0.9 }, { 0, 9.6, 1.0, 1.95 }, { 3.3, 10.4, -0.9, 1.4 } } do
		deco(LIGHT, "Block", V(m[2], m[4] + 0.2, 2.7), V(m[3], top + m[4] / 2 - 0.1, m[1]))
	end
	for _, z in { -1.67, 1.67 } do
		deco(DARK, "Block", V(W + 0.3, top - 0.3, 0.4), V(0, (top - 0.3) / 2, z))
	end
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			deco(
				"GymSteelLight",
				"Block",
				V(0.8, 15, 0.8),
				V(x * (W / 2 + 0.4), 7.5, z * (D / 2 + 0.4))
			)
		end
	end
	for _, y in { 1.6, 13.7 } do
		span(deco, "GymSteelLight", -W / 2 - 0.6, W / 2 + 0.6, y - 0.3, y + 0.3, D + 1.2)
	end
end

----------------------------------------------------------------------
-- Spires: padded columns. Glyph square is 9.8 wide: everything on the broad
-- faces stays outside |x| 4.9 at that height.
----------------------------------------------------------------------
local ROLL_DIA = 2.6

local function cornerRolls(deco, W, H, D)
	local len = H - 0.4
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			deco(
				LIGHT,
				"Cylinder",
				V(len, ROLL_DIA, ROLL_DIA),
				V(x * (W / 2 - 0.6), -SINK + len / 2, z * (D / 2 - 0.35)),
				V(0, 0, 90)
			)
		end
	end
end

local function strap(deco, W, D, y, h)
	span(deco, DARK, -W / 2 - 1, W / 2 + 1, y - h / 2, y + h / 2, D + 2)
end

local function spireA(deco, W, H, D)
	local top = H - SINK
	cornerRolls(deco, W, H, D)
	for _, y in { 3.5, 8.5, 13.1, 25.5, 30.5, 35.5 } do
		strap(deco, W, D, y, 1.2)
	end
	span(deco, LIGHT, -W / 2 - 1.8, W / 2 + 1.8, top - 1.2, top + 1, D + 3)
	span(deco, MAT, -W / 2 + 0.5, W / 2 - 0.5, top + 1, top + 2, D)
end

-- Stacked end pads and two rounded bolsters for a cap.
local function spireB(deco, W, H, D)
	local top = H - SINK
	for _, side in { -1, 1 } do
		for _, p in { { -0.2, 12.6 }, { 14.6, 26.6 }, { 28.6, top - 0.6 } } do
			local a, b = side * (W / 2 - 1.3), side * (W / 2 + 1)
			span(deco, LIGHT, math.min(a, b), math.max(a, b), p[1], p[2], D + 1.6)
		end
	end
	for _, y in { 13.6, 27.6 } do
		strap(deco, W, D, y, 1.6)
	end
	span(deco, DARK, -W / 2 - 1, W / 2 + 1, top - 1.2, top, D + 2)
	for _, z in { -2.3, 2.3 } do
		deco(LIGHT, "Cylinder", V(W + 3, 4, 4), V(0, top, z))
	end
end

-- The wide padded base.
local function spireC(deco, W, H, D)
	local top = H - SINK
	cornerRolls(deco, W, H, D)
	span(deco, LIGHT, -W / 2 - 1, W / 2 + 1, -0.2, 5.5, D + 2)
	strap(deco, W, D, 5.9, 0.8)
	for _, y in { 10.5, 24, 29.5 } do
		strap(deco, W, D, y, 1.4)
	end
	span(deco, LIGHT, -W / 2 - 1.2, W / 2 + 1.2, top - 1.4, top + 0.6, D + 2.6)
	span(deco, DARK, -W / 2 + 0.8, W / 2 - 0.8, top + 0.6, top + 2, D - 0.6)
end

----------------------------------------------------------------------
-- Gates: sealed, but it opens. Light in the joints along both sides and the top,
-- and in the middle joint above and below the key square. Bottom joint dark.
----------------------------------------------------------------------
-- Every seam sits on navy: a GymPaint backing at least GROOVE_EDGE wider than the
-- strip on each side, and the strip stands a little proud of it.
-- Double doors: local X is the 4 thick axis, broad faces face +-X. Key square
-- y 2..16, z -7..7.
local function gateRidge(body, origin)
	local deco = adder(body, origin, "Deco_")
	local seam = adder(body, origin, "Seam_")
	-- the jambs back the side seams
	for _, z in { -1, 1 } do
		deco("GymPaint", "Block", V(5.2, 18, 2.1), V(0, 9, z * 9.8))
	end
	-- the navy head under the lintel backs the top seam and the upper middle seam
	deco("GymPaint", "Block", V(5.2, 1.95, 21.7), V(0, 17.025, 0))
	deco("GymTimber", "Block", V(5.6, 2, 21.9), V(0, 19, 0))
	-- the lower middle joint, under the key square
	deco("GymPaint", "Block", V(4.2, 1.95, 1.1), V(0, 0.975, 0))
	-- push bars, one per leaf, between the key square and the frame
	for _, z in { -1, 1 } do
		deco("GymSteel", "Block", V(5, 6.5, 0.7), V(0, 7, z * 7.75))
	end
	for _, z in { -1, 1 } do
		seam("GateSeam", "Block", V(5.4, 17.15, SEAM_W), V(0, 0.35 + 17.15 / 2, z * 9.3))
	end
	seam("GateSeam", "Block", V(5.4, SEAM_W, 18.6 + SEAM_W), V(0, 17.45, 0))
	seam("GateSeam", "Block", V(5.4, 0.95, SEAM_W), V(0, 16.85, 0))
	seam("GateSeam", "Block", V(4.5, 1.3, SEAM_W), V(0, 1, 0))
end

-- Roller shutter: broad faces face +-Z. Key square x -5..5, y 2..12. This is the one
-- asset that uses the raised child limit (16), for its slat joints.
local function cavePlug(body, origin)
	local deco = adder(body, origin, "Deco_")
	local seam = adder(body, origin, "Seam_")
	-- the guide channels back the side seams
	for _, x in { -1, 1 } do
		deco("GymPaint", "Block", V(1.95, 12.6, 4.2), V(x * 8.32, 6.3, 0))
	end
	-- the rolled drum over the opening
	deco("GymDoorDark", "Cylinder", V(18.8, 4, 4), V(0, 14, 0))
	-- backings for the top seam and the lower middle seam
	deco("GymPaint", "Block", V(16.6, 0.95, 3.3), V(0, 12.485, 0))
	deco("GymPaint", "Block", V(1.1, 1.95, 3.3), V(0, 0.975, 0))
	-- slat joints either side of the key square
	for _, x in { -1, 1 } do
		for _, y in { 3.6, 6.7, 9.8 } do
			deco("GymDoorDark", "Block", V(2.25, 0.6, 3.3), V(x * 6.3, y, 0))
		end
	end
	for _, x in { -1, 1 } do
		seam("GateSeam", "Block", V(SEAM_W, 12.05, 4.4), V(x * 7.9, 0.4 + 12.05 / 2, 0))
	end
	seam("GateSeam", "Block", V(16.12, SEAM_W, 3.45), V(0, 12.48, 0))
	seam("GateSeam", "Block", V(SEAM_W, 0.24, 3.45), V(0, 12.2, 0))
	seam("GateSeam", "Block", V(SEAM_W, 1.4, 3.45), V(0, 1, 0))
end

local function gate(name, at, yaw, size, build, note)
	return ART.breakable({
		kit = KIT,
		name = name,
		at = at,
		yaw = yaw,
		size = size,
		bodyRole = "GymDoor",
		class = "Gate",
		note = note,
		build = build,
	})
end

----------------------------------------------------------------------
-- Cores: slate-blue vinyl on dark steel. Never breaks.
----------------------------------------------------------------------
-- Three foam plinth blocks on a steel frame.
local function corePlinths(model, origin)
	local function P(role, name, size, pos)
		return pr(model, origin, role, "Block", name, size, pos)
	end
	P("GymSteel", "Skid", V(20.8, 2.2, 10.8), V(0, 0.1, 0))
	P("GymVinyl", "BlockL", V(6.2, 5, 10), V(-6.7, 3.7, 0))
	P("GymVinylLight", "BlockM", V(6.6, 4.6, 9.6), V(0, 3.5, 0))
	P("GymVinyl", "BlockR", V(6.2, 5, 10), V(6.7, 3.7, 0))
	for i, x in { -10, -3.45, 3.45, 10 } do
		P("GymSteel", "Upright_" .. i, V(0.6, 5, 10.6), V(x, 3.4, 0))
	end
	P("GymSteelLight", "RailL", V(6.4, 0.5, 10.4), V(-6.7, 3.2, 0))
	P("GymSteelLight", "RailR", V(6.4, 0.5, 10.4), V(6.7, 3.2, 0))
end

-- A steel ball cage with vinyl sides and a vinyl lid.
local function coreCage(model, origin)
	local function P(role, shape, name, size, pos)
		return pr(model, origin, role, shape, name, size, pos)
	end
	P("GymSteel", "Block", "Skid", V(14.6, 1.6, 10.6), V(0, -0.2, 0))
	P("GymVinyl", "Block", "Sides", V(14, 2.4, 10), V(0, 1.8, 0))
	P("GymSteel", "Block", "Back", V(13, 2, 7), V(0, 4, 0))
	P("GymVinylLight", "Block", "Lid", V(14.4, 0.9, 10.4), V(0, 5.25, 0))
	local i = 0
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			i += 1
			P("GymSteel", "Block", "Post_" .. i, V(1, 6.5, 1), V(x * 6.8, 2.25, z * 4.8))
		end
	end
	-- balls in the open band; no reserved hues
	local balls = { { -4.2, -1 }, { 0, -1 }, { 4.2, -1 }, { -2.3, 1 }, { 2.3, 1 } }
	for n, b in balls do
		local role = if n % 2 == 0 then "GymWainscot" else "GymSteelLight"
		P(role, "Ball", "Ball_" .. n, V(2.3, 2.3, 2.3), V(b[1], 3.95, b[2] * 3.9))
	end
	P("GymSteelLight", "Block", "Bar", V(13.6, 0.3, 10.7), V(0, 3.9, 0))
end

-- A scorer's bench: desk top, steel end frames, padded vinyl front and back.
local function coreBench(model, origin)
	local function P(role, name, size, pos)
		return pr(model, origin, role, "Block", name, size, pos)
	end
	P("GymSteel", "Plinth", V(18.4, 1.8, 9.4), V(0, -0.1, 0))
	P("GymVinyl", "Front", V(17, 4.6, 9), V(0, 3.1, 0))
	for i, x in { -5.5, 0, 5.5 } do
		P("GymVinylLight", "Pad_" .. i, V(4.8, 3.4, 9.9), V(x, 3, 0))
	end
	P("GymSteel", "EndL", V(1.2, 7, 10.4), V(-8.8, 2.5, 0))
	P("GymSteel", "EndR", V(1.2, 7, 10.4), V(8.8, 2.5, 0))
	P("GymSteelLight", "DeskLip", V(18.2, 0.4, 10.8), V(0, 5.6, 0))
	P("GymVinyl", "Desk", V(18.8, 0.9, 10.6), V(0, 6.25, 0))
end

local function core(name, at, size, build, note)
	return ART.asset({
		kit = KIT,
		name = name,
		at = at,
		greybox = size,
		refOffset = V(0, size.Y / 2 - SINK, 0),
		class = "Core",
		note = note,
		build = build,
	})
end

----------------------------------------------------------------------
-- Layout: lane 1 is the reviewed set, lane 2 (behind it) holds the variants.
----------------------------------------------------------------------
ART.run("LevelArt: gym cover kit", function()
	local function lane(dz)
		local cursor = row.xMin + 12
		return function(width, gap)
			local x = cursor + width / 2
			cursor = cursor + width + (gap or GAP)
			return V(x, ART.FLOOR_Y, row.z + dz)
		end
	end
	local slot = lane(0)
	local slot2 = lane(LANE2_DZ)

	cover("Cover_Low_A", slot(16, PAIR_GAP), 16, 7, 9, stackA, "mat stack with straps; core beside it")
	core("Core_A", slot(20), V(20, 7, 10), corePlinths, "vinyl plinths: never breaks")

	-- Damage states of the hero build
	local cracked = cover("Cover_Low_A_Cracked", slot(16), 16, 7, 9, stackA, "damage tint 0.30")
	ART.damage(cracked, 0.30, 0)
	ART.glyph(cracked.Body, "R", "red")
	local critical = cover("Cover_Low_A_Critical", slot(16), 16, 7, 9, stackA, "tint 0.60, transparency 0.15")
	ART.damage(critical, 0.60, 0.15)
	ART.glyph(critical.Body, "K", "blue")
	local ghost = cover("Cover_Low_A_Ghost", slot(16), 16, 7, 9, stackA, "regen ghost, transparency 0.82")
	ART.damage(ghost, 0, 0.82)

	cover("Cover_Low_B", slot(22), 22, 6.5, 8.5, accordionB, "folded panel mat")
	cover("Cover_Low_C", slot(11), 11, 7, 8.5, twinC, "two stacks, two heights")
	core("Core_B", slot(14), V(14, 6.5, 10), coreCage, "ball cage")

	cover("Cover_Tall_A", slot(12.5), 12.5, 17.5, 10.5, tallFolded, "upright folded mat, strapped")

	cover("Spire_A", slot(14), 14, 40, 9.5, spireA, "padded column")
	local sc = cover("Spire_A_Cracked", slot(14), 14, 40, 9.5, spireA, "wild gold glyph test")
	ART.glyph(sc.Body, "★", "wild")

	-- the ridge gate is turned so its broad faces face -Z
	gate("Gate_Ridge", slot(20), 90, V(4, 18, 20), gateRidge, "double doors, 14x14 carving field")
	gate("Gate_CavePlug", slot(17), 0, V(17, 14, 3), cavePlug, "roller shutter, 10x10 carving field")

	cover("Cover_Low_D", slot2(12.5), 12.5, 7.5, 10.5, wedgeD, "landing wedge on a stack")
	cover("Cover_Low_E", slot2(18), 18, 6.5, 8.5, rollsE, "rolled mats at the ends")
	cover("Cover_Low_F", slot2(10), 10, 7, 8.5, crashF, "fat crash mat on a pile")
	core("Core_C", slot2(18), V(18, 7.5, 10), coreBench, "scorer's bench")
	cover("Cover_Tall_B", slot2(12), 12, 17.4, 10, tallRack, "rack of mats on edge")
	cover("Spire_B", slot2(14), 14, 44, 9, spireB, "end pads, bolster cap")
	cover("Spire_C", slot2(14), 14, 36, 9.5, spireC, "wide padded base")
end)
return ART.report(KIT)
