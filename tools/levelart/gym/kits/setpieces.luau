-- School-gym set pieces (gym/README.md, Kit_GymSet): centre circle, spectators'
-- gallery, equipment store, pads, floor scatter, roof truss, floodlight, paper
-- planes. Stands for the same greybox boxes as kits/setpieces.luau.
-- Run: see ../README.md.
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())
local KIT = "Kit_GymSet"
local row = ART.ROWS.GymSet
local FLOOR = ART.FLOOR_Y
local rng = Random.new(2190)

local rad = math.rad

-- Box from extents, in the asset's local space.
local function box(model: Instance, o: CFrame, role: string, x0, x1, y0, y1, z0, z1, name: string?, color: Color3?, shadow: boolean?)
	return ART.prim(model, {
		role = role,
		name = name,
		size = Vector3.new(x1 - x0, y1 - y0, z1 - z0),
		cf = o * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		color = color,
		shadow = shadow,
	})
end

-- Upright cylinder (a Cylinder lies along X, so it is turned), from y0 to y1.
local function drum(model: Instance, o: CFrame, role: string, x, z, dia: number, y0, y1, name: string?, color: Color3?, shadow: boolean?)
	return ART.prim(model, {
		role = role,
		name = name,
		shape = "Cylinder",
		size = Vector3.new(y1 - y0, dia, dia),
		cf = o * CFrame.new(x, (y0 + y1) / 2, z) * CFrame.Angles(0, 0, math.pi / 2),
		color = color,
		shadow = shadow,
	})
end

-- Flat inlay disc with its top at `top`.
local function disc(model: Instance, o: CFrame, role: string, dia: number, top: number, name: string?)
	return drum(model, o, role, 0, 0, dia, top - 0.3, top, name)
end

-- Flat strip centred at (x, z), its length turned `yawDeg` from local +X.
local function bar(model: Instance, o: CFrame, role: string, x, z, len, width, yawDeg, top, name: string?)
	return ART.prim(model, {
		role = role,
		name = name,
		size = Vector3.new(len, 0.2, width),
		cf = o * CFrame.new(x, top - 0.1, z) * CFrame.Angles(0, rad(yawDeg), 0),
	})
end

-- One face of a wall. `cx, cz` is the middle of the greybox face, `yawDeg` turns
-- local +Z outward, x0..x1 runs along the face. The wall recipe's three bands.
local function faceBands(model: Instance, o: CFrame, cx, cz, yawDeg, x0, x1)
	local face = o * CFrame.new(cx, 0, cz) * CFrame.Angles(0, rad(yawDeg), 0)
	box(model, face, "GymTimberDark", x0, x1, 0, 1.4, -0.2, 0.4, "Skirting")
	box(model, face, "GymWainscot", x0, x1, 1.4, 6.3, -0.2, 0.2, "Wainscot")
	box(model, face, "GymTimber", x0, x1, 6.3, 7.1, -0.2, 0.4, "Rail")
end

