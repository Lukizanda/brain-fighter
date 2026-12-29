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
local FULL_CLEAR = 0.1 -- over the glyph square: the dress pass may grow a flush face by 0.05
local SEAM_W = 0.32
local LEAF_JOINT_W = 0.25 -- the dark line where the two door leaves meet
local NARROW_ALLOW = 0.55 -- extra air for a variant that is squeezed in X on the island

local V = Vector3.new
local MAT, LIGHT, DARK = "GymMat", "GymMatLight", "GymMatDark"

-- Part helper: position and rotation (degrees) are local to the asset origin.
local function pr(parent, origin, role, shape, name, size, pos, rot, color)
	rot = rot or Vector3.zero
	return ART.prim(parent, {
		role = role,
		shape = shape,
		name = name,
		size = size,
		color = color,
		cf = origin * CFrame.new(pos) * CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z)),
	})
end

-- Deco_<n> / Seam_<n> adders bound to a body.
local function adder(body, origin, prefix)
	local n = 0
	return function(role, shape, size, pos, rot, color)
		n += 1
		return pr(body, origin, role, shape, prefix .. n, size, pos, rot, color)
	end
end

-- A block given by its extents on X and Y, `depth` deep and centred on Z.
local function span(deco, role, x0, x1, y0, y1, depth)
	return deco(role, "Block", V(x1 - x0, y1 - y0, depth), V((x0 + x1) / 2, (y0 + y1) / 2, 0))
end

----------------------------------------------------------------------
-- Low cover: crash mats. The Body is the middle of the stack; children are the
-- rounded edges of the mats beside and above the glyph square. Softness comes
-- from cylinders: no hard corner sticks out. Top stays flat.
----------------------------------------------------------------------
-- half side of the glyph square (plus air) and the lowest y a full-width piece may have
local function glyphLimits(W, H)
	local half = 0.35 * math.min(W, H)
	-- low covers also dress walls narrower for their height than the asset, so the
	-- side pieces stand well off the square
	return half + GLYPH_GAP + NARROW_ALLOW, H / 2 - SINK + half + FULL_CLEAR
end

local LAYER_GAP = 0.2 -- the crease between two mats
local END_INSET = 0.06 -- keeps two end caps out of one plane
local PIPE_SHADE = -0.06 -- piping and webbing, a step under GymMatDark

-- A cylinder lying along local X, along Z, or standing.
local function cylX(deco, role, len, dia, pos)
	return deco(role, "Cylinder", V(len, dia, dia), pos)
end
local function cylZ(deco, role, len, dia, pos)
	return deco(role, "Cylinder", V(len, dia, dia), pos, V(0, 90, 0))
end
local function cylY(deco, role, len, dia, pos)
	return deco(role, "Cylinder", V(len, dia, dia), pos, V(0, 0, 90))
end

-- A dark webbing piece: piping, carry handle, hook-and-loop strip.
local function webbing(deco, size, pos, rot)
	return deco(DARK, "Block", size, pos, rot, ART.shade(DARK, PIPE_SHADE))
end

-- One side of a thick mat: from |x| = xIn out to xOut, its end a half round.
-- It runs through the Body, so the same two parts show on both broad faces.
local function matEnd(deco, role, side, xIn, xOut, y0, y1, depth)
	local r = (y1 - y0) / 2
	local xc = xOut - r
	deco(role, "Block", V(xc - xIn, y1 - y0, depth), V(side * (xIn + xc) / 2, y0 + r, 0))
	cylZ(deco, role, depth - END_INSET, y1 - y0, V(side * xc, y0 + r, 0))
end

-- A whole mat with every top edge round. `out` is how far it bulges past D / 2.
local function softMat(deco, role, x0, x1, y0, y1, D, out)
	local h = y1 - y0
	local r = h / 2
	local zc = D / 2 + out - r
	local mid, ym = (x0 + x1) / 2, y0 + r
	deco(role, "Block", V(x1 - x0 - h, h, zc * 2), V(mid, ym, 0))
	for _, z in { -zc, zc } do
		cylX(deco, role, x1 - x0 - r, h, V(mid, ym, z))
	end
	for _, x in { x0 + r, x1 - r } do
		cylZ(deco, role, zc * 2 + r, h, V(x, ym, 0))
	end
end

-- The dark piping line along the seam under a top mat.
local function piping(deco, x0, x1, y, D)
	webbing(deco, V(x1 - x0, 0.28, D + 1.3), V((x0 + x1) / 2, y + 0.14, 0))
end

