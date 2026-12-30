-- Gym POI kit: the five school landmarks that replace the rock POIs (clock tower,
-- goal frame, grandstand, trophy case, fallen school bell). Run:
--   return require(game.ServerStorage.LevelArtRun:Clone())("gym/kits/poi.luau")
--
-- Origin = the ground the piece stands on (wall top, court or its own islet),
-- front = local -Z. Every piece carries its own concrete base reaching at least
-- 14 studs below the origin, so it never needs ART.seatPoi's rock footings.
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())
local KIT = "Kit_GymPOI"
local row = ART.ROWS.GymPOI
local RAISE = 20 -- the bases hang this far under the origin on the showcase

local V3 = Vector3.new
local rad = math.rad

-- One art part in the asset's local space. rot is degrees (x, y, z).
-- axisUp / axisZ turn a Cylinder so its round faces point up, or forward.
local function put(model, origin, role, size, pos, opts)
	opts = opts or {}
	local r = opts.rot or Vector3.zero
	local cf = origin * CFrame.new(pos) * CFrame.Angles(rad(r.X), rad(r.Y), rad(r.Z))
	if opts.axisUp then
		cf *= CFrame.Angles(0, 0, rad(90))
	elseif opts.axisZ then
		cf *= CFrame.Angles(0, rad(90), 0)
	end
	return ART.prim(model, {
		role = role,
		size = size,
		cf = cf,
		shape = opts.shape,
		name = opts.name,
		color = opts.color,
		transparency = opts.transparency,
	})
end