-- A blank navy board in a timber frame, on a face (the bot arena's sign boards).
local function signBoard(model: Instance, o: CFrame, cx, cz, yawDeg, w, y0, y1)
	local face = o * CFrame.new(cx, 0, cz) * CFrame.Angles(0, rad(yawDeg), 0)
	local h = w / 2
	box(model, face, "GymPaint", -h, h, y0, y1, -0.2, 0.2, "Board")
	box(model, face, "GymTimber", -h - 0.5, h + 0.5, y1, y1 + 0.5, -0.2, 0.45, "BoardTop")
	box(model, face, "GymTimber", -h - 0.5, h + 0.5, y0 - 0.5, y0, -0.2, 0.45, "BoardSill")
	box(model, face, "GymTimber", -h - 0.5, -h, y0, y1, -0.2, 0.45, "BoardSide")
	box(model, face, "GymTimber", h, h + 0.5, y0, y1, -0.2, 0.45, "BoardSide")
end

----------------------------------------------------------------------
-- Centre circle
----------------------------------------------------------------------
-- Cylinders show as polygons at this size, so the two rings are redrawn as
-- short tangent bars whose outer corners sit on the radius and never past it.
local RING_SIDES = 48
local RING_OUT, RING_WIDTH = 22, 1.2 -- the outer ring: Ground Slam's reach
local INNER_OUT, INNER_WIDTH = 15.5, 0.5
-- The emblem: a brain seen from above on a pale disc, four arcs round it and a
-- tapered spoke each way along its middle, as a court's halfway line. Points are
-- { u across, v along the middle groove }; one half is drawn and mirrored.
local EMBLEM_DIA = 17
local BRAIN_SCALE = 1.2 -- applied to every brain point and size below
local BRAIN_LOBES = { { 2.1, 3, 4.4 }, { 2.9, 0.3, 5.2 }, { 2.3, -2.7, 4.4 } } -- u, v, diameter
local BRAIN_GROOVE_W, BRAIN_FOLD_W = 0.6, 0.45
local BRAIN_GROOVE_FROM, BRAIN_GROOVE_TO = -4.6, 4.9
local BRAIN_FOLDS = {
	{ { 0.2, 2.5 }, { 1.5, 2.1 }, { 2.4, 2.9 }, { 3.4, 2.9 } },
	{ { 5.3, 0.9 }, { 3.9, 0.3 }, { 2.7, 0.9 }, { 1.7, 0 } },
	{ { 0.2, -1.9 }, { 1.5, -2.4 }, { 2.4, -1.7 }, { 3.8, -2.6 } },
}
local SPOKE_IN, SPOKE_OUT = 6.8, 15.2 -- radii; the outer end runs into the inner ring
local SPOKE_TIP_W, SPOKE_ROOT_W = 0.6, 3.2
local ARC_RADIUS, ARC_WIDTH = 10.8, 1.5
local ARC_SPAN, ARC_CHORDS = 64, 8 -- degrees, centred on each diagonal

local function ring(model: Instance, o: CFrame, outer, width, top, name: string)
	local half = math.pi / RING_SIDES
	local mid = outer * math.cos(half) - width / 2
	for i = 0, RING_SIDES - 1 do
		local a = i * 2 * half
		bar(model, o, "GymLine", math.cos(a) * mid, math.sin(a) * mid, 2 * outer * math.sin(half), width,
			-(math.deg(a) + 90), top, name)
	end
end

-- A painted line through a list of { u, v } points; `s` mirrors it across.
local function stroke(model: Instance, o: CFrame, points, s: number, width, top, name: string)
	for i = 1, #points - 1 do
		local a = Vector2.new(s * points[i][1], points[i][2]) * BRAIN_SCALE
		local c = Vector2.new(s * points[i + 1][1], points[i + 1][2]) * BRAIN_SCALE
		local m, d = (a + c) / 2, c - a
		bar(model, o, "GymPaint", m.X, m.Y, d.Magnitude + width * 0.6, width,
			-math.deg(math.atan2(d.Y, d.X)), top, name)
	end
end

local function buildDais(model: Model, o: CFrame)
	-- The greybox dais stands 1 stud proud of the floor: the skirt closes its side.
	drum(model, o, "GymPaint", 0, 0, 44, -1, 0, "Skirt")
	disc(model, o, "GymLine", 44, 0.06, "OuterDisc") -- radius 22, Ground Slam's reach
	disc(model, o, "GymPaint", 2 * (RING_OUT - RING_WIDTH) + 0.8, 0.09, "Field")
	ring(model, o, RING_OUT, RING_WIDTH, 0.12, "OuterRing")
	ring(model, o, INNER_OUT, INNER_WIDTH, 0.13, "InnerRing")

	for k = 0, 3 do
		local step = ARC_SPAN / ARC_CHORDS
		for i = 0, ARC_CHORDS - 1 do
			local mid = k * 90 + 45 - ARC_SPAN / 2 + (i + 0.5) * step
			local a = rad(mid)
			local chord = 2 * ARC_RADIUS * math.sin(rad(step) / 2) + 0.08
			bar(model, o, "GymLine", math.cos(a) * ARC_RADIUS, math.sin(a) * ARC_RADIUS, chord, ARC_WIDTH,
				-(mid + 90), 0.14, "Arc")
		end
	end
	local length = SPOKE_OUT - SPOKE_IN
	local core = SPOKE_TIP_W / 2
	for _, s in { -1, 1 } do
		bar(model, o, "GymLine", 0, s * (SPOKE_IN + length / 2), length, SPOKE_TIP_W, 90, 0.15, "Spoke")
		for _, t in { -1, 1 } do
			-- Each flank is a thin right triangle, widest at the outer end.
			local corner = o:PointToWorldSpace(Vector3.new(t * core, 0.05, s * SPOKE_OUT))
			local along = o:VectorToWorldSpace(Vector3.new(0, 0, -s * length))
			local across = o:VectorToWorldSpace(Vector3.new(t * (SPOKE_ROOT_W / 2 - core), 0, 0))
			ART.tri(model, "GymLine", corner, along, across, 0.2, "SpokeFlank")
		end
	end

	disc(model, o, "GymLine", EMBLEM_DIA, 0.16, "EmblemDisc")
	for _, s in { -1, 1 } do
		for _, l in BRAIN_LOBES do
			drum(model, o, "GymWainscot", s * l[1] * BRAIN_SCALE, l[2] * BRAIN_SCALE, l[3] * BRAIN_SCALE, -0.1, 0.17 + (l[2] % 1) * 0.004, "BrainLobe")
		end
		for _, fold in BRAIN_FOLDS do
			stroke(model, o, fold, s, BRAIN_FOLD_W * BRAIN_SCALE, 0.19, "BrainFold")
		end
	end
	stroke(model, o, { { 0, BRAIN_GROOVE_FROM }, { 0, BRAIN_GROOVE_TO } }, 1, BRAIN_GROOVE_W * BRAIN_SCALE, 0.2, "BrainGroove")
end

----------------------------------------------------------------------
-- Spectators' gallery
----------------------------------------------------------------------
-- The real ArrivalPoint (a 1-high plinth the dress pass hides) sits 2 studs
-- toward +Z of the shelf's centre.
local ARRIVE_Z = 2

local function buildOverlook(model: Model, o: CFrame)
	box(model, o, "GymWall", -15, 15, 0, 15.2, -11, 11, "Wall")
	faceBands(model, o, 0, -11, 180, -15, 15)
	faceBands(model, o, 0, 11, 0, -15, 15)
	faceBands(model, o, -15, 0, -90, -11, 11)
	faceBands(model, o, 15, 0, 90, -11, 11)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local x, z = sx * 14.8, sz * 10.8
			box(model, o, "GymTimber", x - 0.8, x + 0.8, 0, 15.2, z - 0.8, z + 0.8, "CornerPost")
		end
		box(model, o, "GymTimber", -0.6, 0.6, 7.1, 15.2, sx * 11 - 0.4, sx * 11 + 0.4, "Rib")
	end
	box(model, o, "GymTimber", -15.6, 15.6, 15.2, 15.9, -11.6, 11.6, "Cap")
	box(model, o, "GymFloor", -14.4, 14.4, 15.6, 16, -10.4, 10.4, "Deck")

	-- Balustrade: open in the middle of the front, where a player drops off.
	local function post(x, z)
		box(model, o, "GymTimberDark", x - 0.45, x + 0.45, 15.9, 18.4, z - 0.45, z + 0.45, "Baluster")
	end
	for _, sx in { -1, 1 } do
		post(sx * 14.8, -10.8)
		post(sx * 14.8, 0)
		post(sx * 14.8, 10.8)
		post(sx * 5.4, -10.8)
		box(model, o, "GymTimber", sx * 14.8 - 0.55, sx * 14.8 + 0.55, 18.3, 19, -11.35, 11.35, "Handrail")
		local x0, x1 = sx * 4.9, sx * 14.3
		box(model, o, "GymTimber", math.min(x0, x1), math.max(x0, x1), 18.3, 19, -11.35, -10.25, "Handrail")
	end
	box(model, o, "GymTimber", -14.3, 14.3, 18.3, 19, 10.25, 11.35, "Handrail")

	-- Arrival mark: a navy plinth where the greybox pad is, with a pale inlay.
	local z = ARRIVE_Z
	box(model, o, "GymPaint", -4, 4, 16, 17, z - 4, z + 4, "Plinth")
	box(model, o, "GymLine", -3.2, 3.2, 16.9, 17.08, z - 3.2, z - 2.6, "Inlay")
	box(model, o, "GymLine", -3.2, 3.2, 16.9, 17.08, z + 2.6, z + 3.2, "Inlay")
	box(model, o, "GymLine", -3.2, -2.6, 16.9, 17.08, z - 2.6, z + 2.6, "Inlay")
	box(model, o, "GymLine", 2.6, 3.2, 16.9, 17.08, z - 2.6, z + 2.6, "Inlay")
	drum(model, o, "GymLine", 0, z, 2.6, 16.9, 17.1, "InlayDot")
end

----------------------------------------------------------------------
-- Equipment store (the cave)
----------------------------------------------------------------------
-- Keep clear: chamber x +-16, z +-14, y 0..14; mouth x +-8.5; lane x +-10.5 in
-- front of z = -18 (nothing at all stands proud of the front face there).
local LANE_HALF = 10.5
-- The shutter's guide rails stand 0.9 proud of its box: the reveal starts beyond them.
local REVEAL_IN = 9.45

local function buildCave(model: Model, o: CFrame)
	local dark = ART.shade("GymPaint", -0.055)
	-- Walls: cream outside, a dark lining on the chamber side.
	box(model, o, "GymWall", -20, -16.2, 0, 16.4, -18, 18, "WallL")
	box(model, o, "GymWall", 16.2, 20, 0, 16.4, -18, 18, "WallR")
	box(model, o, "GymWall", -16.2, 16.2, 0, 16.4, 14.2, 18, "WallBack")
	box(model, o, "GymPaint", -16.2, -16, 0, 14, -14, 14, "Lining", dark)
	box(model, o, "GymPaint", 16, 16.2, 0, 14, -14, 14, "Lining", dark)
	box(model, o, "GymPaint", -16.2, 16.2, 0, 14, 14, 14.2, "Lining", dark)
	box(model, o, "GymPaint", -16.2, 16.2, 14, 16.4, -14.2, 14.2, "Ceiling", dark)
	for _, s in { -1, 1 } do
		local function span(a, b)
			return math.min(s * a, s * b), math.max(s * a, s * b)
		end
		local x0, x1 = span(LANE_HALF + 0.03, 16.2) -- 0.03 behind the jamb's face
		box(model, o, "GymWall", x0, x1, 0, 16.4, -18, -14.2, "WallFront")
		x0, x1 = span(REVEAL_IN, 16)
		box(model, o, "GymPaint", x0, x1, 0, 14, -14.2, -14, "Lining", dark)
		-- Doorway: dark reveal flush with the face, then a timber jamb outside the lane.
		x0, x1 = span(REVEAL_IN, LANE_HALF)
		box(model, o, "GymTimberDark", x0, x1, 0, 14, -18, -14.2, "Reveal")
		x0, x1 = span(LANE_HALF, 13)
		box(model, o, "GymTimber", x0, x1, 0, 16.4, -18.8, -17.6, "Jamb")
		faceBands(model, o, 0, -18, 180, span(13, 20))
		faceBands(model, o, s * 20, 0, s * 90, -18, 18)
		-- Corner posts and one rib in the middle of each side.
		for _, sz in { -1, 1 } do
			local x, z = s * 19.8, sz * 17.8
			box(model, o, "GymTimber", x - 0.8, x + 0.8, 0, 16.4, z - 0.8, z + 0.8, "CornerPost")
		end
		box(model, o, "GymTimber", s * 20 - 0.5, s * 20 + 0.5, 7.1, 16.4, -0.8, 0.8, "Rib")
		signBoard(model, o, s * 20, -9, s * 90, 9, 9.4, 13.6)
	end
	faceBands(model, o, 0, 18, 0, -20, 20)
	box(model, o, "GymTimber", -0.8, 0.8, 7.1, 16.4, 17.6, 18.5, "Rib")

	-- The blank navy lintel board over the door, timber above and below it.
	box(model, o, "GymTimberDark", -LANE_HALF, LANE_HALF, 14, 14.5, -18, -14.2, "LintelSill")
	box(model, o, "GymPaint", -LANE_HALF, LANE_HALF, 14.5, 15.9, -17.7, -14.2, "LintelBoard")
	box(model, o, "GymTimber", -LANE_HALF, LANE_HALF, 15.9, 16.4, -18, -14.2, "LintelHead")

	-- Flat roof with a timber cap, proud of the walls except over the lane.
	box(model, o, "GymTimberDark", -19, 19, 16.4, 17.5, -17, 17, "RoofDeck")
	box(model, o, "GymTimber", -20.7, -18.6, 16.4, 18, -18, 18.7, "Cap")
	box(model, o, "GymTimber", 18.6, 20.7, 16.4, 18, -18, 18.7, "Cap")
	box(model, o, "GymTimber", -18.6, 18.6, 16.4, 18, 16.6, 18.7, "Cap")
	box(model, o, "GymTimber", -18.6, 18.6, 16.4, 18, -18, -16.6, "Cap")
	for _, s in { -1, 1 } do
		box(model, o, "GymTimber", math.min(s * 13, s * 20.7), math.max(s * 13, s * 20.7), 16.4, 18, -18.8, -18, "CapLip")
	end

	-- Stored on the roof, toward the back. Permanent, so vinyl and timber, not canvas.
	local function mat(x, z, w, d, y0, h, yaw, role)
		local cf = o * CFrame.new(x, y0 + h / 2, z) * CFrame.Angles(0, rad(yaw), 0)
		ART.prim(model, {
			role = role,
			name = "RoofMat",
			size = Vector3.new(w, h, d),
			cf = cf,
			color = ART.shade(role, rng:NextNumber(-0.02, 0.02)),
		})
		for _, sx in { -1, 1 } do
			ART.prim(model, {
				role = "GymSteel",
				name = "Strap",
				size = Vector3.new(0.9, h + 0.15, d + 0.15),
				cf = cf * CFrame.new(sx * w * 0.28, 0, 0),
			})
		end
	end
	mat(-9, 6, 15, 10, 17.5, 2.4, 4, "GymVinyl")
	mat(-9.5, 6.4, 14, 9.4, 19.9, 2.4, -5, "GymVinylLight")
	mat(-8.6, 5.8, 13, 9, 22.3, 2.4, 3, "GymVinyl")
	-- Vaulting box: tapering timber tiers with a padded top, to +30.
	local vx, vz = 8, 6
	for i = 0, 3 do
		local w, d = 13 - i * 1.3, 8.4 - i * 0.7
		local y = 17.5 + i * 2.7
		box(model, o, "GymTimber", vx - w / 2, vx + w / 2, y, y + 2.45, vz - d / 2, vz + d / 2, "VaultTier",
			ART.shade("GymTimber", if i % 2 == 0 then 0.04 else -0.02))
		box(model, o, "GymTimberDark", vx - w / 2 + 0.3, vx + w / 2 - 0.3, y + 2.45, y + 2.7, vz - d / 2 + 0.3, vz + d / 2 - 0.3, "VaultGap")
	end
	box(model, o, "GymVinyl", vx - 4.8, vx + 4.8, 28.3, 30, vz - 3.2, vz + 3.2, "VaultPad")
end

-- The cave's cladding rocks: a foam plinth on a steel skid. The dress pass
-- stretches it 0.6x to 1.6x, so it is only slabs and bands.
local function buildCladding(model: Model, o: CFrame)
	for _, s in { -1, 1 } do
		box(model, o, "GymSteel", s * 4 - 1.4, s * 4 + 1.4, 0, 0.8, -6, 6, "Runner")
	end
	box(model, o, "GymSteel", -5.8, 5.8, 0.8, 1.6, -5.8, 5.8, "Skid")
	box(model, o, "GymVinyl", -5.7, 5.7, 1.6, 9, -5.7, 5.7, "Block")
	box(model, o, "GymVinylLight", -6, 6, 4.6, 6, -6, 6, "Band")
	box(model, o, "GymVinylLight", -5.4, 5.4, 9, 10, -5.4, 5.4, "TopPad")
end

----------------------------------------------------------------------
-- Pads: a square navy base over the whole footprint, a steel ring on a navy disc.
----------------------------------------------------------------------
local function padBase(model: Instance, o: CFrame, size: number)
	local h = size / 2
	box(model, o, "GymPaint", -h, h, 0, 0.8, -h, h, "Body")
	drum(model, o, "GymSteelLight", 0, 0, size - 0.4, 0.6, 0.94, "SteelRing")
	drum(model, o, "GymPaint", 0, 0, size - 2.4, 0.66, 0.97, "Field")
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			drum(model, o, "GymSteel", sx * (h - 0.9), sz * (h - 0.9), 1.4, 0.8, 1.2, "Stud")
		end
	end
end

local function buildPadEntry(model: Model, o: CFrame)
	padBase(model, o, 12)
	drum(model, o, "PadEnter", 0, 0, 8.4, 0.7, 1.0, "Glow")
	drum(model, o, "GymPaint", 0, 0, 7.6, 0.7, 1.03, "GlowInner")
	-- Two chevrons pointing +Z, into the fight.
	for _, z in { 1.4, -1.0 } do
		bar(model, o, "PadEnter", -0.95, z - 0.4, 2.9, 0.6, -40, 1.08, "Chevron")
		bar(model, o, "PadEnter", 0.95, z - 0.4, 2.9, 0.6, 40, 1.08, "Chevron")
	end
end

local function buildPadReturn(model: Model, o: CFrame)
	padBase(model, o, 14)
	drum(model, o, "PadReturn", 0, 0, 10.4, 0.7, 1.0, "Glow")
	drum(model, o, "GymPaint", 0, 0, 9.6, 0.7, 1.03, "GlowInner")
	-- A big arrow out, toward -Z.
	box(model, o, "PadReturn", -0.4, 0.4, 0.9, 1.08, -2.8, 3.2, "Shaft")
	bar(model, o, "PadReturn", -1.1, -1.9, 3.3, 0.8, 42, 1.09, "Head")
	bar(model, o, "PadReturn", 1.1, -1.9, 3.3, 0.8, -42, 1.09, "Head")
end

local function buildPadSpawn(model: Model, o: CFrame)
	padBase(model, o, 8)
	drum(model, o, "GymLine", 0, 0, 3.8, 0.7, 1.0, "Ring")
	drum(model, o, "GymPaint", 0, 0, 2.8, 0.7, 1.03, "RingInner")
	drum(model, o, "GymLine", 0, 0, 1, 0.7, 1.06, "Dot")
end

----------------------------------------------------------------------
-- Floor scatter
----------------------------------------------------------------------
-- The scatter pass clones these by the name prefixes "Cone" and "Bell". A
-- piece's parts lie within its PIECE_REACH of its first part, and pieces here
-- stand further apart than that.
local DRESS_CONES = { { 7, 3 }, { 10.5, 1 }, { 13, -3 }, { -11, -2 } } -- x, z
local DRESS_BELLS = { -- x, z, yaw, plate role
	{ -6, 4, 20, "GymVinyl" },
	{ -2.5, 7, -35, "GymWainscot" },
	{ 5, -6, 55, "GymPaint" },
}
-- A dumbbell lying along local X, resting on its larger plates. Each end, from
-- the middle out: { name, role (nil = the plate colour), inner x, thickness,
-- diameter, shade }.
local BELL_AXIS_Y = 0.75 -- the larger plate's radius
local BELL_GRIP_LEN, BELL_GRIP_DIA = 1.6, 0.4
local BELL_END = {
	{ "BellCollar", "GymSteel", 0.62, 0.16, 0.66, 0 },
	{ "BellPlate", nil, 0.78, 0.4, 2 * BELL_AXIS_Y, 0 },
	{ "BellPlateOuter", nil, 1.18, 0.3, 1.14, 0.045 },
	{ "BellCap", "GymSteelLight", 1.48, 0.12, 0.52, 0 },
}

local function dumbbell(model: Instance, o: CFrame, plateRole: string)
	local function disk(name: string, role: string, x: number, length: number, dia: number, delta: number)
		ART.prim(model, {
			role = role,
			name = name,
			shape = "Cylinder",
			size = Vector3.new(length, dia, dia),
			cf = o * CFrame.new(x, BELL_AXIS_Y, 0),
			color = ART.shade(role, delta),
		})
	end
	-- The grip first: the scatter pass takes a piece's foot from its first part.
	disk("BellGrip", "GymSteelLight", 0, BELL_GRIP_LEN, BELL_GRIP_DIA, 0)
	for _, s in { -1, 1 } do
		for _, d in BELL_END do
			disk(d[1], d[2] or plateRole, s * (d[3] + d[4] / 2), d[4], d[5], d[6])
		end
	end
end

local function buildDressing(model: Model, o: CFrame)
	-- Court-line fragments: a corner, a dashed run and a piece of an arc.
	bar(model, o, "GymLine", -8, 11, 11, 0.5, 0, 0.14, "Line")
	bar(model, o, "GymLine", -13.25, 8, 6, 0.5, 90, 0.15, "Line")
	for i = 0, 3 do
		bar(model, o, "GymLine", 3 + i * 3.2, -12, 2, 0.5, 0, 0.14, "Dash")
	end
	for i = 0, 4 do
		local a = rad(8 + i * 18)
		bar(model, o, "GymLine", -14 + math.cos(a) * 12, -13 + math.sin(a) * 12, 3.9, 0.5, -(8 + i * 18 + 90), 0.12 + (i % 2) * 0.01, "Arc")
	end
	-- Spot marks.
	for _, p in { { 10, 9 }, { -3, -3 } } do
		drum(model, o, "GymLine", p[1], p[2], 2.6, -0.1, 0.13, "Spot")
		drum(model, o, "GymPaint", p[1], p[2], 1.6, -0.1, 0.16, "SpotInner")
	end
	-- Training cones (ART.cone, the one the lobby uses).
	for _, p in DRESS_CONES do
		ART.cone(model, o * CFrame.new(p[1], 0, p[2]), 1)
	end
	-- Dumbbells.
	for _, d in DRESS_BELLS do
		dumbbell(model, o * CFrame.new(d[1], 0, d[2]) * CFrame.Angles(0, rad(d[3]), 0), d[4])
	end
end

----------------------------------------------------------------------
-- Roof truss with pendant lamps (the bot arena's, scaled up for 120 studs)
----------------------------------------------------------------------
local TRUSS_HALF = 60
local CHORD_Y, TOP_Y = 50, 64 -- chord centre heights
local PANEL = 15
local POST_FOOT = 12 -- the lowest ridge-mass top; a post sinks into a taller one
local LAMP_X = { -45, -15, 15, 45 }

local function buildTruss(model: Model, o: CFrame)
	local function beam(role, x0, x1, y0, y1, z0, z1, name)
		return box(model, o, role, x0, x1, y0, y1, z0, z1, name, nil, false)
	end
	beam("GymTimber", -TRUSS_HALF, TRUSS_HALF, CHORD_Y - 1.1, CHORD_Y + 1.1, -1.1, 1.1, "BottomChord")
	beam("GymTimber", -TRUSS_HALF, TRUSS_HALF, TOP_Y - 1, TOP_Y + 1, -1, 1, "TopChord")
	-- The posts are not part of the span: the dress pass places its own count.
	for _, s in { -1, 1 } do
		local x = s * (TRUSS_HALF - 1)
		local name = if s < 0 then "Post_L" else "Post_R"
		beam("GymTimber", x - 1.3, x + 1.3, POST_FOOT, TOP_Y + 1.2, -1.3, 1.3, name)
		beam("GymTimberDark", x - 1.8, x + 1.8, TOP_Y + 1.2, TOP_Y + 2, -1.8, 1.8, name .. "_Cap")
	end
	for _, x in { -TRUSS_HALF + 0.7, -3 * PANEL, -2 * PANEL, -PANEL, 0, PANEL, 2 * PANEL, 3 * PANEL, TRUSS_HALF - 0.7 } do
		beam("GymTimber", x - 0.7, x + 0.7, CHORD_Y + 1.1, TOP_Y - 1, -0.7, 0.7, "Upright")
	end
	-- Diagonals mirror about the centre.
	local rise = TOP_Y - CHORD_Y
	for i = 0, 7 do
		local x = -TRUSS_HALF + PANEL * (i + 0.5)
		local dir = if i < 4 then -1 else 1
		local len = math.sqrt(PANEL ^ 2 + rise ^ 2) - 1.4
		ART.prim(model, {
			role = "GymTimberDark",
			name = "Diagonal",
			size = Vector3.new(len, 1.1, 1.1),
			cf = o * CFrame.new(x, (CHORD_Y + TOP_Y) / 2, 0) * CFrame.Angles(0, 0, dir * math.atan2(rise, PANEL)),
			shadow = false,
		})
	end
	for _, x in LAMP_X do
		drum(model, o, "GymTimberDark", x, 0, 0.5, 46.4, CHORD_Y - 1.1, "LampCord", nil, false)
		drum(model, o, "GymLampShade", x, 0, 4, 45.4, 46.6, "LampCollar", ART.shade("GymLampShade", -0.05), false)
		drum(model, o, "GymLampShade", x, 0, 8, 43.2, 45.4, "LampShade", nil, false)
		drum(model, o, "GymLamp", x, 0, 6.6, 42.6, 43.2, "LampGlow", nil, false)
	end
end

----------------------------------------------------------------------
-- Floodlight (rim crystal slot, 12 x 10 x 6)
----------------------------------------------------------------------
local function buildFloodlight(model: Model, o: CFrame)
	box(model, o, "GymSteel", -2.6, 2.6, 0, 0.9, -2.2, 2.2, "Base")
	box(model, o, "GymSteelLight", -1.3, 1.3, 0.9, 1.5, -1.3, 1.3, "Collar")
	drum(model, o, "GymSteel", 0, 0.6, 1.2, 1.5, 7.4, "Pole")
	for _, s in { -1, 1 } do
		ART.prim(model, {
			role = "GymSteel",
			name = "Brace",
			size = Vector3.new(0.45, 4.2, 0.45),
			cf = o * CFrame.new(s * 1.3, 2.6, 0.6) * CFrame.Angles(0, 0, rad(s * 34)),
		})
	end
	-- The head bank, tipped down toward the court.
	local head = o * CFrame.new(0, 7.6, -0.2) * CFrame.Angles(rad(-12), 0, 0)
	box(model, head, "GymSteel", -5.6, 5.6, -0.35, 0.35, 0.2, 0.9, "Yoke")
	for _, y in { -1, 1 } do
		for i = -1, 1 do
			local x = i * 3.8
			box(model, head, "GymSteelLight", x - 1.7, x + 1.7, y - 0.9, y + 0.9, -0.8, 0.4, "LampCase")
			ART.prim(model, {
				role = "Crystal",
				name = "Lens",
				size = Vector3.new(2.8, 1.3, 0.3),
				cf = head * CFrame.new(x, y, -0.9),
				transparency = 0.1,
				reflectance = 0.1,
			})
		end
	end
end

----------------------------------------------------------------------
-- Paper planes
----------------------------------------------------------------------
-- A dart folded from wedges: nose toward -Z, `len` long, each wing `span` wide,
-- flying at height `cy`.
local function buildPlane(len: number, span: number, cy: number)
	return function(model: Model, o: CFrame)
		local body = o * CFrame.new(0, cy, 0) * CFrame.Angles(rad(5), 0, rad(4))
		local thick = len * 0.018
		for _, s in { -1, 1 } do
			-- A wedge on its side is a flat triangle: nose, tail at the fold, wing tip.
			local function tri(role, w, l, z, lift, angle, name)
				ART.prim(model, {
					role = role,
					name = name,
					shape = "Wedge",
					size = Vector3.new(thick, w, l),
					cf = body * CFrame.Angles(0, 0, s * rad(angle)) * CFrame.new(s * w / 2, lift, z)
						* CFrame.Angles(0, 0, -s * math.pi / 2),
				})
			end
			tri("GymMatLight", span, len, 0, 0, 13, "Wing")
			tri("GymMat", span * 0.42, len * 0.82, len * 0.09, thick, 13, "Fold")
			-- Keel: a deep V under the fold, the deepest at the tail.
			local depth = len * 0.2
			ART.prim(model, {
				role = if s < 0 then "GymMat" else "GymMatDark",
				name = "Keel",
				shape = "Wedge",
				size = Vector3.new(thick, depth, len * 0.94),
				cf = body * CFrame.Angles(0, 0, s * rad(5)) * CFrame.new(0, -depth / 2, len * 0.03)
					* CFrame.Angles(0, 0, math.pi),
			})
			-- Folded-up wing tip, its foot along the wing's swept leading edge.
			local finH, finL = len * 0.09, len * 0.34
			local edge = Vector3.new(s * span, 0, len).Unit
			local mid = Vector3.new(s * span, 0, len / 2) - edge * (finL / 2)
			ART.prim(model, {
				role = "GymMatLight",
				name = "TipFold",
				shape = "Wedge",
				size = Vector3.new(thick, finH, finL),
				cf = body * CFrame.Angles(0, 0, s * rad(13)) * CFrame.new(mid + Vector3.new(-s * thick, finH / 2, 0))
					* CFrame.Angles(0, s * math.atan2(span, len), 0),
			})
		end
	end
end

----------------------------------------------------------------------
-- Layout
----------------------------------------------------------------------
ART.run("LevelArt: gym set pieces kit", function()
	local GAP = 9
	local cursor = row.xMin + 4
	local function place(name, w, greybox, refOffset, class, note, build, yaw)
		local x = cursor + w / 2
		cursor += w + GAP
		ART.asset({
			kit = KIT,
			name = name,
			at = Vector3.new(x, FLOOR, row.z),
			yaw = yaw,
			greybox = greybox,
			refOffset = refOffset,
			class = class,
			note = note,
			build = build,
		})
		task.wait()
	end

	place("Dais_Boss", 44, Vector3.new(44, 1, 44), Vector3.new(0, -0.5, 0), "Dais", "centre circle, radius 22", buildDais)
	place("Overlook_Shelf", 30, Vector3.new(30, 16, 22), nil, "Overlook", "spectators' gallery", buildOverlook)
	place("Cave_Outcrop", 40, Vector3.new(40, 18, 36), nil, "Cave", "equipment store", buildCave)
	place("Cave_Cladding", 12, Vector3.new(12, 10, 12), nil, "Cave", "cave cladding block", buildCladding)
	place("Pad_Entry", 12, Vector3.new(12, 1, 12), nil, "Pad", "go: ring and chevrons", buildPadEntry)
	place("Pad_Return", 14, Vector3.new(14, 1, 14), nil, "Pad", "leave: arrow out", buildPadReturn)
	place("Pad_Spawn", 8, Vector3.new(8, 1, 8), nil, "Pad", "neutral", buildPadSpawn)
	place("Dressing_Floor", 30, Vector3.new(30, 1, 30), Vector3.new(0, -0.5, 0), "Dressing", "lines, cones, dumbbells", buildDressing)
	place("Floodlight", 12, Vector3.new(12, 10, 6), nil, "Crystals", "rim floodlight, no light object", buildFloodlight)
	place("PaperPlane_A", 16, Vector3.new(16, 14, 16), Vector3.new(0, 14, 0), "Floating", "centre +14", buildPlane(15.4, 7, 14), 55)
	place("PaperPlane_B", 9, Vector3.new(9, 8, 9), Vector3.new(0, 10, 0), "Floating", "centre +10", buildPlane(8.6, 3.9, 10), -50)
	place("Roof_Truss", 122, Vector3.new(122, 54, 8), Vector3.new(0, 39, 0), "Roof", "one roof bay, 120 span", buildTruss)
end)

return ART.report(KIT)