-- A webbing carry handle on a short end; `x` is the end it is sewn to. Never on a
-- broad face: beside the letter it reads as a drawer pull.
local function endHandle(deco, side, x, y)
	webbing(deco, V(0.3, 0.5, 2.6), V(side * (x + 0.1), y, 0))
end

local FLUSH_D = 0.25 -- the mats beside the letter are this much deeper than the Body
local TOP_OUT = 0.25 -- a top mat's edge past a broad face: more reads as a desk top
local SEAM_H = 0.24

-- The piping between the two layers on one side, at the same height on both.
local function seamLine(deco, side, xIn, xOut, y, D)
	webbing(deco, V(xOut - xIn, SEAM_H, D + FLUSH_D + 0.15), V(side * (xIn + xOut) / 2, y, 0))
end

-- One side of a two-mat stack in the Body's own canvas, so the face reads as one
-- continuous pile: a square-ended foot mat and a round-ended upper mat.
local function sideStack(deco, side, sx, foot, upper, h1, full, D)
	deco(MAT, "Block", V(foot - sx, h1, D + FLUSH_D), V(side * (sx + foot) / 2, h1 / 2, 0))
	matEnd(deco, MAT, side, sx, upper, h1, full, D + FLUSH_D)
	seamLine(deco, side, sx, math.min(foot, upper) - 0.3, h1, D)
end

-- A stack of three thick mats with carry handles on its ends.
local function stackA(deco, W, H, D)
	local sx, full = glyphLimits(W, H)
	local top = H - SINK
	local h1 = full / 2
	for _, side in { -1, 1 } do
		local upper = W / 2 + (if side < 0 then 0.25 else 0.7)
		sideStack(deco, side, sx, W / 2 + (if side < 0 then 0.65 else 0.35), upper, h1, full, D)
		endHandle(deco, side, upper, (h1 + full) / 2)
	end
	piping(deco, -W / 2 + 0.4, W / 2 - 0.2, full, D)
	softMat(deco, LIGHT, -W / 2 - 0.4, W / 2 + 0.6, full, top + 0.45, D, TOP_OUT)
end

-- A folded mat: big half rounds where the layers turn back on themselves, low on
-- one end and high on the other.
local function accordionB(deco, W, H, D)
	local sx, full = glyphLimits(W, H)
	local top = H - SINK
	local h1 = full / 2
	local depth = D + FLUSH_D
	local xc = W / 2 + 0.8 - h1
	cylZ(deco, MAT, depth - END_INSET, full, V(-xc, h1, 0))
	deco(MAT, "Block", V(xc - sx, full, depth), V(-(sx + xc) / 2, h1, 0))
	seamLine(deco, -1, sx, xc + 0.6, h1, D)
	local r = (top + 0.3 - h1) / 2
	local xc2 = W / 2 + 0.85 - r
	cylZ(deco, MAT, depth - END_INSET, r * 2, V(xc2, h1 + r, 0))
	deco(MAT, "Block", V(xc2 - sx, full - h1, depth), V((sx + xc2) / 2, (h1 + full) / 2, 0))
	deco(MAT, "Block", V(W / 2 + 0.3 - sx, h1, depth - END_INSET), V((sx + W / 2 + 0.3) / 2, h1 / 2, 0))
	seamLine(deco, 1, sx, W / 2, h1, D)
	endHandle(deco, -1, W / 2 + 0.75, h1)
	endHandle(deco, 1, W / 2 + 0.8, h1 + r)
	piping(deco, -W / 2 + 0.4, W / 2 - 0.4, full, D)
	softMat(deco, LIGHT, -W / 2 - 0.3, W / 2 + 0.3, full, top + 0.45, D, TOP_OUT)
end

-- Two stacks side by side: a tall one on the left, a lower one on the right.
local function twinC(deco, W, H, D)
	local sx, full = glyphLimits(W, H)
	local top = H - SINK
	local h1 = full / 2
	local xe = W / 2 + 0.85
	sideStack(deco, -1, sx, xe, xe - 0.45, h1, full, D)
	sideStack(deco, 1, sx, xe - 0.6, xe, h1, full, D)
	piping(deco, -W / 2 + 0.2, W / 2 - 0.2, full, D)
	softMat(deco, LIGHT, -xe + 0.15, 0.8, full, top + 0.45, D, TOP_OUT)
	matEnd(deco, LIGHT, 1, 1, xe - 0.5, full, top - 0.35, D + FLUSH_D)
end