-- A block given by its extents.
local function box(model, origin, role, x0, x1, y0, y1, z0, z1, name)
	return put(model, origin, role, V3(x1 - x0, y1 - y0, z1 - z0), V3((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), { name = name })
end

-- A block centred on x = z = 0.
local function tier(model, origin, role, w, d, y0, y1, name)
	return box(model, origin, role, -w / 2, w / 2, y0, y1, -d / 2, d / 2, name)
end

-- A round bar from a to b.
local function rod(model, origin, role, a, b, dia, name)
	local along = b - a
	local mid = (a + b) / 2
	local x = along.Unit
	local side = if math.abs(x.Y) > 0.99 then Vector3.zAxis else Vector3.yAxis
	local z = x:Cross(side).Unit
	return ART.prim(model, {
		role = role,
		name = name,
		shape = "Cylinder",
		size = V3(along.Magnitude, dia, dia),
		cf = origin * CFrame.fromMatrix(mid, x, z:Cross(x)),
	})
end

----------------------------------------------------------------------
-- Clock tower (18 x 40 x 18, floating base)
----------------------------------------------------------------------
local CLOCK_Y = 30
local DIAL_R = 3.7
local TICK_R = 3.0
local HOUR_ANGLE = 210 -- hands are nearly opposed, so they never read as V or L
local MINUTE_ANGLE = 48

-- `face` = CFrame at the wall face the dial sits on, -Z pointing out.
local function dial(model, face: CFrame, ticks: number)
	put(model, face, "GymTimber", V3(0.5, DIAL_R * 2 + 1, DIAL_R * 2 + 1), V3(0, 0, -0.15), { shape = "Cylinder", axisZ = true, name = "DialRim" })
	put(model, face, "GymLine", V3(0.3, DIAL_R * 2, DIAL_R * 2), V3(0, 0, -0.35), { shape = "Cylinder", axisZ = true, name = "Dial" })
	for i = 0, ticks - 1 do
		local a = 360 / ticks * i
		local quarter = a % 90 == 0
		local len = if quarter then 0.9 else 0.5
		local r = TICK_R + (0.9 - len) / 2
		put(model, face, "GymPaint", V3(if quarter then 0.35 else 0.22, len, 0.1), V3(-math.sin(rad(a)) * r, math.cos(rad(a)) * r, -0.53), { rot = V3(0, 0, a), name = "Tick" })
	end
	for _, hand in { { HOUR_ANGLE, 2.0, 0.45, -0.6 }, { MINUTE_ANGLE, 2.8, 0.28, -0.7 } } do
		local a, len, w, z = hand[1], hand[2], hand[3], hand[4]
		put(model, face, "GymPaint", V3(w, len, 0.12), V3(-math.sin(rad(a)) * len / 2, math.cos(rad(a)) * len / 2, z), { rot = V3(0, 0, a), name = "Hand" })
	end
	put(model, face, "GymSteel", V3(0.3, 0.7, 0.7), V3(0, 0, -0.75), { shape = "Cylinder", axisZ = true, name = "Hub" })
end

local function buildClock(model: Model, origin: CFrame)
	-- floating concrete base, tapering to 15 under the origin
	tier(model, origin, "GymConcrete", 17.6, 17.6, -3, 0, "Base")
	tier(model, origin, "GymConcreteDark", 14, 14, -7, -3, "Base_2")
	tier(model, origin, "GymConcrete", 10, 10, -11, -7, "Base_3")
	tier(model, origin, "GymConcreteDark", 5.5, 5.5, -15, -11, "Base_4")
	for _, z in { -4, 4 } do
		box(model, origin, "GymSteel", -8.6, 8.6, -4.2, -3, z - 0.6, z + 0.6, "Joist")
	end
	tier(model, origin, "GymTimber", 15, 15, 0, 0.7, "Step")
	-- shaft in the wall recipe
	tier(model, origin, "GymTimberDark", 10.7, 10.7, 0.7, 1.6, "Skirting")
	tier(model, origin, "GymWainscot", 10.3, 10.3, 1.6, 6.3, "Wainscot")
	tier(model, origin, "GymTimber", 10.8, 10.8, 6.3, 6.9, "Rail")
	tier(model, origin, "GymWall", 10, 10, 6.9, 24.6, "Shaft")
	tier(model, origin, "GymTimber", 10.8, 10.8, 15.2, 15.8, "Course")
	tier(model, origin, "GymTimber", 11, 11, 24.6, 25.4, "ShaftCap")
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			box(model, origin, "GymTimber", sx * 5 - 0.6, sx * 5 + 0.6, 0.7, 24.6, sz * 5 - 0.6, sz * 5 + 0.6, "CornerPost")
		end
	end
	-- a tall window on the front
	box(model, origin, "GymTimber", -1.6, 1.6, 17.4, 23, -5.25, -4.9, "WindowFrame")
	box(model, origin, "Crystal", -1.1, 1.1, 17.9, 22.5, -5.4, -5.2, "Glass")
	-- clock stage
	tier(model, origin, "GymWall", 11.6, 11.6, 25.4, 34.4, "ClockStage")
	tier(model, origin, "GymTimber", 13.4, 13.4, 34.4, 35.2, "Eave")
	local centre = origin * CFrame.new(0, CLOCK_Y - 0.1, 0)
	for _, f in { { 0, 12 }, { 90, 4 }, { -90, 4 } } do
		dial(model, centre * CFrame.Angles(0, rad(f[1]), 0) * CFrame.new(0, 0, -5.8), f[2])
	end
	-- pitched cap: cream gables, slate-blue slopes, timber barge boards and ridge
	local eave, rise, half = 35.2, 4.4, 6.2
	local slope = math.sqrt(rise * rise + half * half)
	local pitch = math.deg(math.atan2(rise, half))
	for _, sx in { -1, 1 } do
		ART.wedge(model, {
			role = "GymWall",
			name = "Gable",
			width = 11.6,
			height = rise,
			run = half,
			center = origin:PointToWorldSpace(V3(sx * half / 2, eave + rise / 2, 0)),
			highToward = origin:VectorToWorldSpace(V3(-sx, 0, 0)),
		})
		local mid = V3(sx * half / 2, eave + rise / 2 + 0.25, 0)
		put(model, origin, "GymVinyl", V3(slope + 0.6, 0.5, 13.4), mid, { rot = V3(0, 0, -sx * pitch), name = "Roof" })
		for _, z in { -6.75, 6.75 } do
			put(model, origin, "GymTimber", V3(slope + 0.8, 0.8, 0.4), mid + V3(0, -0.1, z), { rot = V3(0, 0, -sx * pitch), name = "Barge" })
		end
	end
	box(model, origin, "GymTimberDark", -0.45, 0.45, eave + rise, eave + rise + 0.8, -6.95, 6.95, "Ridge")

	ART.proxy(model, origin, V3(0, -5, 0), V3(16, 10, 16))
	ART.proxy(model, origin, V3(0, 12.7, 0), V3(11, 25.4, 11))
	ART.proxy(model, origin, V3(0, 32.5, 0), V3(12.6, 14.2, 12.6))
end

----------------------------------------------------------------------
-- Goal frame (18.6 x 14 x 8, stands on a wall top)
----------------------------------------------------------------------
-- Narrower than the arch it replaces: wider than this it either runs through the
-- roof post at truss z+110 or comes within 14 of Hold_Stones.
local GOAL_HALF = 9.3
local GOAL_POST_X = 8.6
local GOAL_BAR_Y = 13.2
local GOAL_FRONT_Z = -2.6
local GOAL_BACK_Z = 2.9
local GOAL_BACK_Y = 8.6
local NET = 0.2

local function buildGoal(model: Model, origin: CFrame)
	-- buried plinth (inside the wall's thickness) and its cap on the wall top
	box(model, origin, "GymConcreteDark", -GOAL_HALF + 0.1, GOAL_HALF - 0.1, -15, 0, -2.8, 3.3, "Plinth")
	box(model, origin, "GymConcrete", -GOAL_HALF, GOAL_HALF, 0, 0.9, -3.9, 3.3, "PlinthCap")
	local front, back = GOAL_FRONT_Z, GOAL_BACK_Z
	for _, sx in { -1, 1 } do
		local x = sx * GOAL_POST_X
		rod(model, origin, "GymSteelLight", V3(x, 0.9, front), V3(x, GOAL_BAR_Y, front), 1.3, "Post")
		put(model, origin, "GymSteel", V3(1, 1.9, 1.9), V3(x, 1.4, front), { shape = "Cylinder", axisUp = true, name = "Collar" })
		-- side of the net volume
		rod(model, origin, "GymSteelLight", V3(x, 0.9, back), V3(x, GOAL_BACK_Y, back), 0.6, "BackPost")
		rod(model, origin, "GymSteelLight", V3(x, GOAL_BAR_Y, front), V3(x, GOAL_BACK_Y, back), 0.5, "TopRail")
		rod(model, origin, "GymSteelLight", V3(x, 1.3, front), V3(x, 1.3, back), 0.5, "FootRail")
		rod(model, origin, "GymSteelLight", V3(x, 4.6, front), V3(x, 4.6, back), NET, "Net_Side")
		rod(model, origin, "GymSteelLight", V3(x, 8.4, front), V3(x, 8.4, back), NET, "Net_Side")
		rod(model, origin, "GymSteelLight", V3(x, 1.3, 0.2), V3(x, 10.9, 0.2), NET, "Net_Side")
	end
	rod(model, origin, "GymSteelLight", V3(-GOAL_HALF, GOAL_BAR_Y, front), V3(GOAL_HALF, GOAL_BAR_Y, front), 1.3, "Crossbar")
	rod(model, origin, "GymSteelLight", V3(-GOAL_POST_X, GOAL_BACK_Y, back), V3(GOAL_POST_X, GOAL_BACK_Y, back), 0.5, "BackBar")
	rod(model, origin, "GymSteelLight", V3(-GOAL_POST_X, 1.3, back), V3(GOAL_POST_X, 1.3, back), 0.5, "BackFoot")
	for i = 1, 7 do
		local x = -GOAL_POST_X + i * GOAL_POST_X / 4
		rod(model, origin, "GymSteelLight", V3(x, 1.3, back), V3(x, GOAL_BACK_Y, back), NET, "Net_Back")
		rod(model, origin, "GymSteelLight", V3(x, GOAL_BACK_Y, back), V3(x, GOAL_BAR_Y, front), NET, "Net_Top")
	end
	for _, y in { 3.7, 6.1 } do
		rod(model, origin, "GymSteelLight", V3(-GOAL_POST_X, y, back), V3(GOAL_POST_X, y, back), NET, "Net_Row")
	end

	ART.proxy(model, origin, V3(-GOAL_POST_X, 6.6, 0), V3(1.4, 13.2, 6))
	ART.proxy(model, origin, V3(GOAL_POST_X, 6.6, 0), V3(1.4, 13.2, 6))
	ART.proxy(model, origin, V3(0, GOAL_BAR_Y, front), V3(GOAL_HALF * 2, 1.3, 1.3))
end

----------------------------------------------------------------------
-- Grandstand (40 x 18 x 10)
----------------------------------------------------------------------
local TIERS = { -- front z, back z, deck top
	{ -4.6, -1.8, 1.4 },
	{ -1.8, 1.0, 3.8 },
	{ 1.0, 3.8, 6.2 },
}
local STAND_HALF = 18.6

local function buildStand(model: Model, origin: CFrame)
	-- the back half stands past the island's edge: a deck slab cantilevered from a
	-- root under the front half, carried by raking struts
	box(model, origin, "GymConcreteDark", -19.8, 19.8, -15, -2, -4.7, -0.6, "Plinth")
	box(model, origin, "GymConcreteDark", -20, 20, -2, -0.2, -4.9, 5, "Deck_Slab")
	box(model, origin, "GymConcrete", -20, 20, -0.2, 0.8, -5, 5, "PlinthCap")
	for _, x in { -16, 0, 16 } do
		local top, foot = V3(x, -2.2, 3.9), V3(x, -13, -1)
		local run = top - foot
		ART.prim(model, {
			role = "GymConcrete",
			name = "Strut",
			size = V3(1.8, 1.8, run.Magnitude),
			cf = origin * CFrame.lookAt((top + foot) / 2, top),
		})
		box(model, origin, "GymConcrete", x - 1.4, x + 1.4, -3, -2, 2.6, 4.9, "StrutHead")
		box(model, origin, "GymConcrete", x - 1.4, x + 1.4, -14.6, -12, -1.4, -0.2, "StrutFoot")
	end
	for i, t in TIERS do
		local z0, z1, top = t[1], t[2], t[3]
		box(model, origin, "GymWainscot", -STAND_HALF, STAND_HALF, 0.8, top, z0, z1, "Deck_" .. i)
		box(model, origin, "GymTimberDark", -STAND_HALF, STAND_HALF, top, top + 0.25, z0 - 0.15, z1, "Nosing_" .. i)
		for _, x in { -13.5, -4.5, 4.5, 13.5 } do
			box(model, origin, "GymSteel", x - 0.35, x + 0.35, top + 0.25, top + 1.5, z0 + 1.1, z0 + 2.2, "Bracket")
		end
		box(model, origin, "GymTimber", -STAND_HALF + 0.3, STAND_HALF - 0.3, top + 1.5, top + 2, z0 + 0.5, z0 + 1.55, "Seat_Front_" .. i)
		box(model, origin, "GymTimber", -STAND_HALF + 0.3, STAND_HALF - 0.3, top + 1.5, top + 2, z0 + 1.75, z0 + 2.8, "Seat_Back_" .. i)
		for _, sx in { -1, 1 } do
			box(model, origin, "GymWall", sx * 19 - 0.4, sx * 19 + 0.4, 0.8, top + 1, z0, z1, "End_" .. i)
		end
	end
	box(model, origin, "GymWall", -19.4, 19.4, 0.8, 10.4, 3.8, 4.4, "Back")
	box(model, origin, "GymTimber", -19.6, 19.6, 10.4, 11, 3.6, 4.6, "BackCap")
	-- slim canopy on four posts
	for _, sx in { -1, 1 } do
		rod(model, origin, "GymSteel", V3(sx * 18, 2, -3.6), V3(sx * 18, 16.3, -3.6), 0.7, "CanopyPost")
		rod(model, origin, "GymSteel", V3(sx * 18, 10.8, 4.1), V3(sx * 18, 17.1, 4.1), 0.7, "CanopyPost")
		rod(model, origin, "GymSteel", V3(sx * 18, 16.3, -4.6), V3(sx * 18, 17.3, 4.8), 0.5, "CanopyRafter")
	end
	local pitch = -math.deg(math.atan2(1, 9.4)) -- front low, back high
	for i, z in { -3.2, 0.1, 3.4 } do
		put(model, origin, if i == 2 then "GymTimberDark" else "GymTimber", V3(39.6, 0.35, 3.2), V3(0, 16.95 + z * 1 / 9.4, z), { rot = V3(pitch, 0, 0), name = "Canopy_" .. i })
	end
	box(model, origin, "GymVinyl", -19.8, 19.8, 15.5, 16.6, -5, -4.7, "Fascia")

	ART.proxy(model, origin, V3(0, -1, 0), V3(40, 3.6, 10))
	ART.proxy(model, origin, V3(0, 4.6, 0.8), V3(39, 7.6, 7.2))
	ART.proxy(model, origin, V3(0, 16.8, 0), V3(39.6, 1.6, 10))
end

----------------------------------------------------------------------
-- Trophy case (20 x 16 x 8, stands on a wall top)
----------------------------------------------------------------------
-- A two-handled cup standing on `y`; `s` scales it.
local function cup(model, origin, x: number, y: number, s: number)
	local function disc(dia, y0, y1, name)
		put(model, origin, "GymSteelLight", V3((y1 - y0) * s, dia * s, dia * s), V3(x, y + (y0 + y1) / 2 * s, -0.3), { shape = "Cylinder", axisUp = true, name = name })
	end
	disc(2.4, 0, 0.5, "CupFoot")
	disc(0.6, 0.5, 2, "CupStem")
	put(model, origin, "GymSteelLight", V3(2.6, 2.6, 2.6) * s, V3(x, y + 3 * s, -0.3), { shape = "Ball", name = "CupBelly" })
	disc(2.6, 3, 5, "CupBowl")
	disc(3, 5, 5.35, "CupLip")
	for _, sx in { -1, 1 } do
		box(model, origin, "GymSteelLight", x + (sx * 1.5 - 0.25) * s, x + (sx * 1.5 + 0.25) * s, y + 2.9 * s, y + 4.7 * s, -0.55, -0.05, "CupHandle")
	end
end

local function buildTrophy(model: Model, origin: CFrame)
	box(model, origin, "GymConcreteDark", -9.6, 9.6, -15, 0, -3.3, 3.3, "Plinth")
	box(model, origin, "GymTimberDark", -10, 10, 0, 0.8, -3.9, 3.9, "Foot")
	box(model, origin, "GymTimber", -9.6, 9.6, 0.8, 2.6, -3.6, 3.6, "Cabinet")
	box(model, origin, "GymPaint", -9, 9, 2.6, 13.8, 2.4, 3.2, "Back")
	for _, sx in { -1, 1 } do
		for _, z in { -3, 3 } do
			box(model, origin, "GymTimber", sx * 9 - 0.55, sx * 9 + 0.55, 2.6, 13.8, z - 0.55, z + 0.55, "CornerPost")
		end
		put(model, origin, "Crystal", V3(0.15, 11.2, 4.9), V3(sx * 9.1, 8.2, 0), { transparency = 0.6, name = "Glass_Side" })
		box(model, origin, "GymTimber", sx * 3 - 0.2, sx * 3 + 0.2, 2.6, 13.8, -3.35, -2.95, "Mullion")
	end
	for _, x in { -5.8, 0, 5.8 } do
		put(model, origin, "Crystal", V3(if x == 0 then 5.6 else 5.2, 11.2, 0.15), V3(x, 8.2, -3.1), { transparency = 0.65, name = "Glass_Front" })
	end
	box(model, origin, "GymTimber", -9.6, 9.6, 13.8, 15.2, -3.6, 3.6, "Header")
	box(model, origin, "GymTimberDark", -10, 10, 15.2, 16, -3.9, 3.9, "Cap")
	for _, p in { { -5.6, 1.2, 0.95 }, { 0, 2.4, 1.15 }, { 5.6, 1.2, 0.95 } } do
		box(model, origin, "GymWallLight", p[1] - 1.8, p[1] + 1.8, 2.6, 2.6 + p[2], -2, 1.4, "Stand")
		cup(model, origin, p[1], 2.6 + p[2], p[3])
	end

	ART.proxy(model, origin, V3(0, 8, 0), V3(20, 16, 7.6))
end

----------------------------------------------------------------------
-- School bell (22 x 20 x 24, fallen into its own concrete outcrop)
----------------------------------------------------------------------
-- Mouth toward the Spit walkway and the court, 30 degrees up (dress yaw 41).
local BELL_AXIS = V3(0.568, 0.5, -0.654).Unit -- crown toward mouth
local BELL_CENTER = V3(0, 5, 0)
local LIP_SEGMENTS = 16
local LIP_OUTER = 9
local LIP_INNER = 7.1

local function buildBell(model: Model, origin: CFrame)
	-- outcrop
	tier(model, origin, "GymConcrete", 22, 24, -4, 0, "Outcrop")
	tier(model, origin, "GymConcreteDark", 18, 19, -9, -4, "Outcrop_2")
	tier(model, origin, "GymConcrete", 13, 13, -14, -9, "Outcrop_3")
	tier(model, origin, "GymConcreteDark", 7, 7, -19, -14, "Outcrop_4")

	-- the bell's frame: local +X runs from the crown to the mouth
	local side = BELL_AXIS:Cross(Vector3.yAxis).Unit
	local bell = origin * CFrame.fromMatrix(BELL_CENTER, BELL_AXIS, side:Cross(BELL_AXIS))
	local function disc(role, dia, x0, x1, name, shift)
		put(model, bell, role, V3(x1 - x0, dia, dia), V3((x0 + x1) / 2, 0, 0), {
			shape = "Cylinder",
			name = name,
			color = if shift then ART.shade(role, shift) else nil,
		})
	end
	-- rounded crown, waist, then three rings stepping out to the lip
	put(model, bell, "GymSteel", V3(8.6, 8.6, 8.6), V3(-5.2, 0, 0), { shape = "Ball", name = "Crown" })
	disc("GymSteel", 9.6, -5.4, -3.6, "Shoulder", 0.05)
	disc("GymSteel", 10.4, -3.6, 1, "Waist")
	disc("GymSteelLight", 10.9, -2.8, -2.2, "Band")
	disc("GymSteel", 12.2, 1, 3, "Flare_1", 0.05)
	disc("GymSteel", 14, 3, 4.8, "Flare_2")
	disc("GymSteel", 16, 4.8, 6.6, "Flare_3", 0.05)
	-- the lip is a real ring, so the mouth inside it is recessed
	local mid = (LIP_OUTER + LIP_INNER) / 2
	local chord = 2 * LIP_OUTER * math.tan(math.pi / LIP_SEGMENTS)
	for i = 1, LIP_SEGMENTS do
		local a = 360 / LIP_SEGMENTS * i
		put(model, bell, "GymSteelLight", V3(2.2, LIP_OUTER - LIP_INNER, chord), V3(7.6, math.cos(rad(a)) * mid, math.sin(rad(a)) * mid), { rot = V3(a, 0, 0), name = "Lip" })
	end
	disc("GymSteel", LIP_INNER * 2 + 0.3, 6.5, 6.8, "Mouth", -0.06)
	rod(model, bell, "GymSteel", V3(6.6, 0, 0), V3(9, -3.8, 0), 1, "ClapperRod")
	put(model, bell, "GymSteelLight", V3(3.6, 3.6, 3.6), V3(9.4, -4.5, 0), { shape = "Ball", name = "Clapper" })
	-- timber yoke across the crown, set high so the ground never hides it
	box(model, bell, "GymTimber", -10.4, -8.2, -0.8, 2.8, -8, 8, "Yoke")
	for _, z in { -2.8, 2.8 } do
		box(model, bell, "GymSteelLight", -10.7, -7.4, -1.1, 3.1, z - 0.5, z + 0.5, "Strap")
	end
	for _, z in { -8.4, 8.4 } do
		put(model, bell, "GymSteel", V3(1.6, 1.6, 1), V3(-9.3, 1, z), { shape = "Cylinder", axisZ = true, name = "Pin" })
	end
	-- concrete lifted round the sunk crown and wedged under the mouth
	for _, s in {
		{ V3(-7.8, 0.5, 5.8), V3(4.6, 1.6, 6), V3(0, -30, 16) },
		{ V3(5.6, 0.4, -3.6), V3(5, 2, 4.4), V3(0, 33, -10) },
		{ V3(-3.4, 0.4, 8.6), V3(6.4, 1.4, 4), V3(-16, -10, 0) },
		{ V3(-8.6, 0.3, -5.4), V3(4.4, 1.2, 4), V3(14, 20, 10) },
	} do
		put(model, origin, "GymConcrete", s[2], s[1], { rot = s[3], name = "Slab" })
	end

	ART.proxy(model, origin, V3(0, -2, 0), V3(22, 4, 24))
	ART.proxy(model, origin, V3(0, 7, 0), V3(15, 14, 15))
end

----------------------------------------------------------------------
-- Layout and run
----------------------------------------------------------------------
ART.run("LevelArt: gym POI kit", function()
	ART.folder(KIT):ClearAllChildren()
	for _, s in ART.folder("_Signs"):GetChildren() do
		if s.Name:match("^" .. KIT .. "%.") then
			s:Destroy()
		end
	end
	for _, d in {
		{ "POI_ClockTower", 200, V3(18, 40, 18), "outside", "school clock tower on a floating base", buildClock },
		{ "POI_GoalFrame", 240, V3(18.6, 14, 8), "rim", "giant goal on a wall top", buildGoal },
		{ "POI_Grandstand", 290, V3(40, 18, 10), "rim", "spectators' stand", buildStand },
		{ "POI_TrophyCase", 340, V3(20, 16, 8), "rim", "glazed cabinet, three cups", buildTrophy },
		{ "POI_SchoolBell", 385, V3(22, 20, 24), "outside", "fallen cast bell", buildBell },
	} do
		assert(d[2] >= row.xMin and d[2] <= row.xMax, "off the strip")
		ART.poi({
			kit = KIT,
			name = d[1],
			at = V3(d[2], ART.FLOOR_Y + RAISE, row.z),
			footprint = d[3],
			placement = d[4],
			note = d[5],
			build = d[6],
		})
		task.wait()
	end
end)
return ART.report(KIT)