-- A landing wedge leaning on a stack: the incline is one whole end of the piece,
-- with piping down its slope.
local function wedgeD(deco, W, H, D)
	local sx, full = glyphLimits(W, H)
	local top = H - SINK
	local run = W / 2 + 0.6 - sx
	local h = full - 0.15
	deco(LIGHT, "Wedge", V(D + 0.5, h, run), V(-(sx + run / 2), h / 2, 0), V(0, 90, 0))
	local slope = math.atan2(h, run)
	webbing(
		deco,
		V(math.sqrt(run * run + h * h) - 1.3, 0.35, D + 0.7),
		V(-(sx + run / 2), h / 2 + 0.1, 0),
		V(0, 0, math.deg(slope))
	)
	cylZ(deco, LIGHT, D + 0.5, 0.9, V(-(sx + run) + 0.25, 0.45, 0))
	local h1 = full / 2
	sideStack(deco, 1, sx, W / 2 + 0.55, W / 2 + 0.2, h1, full, D)
	endHandle(deco, 1, W / 2 + 0.2, (h1 + full) / 2)
	piping(deco, -W / 2 + 0.3, W / 2 - 0.3, full, D)
	softMat(deco, LIGHT, -W / 2 - 0.4, W / 2 + 0.5, full, top + 0.45, D, TOP_OUT)
end

-- Rolled mats stacked at both ends under a flat top mat.
local function rollsE(deco, W, H, D)
	local _, full = glyphLimits(W, H)
	local top = H - SINK
	local dia = 2.7
	for _, side in { -1, 1 } do
		for _, y in { 1.35, 4.05 } do
			local x = side * (W / 2 - 0.4)
			cylZ(deco, LIGHT, D + 1.4, dia, V(x, y, 0))
			cylZ(deco, DARK, D + 1.7, 1.1, V(x, y, 0))
		end
	end
	piping(deco, -W / 2 + 2, W / 2 - 2, full, D)
	softMat(deco, LIGHT, -W / 2 + 1.2, W / 2 - 1.2, full, top + 0.45, D, TOP_OUT)
end

-- Very fat mats, each pushed a little off the one below, with two hook-and-loop
-- strips across the top.
local function crashF(deco, W, H, D)
	local sx, full = glyphLimits(W, H)
	local top = H - SINK
	local h1 = full / 2
	for _, side in { -1, 1 } do
		sideStack(
			deco,
			side,
			sx,
			W / 2 + (if side < 0 then 0.15 else 0.85),
			W / 2 + (if side < 0 then 0.85 else 0.2),
			h1,
			full,
			D
		)
		webbing(deco, V(1.1, 0.2, D + 2 * TOP_OUT + 0.2), V(side * (sx + 0.85), top + 0.38, 0))
	end
	piping(deco, -W / 2 + 0.3, W / 2 - 0.3, full, D)
	softMat(deco, LIGHT, -W / 2 - 0.5, W / 2 + 0.8, full, top + 0.4, D, TOP_OUT)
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
-- Tall cover and spires: one continuous padded post, as round goalpost padding.
-- A bolster stands full height at each corner, teal straps wrap the whole post,
-- a dark foot band at the floor and a soft cap on top. No ledges.
----------------------------------------------------------------------
local BOLSTER_OUT = 0.4 -- a bolster's outer tangent past the Body
local STRAP_H = 1.3
local STRAP_PROUD = 0.08 -- past the bolsters: snug, never a ledge
-- School teal, so the bands read from across the arena (canvas straps faded into
-- the pads). Not slate-blue: that means permanent cover.
local STRAP_ROLE = "GymWainscot"
local CAP_H = 1.6

-- The fattest bolster that stays off the letter's square: the part of it standing
-- in front of a broad face may not reach inside the square. (A fatter one would
-- also leave the Body's square corner poking out past it.)
local function bolsterDia(W, H)
	local room = W / 2 - 0.35 * math.min(W, H) - 0.05
	local a = room + BOLSTER_OUT
	return 2 * (a + BOLSTER_OUT - math.sqrt(2 * a * BOLSTER_OUT))
end

local function post(deco, W, H, D, bolster, footH, straps)
	local top = H - SINK
	local dia = bolsterDia(W, H)
	local high = top + 0.45 - CAP_H / 2
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local at = V(x * (W / 2 + BOLSTER_OUT - dia / 2), high / 2, z * (D / 2 + BOLSTER_OUT - dia / 2))
			cylY(deco, bolster, high, dia, at)
		end
	end
	deco(DARK, "Block", V(W + 0.3, footH, D + 0.3), V(0, footH / 2, 0))
	-- each strap is one band round the whole post, just proud of the bolsters
	local wrap = 2 * (BOLSTER_OUT + STRAP_PROUD)
	for _, y in straps do
		deco(STRAP_ROLE, "Block", V(W + wrap, STRAP_H, D + wrap), V(0, y, 0))
	end
	softMat(deco, bolster, -W / 2 - 0.1, W / 2 + 0.1, top + 0.45 - CAP_H, top + 0.45, D, 0.1)
end

-- The rows the letter's square takes, over the floor.
local function glyphRows(W, H)
	local half = 0.35 * math.min(W, H) + GLYPH_GAP
	local mid = H / 2 - SINK
	return mid - half, mid + half
end

local function tallFolded(deco, W, H, D)
	local lo, hi = glyphRows(W, H)
	post(deco, W, H, D, MAT, lo - 1, { lo - STRAP_H / 2, hi + 1.2 })
end

local function tallRack(deco, W, H, D)
	local lo, hi = glyphRows(W, H)
	post(deco, W, H, D, LIGHT, lo - 1, { lo - STRAP_H / 2, hi + 1.2 })
end

local function spireStraps(W, H)
	local lo, hi = glyphRows(W, H)
	local top = H - SINK
	return { lo - 1, hi + 1, hi + (top - hi) * 0.5, top - CAP_H - 0.8 }
end

local function spireA(deco, W, H, D)
	post(deco, W, H, D, MAT, 2.4, spireStraps(W, H))
end

-- Two-tone: pale bolsters on the canvas Body.
local function spireB(deco, W, H, D)
	post(deco, W, H, D, LIGHT, 2.4, spireStraps(W, H))
end

-- A tall dark foot.
local function spireC(deco, W, H, D)
	post(deco, W, H, D, MAT, 6, spireStraps(W, H))
end

----------------------------------------------------------------------
-- Gates: sealed, but it opens. Light in the joints along both sides and the top.
-- Bottom joint dark.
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
	-- the navy head under the lintel backs the top seam
	deco("GymPaint", "Block", V(5.2, 1.1, 21.7), V(0, 17.45, 0))
	deco("GymTimber", "Block", V(5.6, 2, 21.9), V(0, 19, 0))
	-- the unlit joint between the two leaves, above and below the key square
	deco("GymPaint", "Block", V(4.2, 0.88, LEAF_JOINT_W), V(0, 16.46, 0))
	deco("GymPaint", "Block", V(4.2, 1.98, LEAF_JOINT_W), V(0, 0.99, 0))
	-- push bars, one per leaf, between the key square and the frame
	for _, z in { -1, 1 } do
		deco("GymSteel", "Block", V(5, 6.5, 0.7), V(0, 7, z * 7.75))
	end
	for _, z in { -1, 1 } do
		seam("GateSeam", "Block", V(5.4, 17.15, SEAM_W), V(0, 0.35 + 17.15 / 2, z * 9.3))
	end
	seam("GateSeam", "Block", V(5.4, SEAM_W, 18.6 + SEAM_W), V(0, 17.45, 0))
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
	-- backing for the top seam
	deco("GymPaint", "Block", V(16.6, 0.95, 3.3), V(0, 12.485, 0))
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

	cover("Cover_Low_A", slot(16, PAIR_GAP), 16, 7, 9, stackA, "mat stack, end handles; core beside it")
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

	cover("Cover_Tall_A", slot(12.5), 12.5, 17.5, 10.5, tallFolded, "padded post: corner bolsters, straps")

	cover("Spire_A", slot(14), 14, 40, 9.5, spireA, "padded column: plain")
	local sc = cover("Spire_A_Cracked", slot(14), 14, 40, 9.5, spireA, "wild gold glyph test")
	ART.glyph(sc.Body, "★", "wild")

	-- the ridge gate is turned so its broad faces face -Z
	gate("Gate_Ridge", slot(20), 90, V(4, 18, 20), gateRidge, "double doors, 14x14 carving field")
	gate("Gate_CavePlug", slot(17), 0, V(17, 14, 3), cavePlug, "roller shutter, 10x10 carving field")

	cover("Cover_Low_D", slot2(12.5), 12.5, 7.5, 10.5, wedgeD, "landing wedge against a stack")
	cover("Cover_Low_E", slot2(18), 18, 6.5, 8.5, rollsE, "rolled mats at the ends")
	cover("Cover_Low_F", slot2(10), 10, 7, 8.5, crashF, "fat crash mats, hook-and-loop strips on top")
	core("Core_C", slot2(18), V(18, 7.5, 10), coreBench, "scorer's bench")
	cover("Cover_Tall_B", slot2(12), 12, 17.4, 10, tallRack, "padded post, two-tone")
	cover("Spire_B", slot2(14), 14, 44, 9, spireB, "padded column: two-tone")
	cover("Spire_C", slot2(14), 14, 36, 9.5, spireC, "padded column: tall dark foot")
end)
return ART.report(KIT)
