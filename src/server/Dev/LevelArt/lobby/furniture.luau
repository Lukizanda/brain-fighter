-- Lobby_Furniture: the free-standing pieces of the entrance hall west of x -584
-- (lobby/README.md): the front-entrance foyer, the kit along the
-- north and south walls and the practice bays' corner cones. Run:
--   return require(game.ServerStorage.LevelArtRun:Clone())("lobby/furniture.luau")
--
-- Each piece is one Model with its origin on the floor, front = local -Z. A
-- piece a player can bump into carries one invisible Collide_ box.
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local PASS = "Lobby_Furniture"
-- The shell lays its boards 0.15 over the floor part: pieces stand on the boards.
local BOARD_TOP = 0.15
local FLOOR = ART.LOBBY_FLOOR_Y + BOARD_TOP

local V3 = Vector3.new
local rad = math.rad

-- Yaw that turns a piece's front (local -Z) toward a side of the hall.
local FACE_SOUTH = 0
local FACE_NORTH = 180
local FACE_EAST = -90

local BALL_DIA = 2.2

----------------------------------------------------------------------
-- Helpers. All coordinates are in the piece's local space.
----------------------------------------------------------------------
local function box(model, o: CFrame, role: string, x0, x1, y0, y1, z0, z1, name: string?, color: Color3?)
	return ART.prim(model, {
		role = role,
		name = name,
		size = V3(x1 - x0, y1 - y0, z1 - z0),
		cf = o * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		color = color,
	})
end

-- Upright cylinder from y0 to y1.
local function drum(model, o: CFrame, role: string, x, z, dia, y0, y1, name: string?, color: Color3?)
	return ART.prim(model, {
		role = role,
		name = name,
		shape = "Cylinder",
		size = V3(y1 - y0, dia, dia),
		cf = o * CFrame.new(x, (y0 + y1) / 2, z) * CFrame.Angles(0, 0, math.pi / 2),
		color = color,
	})
end

-- A round bar from a to b.
local function rod(model, o: CFrame, role: string, a: Vector3, b: Vector3, dia: number, name: string?, color: Color3?)
	local along = b - a
	local x = along.Unit
	local side = if math.abs(x.Y) > 0.99 then Vector3.zAxis else Vector3.yAxis
	local z = x:Cross(side).Unit
	return ART.prim(model, {
		role = role,
		name = name,
		shape = "Cylinder",
		size = V3(along.Magnitude, dia, dia),
		cf = o * CFrame.fromMatrix((a + b) / 2, x, z:Cross(x)),
		color = color,
	})
end

local function ball(model, o: CFrame, role: string, x, y, z, dia, name: string?, color: Color3?)
	return ART.prim(model, {
		role = role,
		name = name,
		shape = "Ball",
		size = V3(dia, dia, dia),
		cf = o * CFrame.new(x, y, z),
		color = color,
	})
end

local function collider(model, o: CFrame, x0, x1, y0, y1, z0, z1)
	ART.lobbyCollide(
		model,
		model.Name,
		o * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		V3(x1 - x0, y1 - y0, z1 - z0)
	)
end

local function piece(folder: Instance, name: string, x: number, z: number, yaw: number, build)
	local model = Instance.new("Model")
	model.Name = name
	build(model, CFrame.new(x, FLOOR, z) * CFrame.Angles(0, rad(yaw), 0))
	model.Parent = folder
end

----------------------------------------------------------------------
-- Entrance
----------------------------------------------------------------------
-- Nested borders: a doormat, not a sign.
local function welcomeMat(model, o: CFrame)
	box(model, o, "GymTimberDark", -5.5, 5.5, -0.05, 0.05, -7, 7, "Edge")
	box(model, o, "GymVinyl", -4.8, 4.8, 0, 0.1, -6.3, 6.3, "Pile")
	box(model, o, "GymPaint", -3.6, 3.6, 0.05, 0.15, -5.1, 5.1, "Border")
end

----------------------------------------------------------------------
-- Foyer
----------------------------------------------------------------------
-- A two-handled cup standing on y.
local function cup(model, o: CFrame, x, y, s)
	drum(model, o, "GymSteelLight", x, 0, 1.3 * s, y, y + 0.3 * s, "CupFoot")
	drum(model, o, "GymSteelLight", x, 0, 0.4 * s, y + 0.3 * s, y + 1.1 * s, "CupStem")
	drum(model, o, "GymSteelLight", x, 0, 1.5 * s, y + 1.1 * s, y + 2.1 * s, "CupBowl")
	drum(model, o, "GymSteelLight", x, 0, 1.75 * s, y + 2.1 * s, y + 2.35 * s, "CupLip")
	for _, side in { -1, 1 } do
		local a, b = x + side * 0.6 * s, x + side * 1.1 * s
		box(model, o, "GymSteelLight", math.min(a, b), math.max(a, b), y + 1.35 * s, y + 1.9 * s, -0.15, 0.15, "CupHandle")
	end
end

local function trophyCabinet(model, o: CFrame)
	box(model, o, "GymTimberDark", -7.2, 7.2, 0, 0.6, -1.9, 1.9, "Foot")
	box(model, o, "GymTimber", -7, 7, 0.6, 2.8, -1.7, 1.7, "Base")
	for _, x in { -4.6, 0, 4.6 } do
		box(model, o, "GymTimberDark", x - 2.05, x + 2.05, 0.95, 2.45, -1.82, -1.65, "Door")
		ball(model, o, "GymSteelLight", x + 1.5, 1.75, -1.95, 0.35, "Knob")
	end
	box(model, o, "GymPaint", -6.6, 6.6, 2.75, 8.85, 1.0, 1.55, "Back")
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			box(model, o, "GymTimber", sx * 6.6 - 0.35, sx * 6.6 + 0.35, 2.8, 8.8, sz * 1.25 - 0.35, sz * 1.25 + 0.35, "Post")
		end
		box(model, o, "Crystal", sx * 6.6 - 0.07, sx * 6.6 + 0.07, 2.8, 8.8, -0.9, 0.9, "GlassSide").Transparency = 0.65
		box(model, o, "GymTimber", sx * 2.2 - 0.18, sx * 2.2 + 0.18, 2.8, 8.8, -1.55, -1.25, "Mullion")
	end
	for _, span in { { -6.25, -2.38 }, { -2.02, 2.02 }, { 2.38, 6.25 } } do
		box(model, o, "Crystal", span[1], span[2], 2.8, 8.8, -1.45, -1.33, "Glass").Transparency = 0.75
	end
	box(model, o, "GymTimberDark", -6.25, 6.25, 5.65, 5.95, -1.2, 1.0, "Shelf")
	box(model, o, "GymTimber", -7, 7, 8.8, 9.3, -1.7, 1.7, "Header")
	box(model, o, "GymTimberDark", -7.25, 7.25, 9.3, 9.8, -1.92, 1.92, "Cap")
	cup(model, o, -4.3, 2.8, 0.85)
	cup(model, o, 0, 2.8, 1.1)
	cup(model, o, 4.3, 2.8, 0.85)
	cup(model, o, -3.4, 5.95, 0.9)
	ball(model, o, "GymVinyl", 0.6, 6.85, 0, 1.8, "PrizeBall")
	cup(model, o, 4.1, 5.95, 0.75)
	collider(model, o, -7.2, 7.2, 0, 9.8, -1.95, 1.9)
end

local function noticeboard(model, o: CFrame)
	-- easel: two front legs under the frame, one raking back
	for _, sx in { -1, 1 } do
		rod(model, o, "GymTimberDark", V3(sx * 3.9, 0, -0.5), V3(sx * 2.6, 8.6, 0.35), 0.5, "Leg")
	end
	rod(model, o, "GymTimberDark", V3(0, 0, 3), V3(0, 8, 0.7), 0.45, "BackLeg")
	box(model, o, "GymTimber", -3.6, 3.6, 2.3, 7.9, -0.55, -0.2, "Frame")
	box(model, o, "GymVinyl", -3.15, 3.15, 2.75, 7.45, -0.66, -0.5, "Cork")
	box(model, o, "GymTimber", -3.8, 3.8, 1.95, 2.35, -1.1, -0.15, "Ledge")
	-- blank sheets, pinned a little askew
	for i, s in { { -1.7, 5.8, 2.0, 2.4, 4 }, { 0.8, 5.5, 1.9, 2.6, -3 }, { -0.9, 3.7, 2.2, 1.3, -6 }, { 1.9, 3.9, 1.5, 1.6, 7 } } do
		local sheet = o * CFrame.new(s[1], s[2], -0.66 - i * 0.03) * CFrame.Angles(0, 0, rad(s[5]))
		box(model, sheet, if i == 3 then "GymDoor" else "GymLine", -s[3] / 2, s[3] / 2, -s[4] / 2, s[4] / 2, -0.06, 0.02, "Sheet")
		ball(model, sheet, "GymPaint", 0, s[4] / 2 - 0.25, -0.08, 0.26, "Pin")
	end
	collider(model, o, -3.9, 3.9, 0, 8.4, -1.1, 3)
end

-- A plank bench `len` long, seat at 2.4.
local function benchParts(model, o: CFrame, len: number)
	local h = len / 2
	box(model, o, "GymTimber", -h, h, 1.95, 2.4, -1.15, -0.08, "Plank")
	box(model, o, "GymTimber", -h, h, 1.95, 2.4, 0.08, 1.15, "Plank", ART.shade("GymTimber", -0.03))
	for _, sx in { -1, 1 } do
		local x = sx * (h - 1.1)
		box(model, o, "GymSteel", x - 0.25, x + 0.25, 0.3, 1.95, -0.85, 0.85, "Leg")
		box(model, o, "GymSteel", x - 0.4, x + 0.4, 0, 0.3, -1.1, 1.1, "Foot")
	end
	box(model, o, "GymTimberDark", -h + 1.35, h - 1.35, 0.7, 1.05, -0.2, 0.2, "Stretcher")
end

local function cubbies(model, o: CFrame)
	box(model, o, "GymTimberDark", -8.9, 8.9, 0, 0.45, -1.3, 1.45, "Plinth")
	box(model, o, "GymTimber", -9.2, 9.2, 0.45, 0.85, -1.55, 1.5, "Floor")
	box(model, o, "GymTimber", -9.2, 9.2, 3.5, 3.95, -1.55, 1.5, "Top")
	box(model, o, "GymPaint", -9, 9, 0.85, 3.5, 1.05, 1.4, "CubbyBack")
	for _, x in { -8.9, -4.45, 0, 4.45, 8.9 } do
		box(model, o, "GymTimber", x - 0.22, x + 0.22, 0.85, 3.5, -1.45, 1.05, "Divider")
	end
	box(model, o, "GymWainscot", -9, 9, 3.9, 9.05, 0.85, 1.45, "Panel")
	for _, x in { -8.9, 8.9 } do
		box(model, o, "GymTimber", x - 0.3, x + 0.3, 3.95, 9, 0.65, 1.55, "PanelPost")
	end
	box(model, o, "GymTimber", -9.3, 9.3, 9, 9.55, 0.1, 1.65, "Shelf")
	box(model, o, "GymTimberDark", -8.6, 8.6, 7.4, 8.1, 0.55, 0.85, "HookRail")
	for _, x in { -7.2, -4.8, -2.4, 0, 2.4, 4.8, 7.2 } do
		rod(model, o, "GymSteelLight", V3(x, 7.7, 0.6), V3(x, 7.9, -0.15), 0.3, "Peg")
	end
	-- coats on some pegs: a body, two sleeves and a hood
	for _, c in { { -7.2, "GymVinyl" }, { -4.8, "GymPaint" }, { 0, "GymWainscot" }, { 4.8, "GymVinylLight" } } do
		local x, role = c[1], c[2]
		box(model, o, role, x - 0.75, x + 0.75, 4.55, 7.35, -0.25, 0.45, "Coat")
		for _, sx in { -1, 1 } do
			box(model, o, role, x + sx * 0.9 - 0.25, x + sx * 0.9 + 0.25, 4.8, 7.05, -0.15, 0.35, "Sleeve", ART.shade(role, -0.04))
		end
		ball(model, o, role, x, 7.3, 0.1, 1.1, "Hood", ART.shade(role, 0.03))
	end
	-- bags and shoes in three of the four cubbies
	box(model, o, "GymVinyl", -8, -5.3, 0.85, 2.7, -1.15, 0.8, "Bag")
	box(model, o, "GymPaint", -7.3, -6, 2.7, 3, -0.45, 0.1, "BagHandle")
	box(model, o, "GymWainscot", -3.3, -1.2, 0.85, 3, -0.95, 0.75, "Bag")
	box(model, o, "GymVinylLight", -3.05, -1.45, 1.1, 2.1, -1.15, -0.9, "BagPocket")
	for _, x in { 1.5, 2.9 } do
		box(model, o, "GymPaint", x - 0.45, x + 0.45, 0.85, 1.45, -1.2, 0.5, "Shoe")
		box(model, o, "GymLine", x - 0.5, x + 0.5, 0.82, 1.05, -1.3, 0.6, "Sole")
	end
	collider(model, o, -9.3, 9.3, 0, 9.55, -1.55, 1.65)
end

-- A potted plant: broad leaves on short stalks, each a flat diamond made of
-- four wedges. Leaf rows are { yaw, lean from upright, stalk foot height, blade
-- length, blade width, role, shade }.
local LEAVES = {
	{ 0, 46, 3.3, 3.1, 2, "GymWainscot", -0.05 },
	{ 51, 40, 3.7, 3, 1.9, "GymLampShade", 0 },
	{ 103, 50, 3.2, 3.1, 2, "GymWainscot", 0 },
	{ 154, 42, 3.6, 3, 1.9, "GymLampShade", -0.04 },
	{ 206, 48, 3.3, 3.1, 2, "GymWainscot", -0.02 },
	{ 257, 39, 3.8, 2.9, 1.9, "GymLampShade", 0.02 },
	{ 309, 49, 3.4, 3, 2, "GymWainscot", -0.04 },
	{ 25, 20, 4.3, 3.1, 1.8, "GymWainscot", 0.04 },
	{ 115, 24, 4.1, 3, 1.8, "GymLampShade", 0.04 },
	{ 205, 18, 4.5, 3, 1.7, "GymWainscot", 0.02 },
	{ 295, 23, 4.2, 3, 1.8, "GymLampShade", 0.02 },
	{ 90, 3, 4.9, 2.8, 1.5, "GymWainscot", 0.06 },
}
local LEAF_THICK = 0.1
local LEAF_WIDEST = 0.4 -- along the blade from its foot
local STALK_DIA = 0.3
local SOIL_TOP = 3.05

local function leaf(model, o: CFrame, l, turn: number, shift: number)
	local yaw, lean = rad(l[1] + turn), rad(l[2])
	local flat = V3(math.cos(yaw), 0, math.sin(yaw))
	local along = flat * math.sin(lean) + Vector3.yAxis * math.cos(lean)
	local side = V3(-flat.Z, 0, flat.X)
	local foot = flat * 0.35 + V3(0, l[3], 0)
	local length, half, role = l[4], l[5] / 2, l[6]
	local color = ART.shade(role, math.clamp(l[7] + shift, -0.06, 0.06))
	rod(model, o, role, V3(0, SOIL_TOP - 0.2, 0), foot + along * 0.2, STALK_DIA, "Stalk", color)
	local widest = foot + along * (length * LEAF_WIDEST)
	local corner = o:PointToWorldSpace(widest)
	for _, endPoint in { foot, foot + along * length } do
		local toEnd = o:VectorToWorldSpace(endPoint - widest)
		for _, s in { -1, 1 } do
			ART.tri(model, role, corner, toEnd, o:VectorToWorldSpace(side * (s * half)), LEAF_THICK, "Leaf", color)
		end
	end
end

local function plant(leafShift: number, turn: number)
	return function(model, o: CFrame)
		drum(model, o, "GymTimberDark", 0, 0, 2.4, 0, 0.5, "PotFoot")
		drum(model, o, "GymDoorDark", 0, 0, 2.9, 0.5, 2.4, "Pot")
		drum(model, o, "GymDoor", 0, 0, 3.3, 2.4, 2.9, "PotRim")
		drum(model, o, "GymTimberDark", 0, 0, 2.6, 2.6, SOIL_TOP, "Soil")
		for _, l in LEAVES do
			leaf(model, o, l, turn, leafShift)
		end
		collider(model, o, -1.65, 1.65, 0, 8, -1.65, 1.65)
	end
end

local function reception(model, o: CFrame)
	box(model, o, "GymTimberDark", -6.15, 6.15, 0, 0.6, -1.65, 1.35, "Skirting")
	box(model, o, "GymWainscot", -5.9, 5.9, 0.55, 3.55, -1.45, -0.85, "Front")
	for _, x in { -5.9, -2, 2, 5.9 } do
		box(model, o, "GymTimber", x - 0.3, x + 0.3, 0.6, 3.5, -1.62, -0.8, "Rib")
	end
	for _, x in { -5.7, 5.7 } do
		box(model, o, "GymTimber", x - 0.3, x + 0.3, 0.6, 3.5, -0.8, 1.2, "EndPanel")
	end
	box(model, o, "GymTimber", -6.4, 6.4, 3.5, 4, -1.9, 1.5, "Top")
	-- a call bell, two stacks of blank slips, a cash tin
	drum(model, o, "GymSteel", -3.8, -0.6, 1.2, 4, 4.2, "BellBase")
	ball(model, o, "GymSteelLight", -3.8, 4.25, -0.6, 0.9, "Bell")
	drum(model, o, "GymSteel", -3.8, -0.6, 0.25, 4.65, 4.9, "BellButton")
	box(model, o, "GymLine", -1.4, 0.1, 4, 4.55, -0.9, 0.3, "Slips")
	box(model, o, "GymDoor", 0.5, 1.9, 4, 4.3, -0.6, 0.6, "Slips")
	box(model, o, "GymPaint", 3, 5, 4, 5, -0.7, 0.7, "Tin")
	box(model, o, "GymSteelLight", 3.6, 4.4, 5, 5.2, -0.2, 0.2, "TinHandle")
	collider(model, o, -6.4, 6.4, 0, 4, -1.9, 1.5)
end

local function chair(model, o: CFrame)
	for _, sx in { -1, 1 } do
		box(model, o, "GymSteel", sx * 0.85 - 0.18, sx * 0.85 + 0.18, 0, 2, -1, -0.64, "Leg")
		box(model, o, "GymSteel", sx * 0.85 - 0.18, sx * 0.85 + 0.18, 0, 5, 0.66, 1.02, "BackLeg")
	end
	box(model, o, "GymTimber", -1.2, 1.2, 2, 2.4, -1.15, 1.08, "Seat")
	box(model, o, "GymTimber", -1.15, 1.15, 3.5, 4.8, 0.55, 0.95, "Backrest")
	collider(model, o, -1.2, 1.2, 0, 5, -1.15, 1.08)
end

local function bench(len: number, extras: ((any, CFrame) -> ())?)
	return function(model, o: CFrame)
		benchParts(model, o, len)
		if extras then
			extras(model, o)
		end
		collider(model, o, -len / 2, len / 2, 0, 2.4, -1.15, 1.15)
	end
end

----------------------------------------------------------------------
-- Along the walls
----------------------------------------------------------------------
local LOCKERS = 6
local LOCKER_W = 3

local function lockers(model, o: CFrame)
	local half = LOCKERS * LOCKER_W / 2
	box(model, o, "GymSteel", -half + 0.1, half - 0.1, 0, 0.6, -1.2, 1.35, "Plinth")
	for i = 1, LOCKERS do
		local x = -half + (i - 0.5) * LOCKER_W
		local role = if i % 2 == 0 then "GymVinyl" else "GymVinylLight"
		box(model, o, role, x - 1.45, x + 1.45, 0.6, 8.9, -1.3, 1.4, "Locker")
		box(model, o, role, x - 1.2, x + 1.2, 0.95, 8.55, -1.45, -1.25, "Door", ART.shade(role, 0.035))
		for _, y in { 7.6, 7 } do
			box(model, o, "GymSteel", x - 0.7, x + 0.7, y, y + 0.25, -1.52, -1.4, "Vent")
		end
		box(model, o, "GymSteelLight", x + 0.6, x + 0.9, 4, 5.1, -1.68, -1.4, "Handle")
	end
	box(model, o, "GymSteel", -half - 0.2, half + 0.2, 8.9, 9.4, -1.55, 1.55, "Cap")
	collider(model, o, -half - 0.2, half + 0.2, 0, 9.4, -1.6, 1.55)
end

local function cooler(model, o: CFrame)
	box(model, o, "GymSteel", -1.35, 1.35, 0, 0.35, -1.25, 1.25, "Foot")
	box(model, o, "GymDoor", -1.25, 1.25, 0.35, 4.2, -1.15, 1.15, "Cabinet")
	box(model, o, "GymPaint", -0.9, 0.9, 2.3, 3.7, -1.25, -1.1, "Niche")
	box(model, o, "GymSteelLight", -0.8, 0.8, 2.2, 2.45, -1.6, -1.15, "Tray")
	for _, x in { -0.4, 0.4 } do
		box(model, o, "GymSteelLight", x - 0.18, x + 0.18, 3.15, 3.5, -1.5, -1.2, "Tap")
	end
	drum(model, o, "GymDoorDark", 0, 0, 1.6, 4.2, 4.7, "Collar")
	drum(model, o, "Crystal", 0, 0, 2.3, 4.7, 7.4, "Bottle").Transparency = 0.35
	drum(model, o, "Crystal", 0, 0, 1.7, 7.4, 7.8, "BottleTop").Transparency = 0.35
	collider(model, o, -1.35, 1.35, 0, 7.8, -1.6, 1.25)
end

local function towelAndBottle(model, o: CFrame)
	box(model, o, "GymWainscot", -4.6, -2.4, 2.4, 2.8, -0.9, 0.9, "Towel")
	box(model, o, "GymLine", -4.4, -2.6, 2.8, 3.05, -0.75, 0.75, "Towel")
	drum(model, o, "GymVinyl", 3.4, 0.3, 0.8, 2.4, 3.9, "Bottle")
	drum(model, o, "GymPaint", 3.4, 0.3, 0.45, 3.9, 4.3, "BottleCap")
end

local function duffel(model, o: CFrame)
	rod(model, o, "GymVinyl", V3(-1.9, 1, 0), V3(1.9, 1, 0), 2, "Bag")
	for _, sx in { -1, 1 } do
		rod(model, o, "GymPaint", V3(sx * 1.85, 1, 0), V3(sx * 2.15, 1, 0), 1.7, "End")
	end
	box(model, o, "GymPaint", -0.8, 0.8, 1.9, 2.3, -0.2, 0.2, "Handle")
	collider(model, o, -2.15, 2.15, 0, 2.3, -1, 1)
end

local function ballRack(model, o: CFrame)
	for _, x in { -5.6, 5.6 } do
		for _, z in { -1.2, 1.2 } do
			box(model, o, "GymSteel", x - 0.22, x + 0.22, 0, 6.4, z - 0.22, z + 0.22, "Post")
		end
		box(model, o, "GymSteelLight", x - 0.3, x + 0.3, 6.4, 6.75, -1.5, 1.5, "EndRail")
	end
	for _, y in { 1.2, 4.2 } do
		box(model, o, "GymSteel", -5.7, 5.7, y, y + 0.3, -1.3, 1.3, "Shelf")
		box(model, o, "GymSteelLight", -5.38, 5.38, y + 0.55, y + 0.85, -1.38, -1.12, "Lip")
	end
	local roles = { "GymVinyl", "GymWainscot", "GymWallLight", "GymVinylLight" }
	for row, y in { 1.5, 4.5 } do
		for i = 0, 3 do
			if not (row == 2 and i == 2) then -- one out on loan
				ball(model, o, roles[(i + row) % 4 + 1], -3.9 + i * 2.55, y + BALL_DIA / 2, 0, BALL_DIA, "Ball")
			end
		end
	end
	collider(model, o, -5.9, 5.9, 0, 6.75, -1.5, 1.5)
end

local function vaultingBox(model, o: CFrame)
	for i = 0, 3 do
		local w, d = 4.6 - i * 0.4, 2.2 - i * 0.18
		local y = i * 1.25
		box(model, o, "GymTimber", -w, w, y, y + 1.05, -d, d, "Tier", ART.shade("GymTimber", if i % 2 == 0 then 0.04 else -0.02))
		box(model, o, "GymTimberDark", -w + 0.3, w - 0.3, y + 1.05, y + 1.25, -d + 0.3, d - 0.3, "Gap")
	end
	box(model, o, "GymVinyl", -3.3, 3.3, 5, 6.1, -1.65, 1.65, "Pad")
	collider(model, o, -4.6, 4.6, 0, 6.1, -2.2, 2.2)
end

local function springboard(model, o: CFrame)
	box(model, o, "GymSteel", -2.2, 2.2, 0, 0.25, -1.4, 1.4, "Base")
	rod(model, o, "GymSteelLight", V3(-1.9, 0.6, 0.1), V3(1.9, 0.6, 0.1), 0.8, "Spring")
	local deck = o * CFrame.new(0, 0.85, 0) * CFrame.Angles(rad(-13), 0, 0)
	box(model, deck, "GymTimber", -2.4, 2.4, -0.15, 0.2, -1.6, 1.6, "Deck")
	box(model, deck, "GymPaint", -2.0, 2.0, 0.1, 0.27, -0.2, 1.35, "Grip")
	collider(model, o, -2.4, 2.4, 0, 1.2, -1.6, 1.6)
end

-- A hanging loop of rope: chords round a circle in the local XY plane.
local COIL_SIDES = 10
local COIL_DIA, COIL_SAG = 0.6, 1.15 -- the hanging coils' rope, and how far they stretch down

local function coil(model, o: CFrame, x, y, z, radius, role, shift, dia: number?, sag: number?, sides: number?)
	local color = ART.shade(role, shift)
	local n, thick, stretch = sides or COIL_SIDES, dia or COIL_DIA, sag or COIL_SAG
	for i = 0, n - 1 do
		local a, b = rad(360 / n * i), rad(360 / n * (i + 1))
		local p = V3(x + math.cos(a) * radius, y + math.sin(a) * radius * stretch, z)
		local q = V3(x + math.cos(b) * radius, y + math.sin(b) * radius * stretch, z)
		local over = (q - p).Unit * (thick / 4)
		rod(model, o, role, p - over, q + over, thick, "Rope", color)
	end
end

local function ropeStand(model, o: CFrame)
	for _, sx in { -1, 1 } do
		box(model, o, "GymTimberDark", sx * 3.4 - 0.3, sx * 3.4 + 0.3, 0.35, 7.6, -0.3, 0.3, "Post")
		box(model, o, "GymTimberDark", sx * 3.4 - 0.45, sx * 3.4 + 0.45, 0, 0.35, -1.4, 1.4, "Foot")
	end
	box(model, o, "GymTimber", -3.9, 3.9, 6.5, 7.2, -0.45, 0.4, "Rail")
	for _, x in { -1.8, 1.8 } do
		rod(model, o, "GymSteelLight", V3(x, 6.85, -0.4), V3(x, 7, -1.2), 0.35, "Peg")
	end
	coil(model, o, -1.8, 5.1, -0.85, 1.4, "GymWallLight", 0)
	coil(model, o, 1.8, 4.85, -0.85, 1.6, "GymTimber", 0.06)
	collider(model, o, -3.9, 3.9, 0, 7.6, -1.4, 1.4)
end

-- A coil of rope laid on the floor: three loops, each a little off the one
-- under it, and a loose tail with a whipped end. Loops are { x, z, height of
-- the rope's middle, radius, shade }; the tail's points are { x, z }.
local PILE_DIA, PILE_SIDES = 0.38, 16
local PILE_ROLE = "GymMatDark" -- the woven texture reads as hemp
local PILE_LOOPS = {
	{ 0, 0, 0.19, 1.65, -0.04 },
	{ 0.25, 0.12, 0.47, 1.4, 0.02 },
	{ -0.12, -0.08, 0.73, 1.15, -0.01 },
}
local PILE_TAIL = { { 1.62, 0 }, { 2.35, 0.45 }, { 2.55, 1.25 }, { 3.15, 1.85 }, { 3.95, 1.9 } }

local function ropePile(model, o: CFrame)
	-- turned so the coil's local XY lies on the floor, local Z pointing down
	local flat = o * CFrame.Angles(rad(90), 0, 0)
	for _, l in PILE_LOOPS do
		coil(model, flat, l[1], l[2], -l[3], l[4], PILE_ROLE, l[5], PILE_DIA, 1, PILE_SIDES)
	end
	local y = PILE_DIA / 2
	for i = 1, #PILE_TAIL - 1 do
		local p = V3(PILE_TAIL[i][1], y, PILE_TAIL[i][2])
		local q = V3(PILE_TAIL[i + 1][1], y, PILE_TAIL[i + 1][2])
		local over = (q - p).Unit * (PILE_DIA / 4)
		rod(model, o, PILE_ROLE, p - over, q + over, PILE_DIA, "Tail", ART.shade(PILE_ROLE, -0.04))
	end
	local last, prev = PILE_TAIL[#PILE_TAIL], PILE_TAIL[#PILE_TAIL - 1]
	local tip = V3(last[1], y, last[2])
	local dir = (tip - V3(prev[1], y, prev[2])).Unit
	rod(model, o, "GymTimberDark", tip - dir * 0.15, tip + dir * 0.35, PILE_DIA + 0.04, "Whipping")
end

-- Stacked cones show as their bases piled under the top one (whole cones nested
-- in each other would share surfaces and flicker). The cone is ART.cone.
local STACK_SCALE = 1.2
local STACK_BASE_HALF, STACK_BASE_H = 1.0, 0.24
local STACK_CORE_DIA = 1.3
local STACK_STEP = 0.45
local STACK_SHADE = 0.04 -- every other base a little darker, so the pile reads as separate cones

local function coneStack(model, o: CFrame, x, z, count: number)
	for i = 0, count - 2 do
		local plate = o * CFrame.new(x, i * STACK_STEP, z) * CFrame.Angles(0, rad(i * 9 - 9), 0)
		local color = ART.shade("GymCone", if i % 2 == 0 then -STACK_SHADE else 0)
		box(model, plate, "GymCone", -STACK_BASE_HALF, STACK_BASE_HALF, 0, STACK_BASE_H,
			-STACK_BASE_HALF, STACK_BASE_HALF, "StackBase", color)
	end
	local top = (count - 1) * STACK_STEP
	drum(model, o, "GymCone", x, z, STACK_CORE_DIA, 0.1, top + 0.1, "StackCore")
	ART.cone(model, o * CFrame.new(x, top, z), STACK_SCALE)
end

local function coneStacks(model, o: CFrame)
	coneStack(model, o, -1.6, 0, 4)
	coneStack(model, o, 1.3, 0.4, 2)
	ART.cone(model, o * CFrame.new(3.8, 0, -0.8), STACK_SCALE)
	collider(model, o, -2.7, 2.4, 0, 4.3, -1.1, 1.5)
end

local function pommelHorse(model, o: CFrame)
	for _, sx in { -1, 1 } do
		box(model, o, "GymSteel", sx * 2.4 - 0.4, sx * 2.4 + 0.4, 0.3, 3, -0.4, 0.4, "Leg")
		box(model, o, "GymSteelLight", sx * 2.4 - 0.7, sx * 2.4 + 0.7, 0, 0.3, -1.6, 1.6, "Foot")
		rod(model, o, "GymVinylLight", V3(sx * 3.3, 4, 0), V3(sx * 3.9, 4, 0), 2.1, "Nose")
		-- pommel loop
		local x = sx * 1.1
		for _, dx in { -0.55, 0.55 } do
			rod(model, o, "GymTimber", V3(x + dx, 4.9, 0), V3(x + dx, 6, 0), 0.35, "PommelPost")
		end
		rod(model, o, "GymTimber", V3(x - 0.75, 6.05, 0), V3(x + 0.75, 6.05, 0), 0.45, "PommelGrip")
	end
	rod(model, o, "GymVinyl", V3(-3.3, 4, 0), V3(3.3, 4, 0), 2.5, "Body")
	collider(model, o, -3.9, 3.9, 0, 6.3, -1.6, 1.6)
end

local function ballCart(model, o: CFrame)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local x, z = sx * 3.3, sz * 1.7
			rod(model, o, "GymPaint", V3(x - 0.25, 0.5, z), V3(x + 0.25, 0.5, z), 1, "Wheel")
			box(model, o, "GymSteel", x - 0.2, x + 0.2, 0.8, 4.4, z - 0.2, z + 0.2, "Post")
		end
	end
	box(model, o, "GymSteel", -3.4, 3.4, 1.0, 1.35, -1.8, 1.8, "Tray")
	for _, y in { 2.7, 4.2 } do
		for _, sz in { -1, 1 } do
			rod(model, o, "GymSteelLight", V3(-3.3, y, sz * 1.7), V3(3.3, y, sz * 1.7), 0.28, "Rail")
		end
		for _, sx in { -1, 1 } do
			rod(model, o, "GymSteelLight", V3(sx * 3.3, y, -1.7), V3(sx * 3.3, y, 1.7), 0.28, "Rail")
		end
	end
	for _, b in {
		{ -2, 2.45, -0.4, "GymVinyl" },
		{ 0.2, 2.45, 0.35, "GymWainscot" },
		{ 2.1, 2.45, -0.3, "GymWallLight" },
		{ -1, 4.2, 0.1, "GymVinylLight" },
		{ 1.3, 4.25, -0.1, "GymVinyl" },
	} do
		ball(model, o, b[4], b[1], b[2], b[3], BALL_DIA, "Ball")
	end
	collider(model, o, -3.6, 3.6, 0, 5.4, -1.9, 1.9)
end

----------------------------------------------------------------------
-- Practice bay corners
----------------------------------------------------------------------
local BAY_MARK_XS = { -652.9, -622, -591.1 }
local BAY_MARK_ZS = { { 45.1, 82.9 }, { -26.9, 10.9 } } -- north bay, south bay
local BAY_CONE_SCALE = 1.1

local function bayCones(zs)
	return function(model, o: CFrame)
		for i, x in BAY_MARK_XS do
			for _, z in zs do
				if i == 2 then
					-- a flat spot at the middle of each long side
					drum(model, o, "GymVinyl", x, z, 2.2, 0, 0.2, "Spot")
					drum(model, o, "GymLine", x, z, 1, 0.1, 0.26, "SpotDot")
				else
					ART.cone(model, o * CFrame.new(x, 0, z), BAY_CONE_SCALE)
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- Layout
----------------------------------------------------------------------
return ART.lobbyPass(PASS, function(folder)
	local function place(name, x, z, yaw, build)
		piece(folder, name, x, z, yaw, build)
	end

	-- the spawn pads keep working, unseen: the shell paints the circle they stand on
	for _, spawnPart in ART.lobby():WaitForChild("Spawns"):GetChildren() do
		if spawnPart:IsA("BasePart") then
			ART.lobbyHide(spawnPart)
		end
	end
	place("WelcomeMat", -682.5, 28, 0, welcomeMat)

	-- foyer, north of the entrance doors
	place("Plant_DoorNorth", -698, 47, 0, plant(0, 0))
	place("TrophyCabinet", -698.4, 59, FACE_EAST, trophyCabinet)
	place("CoatCubbies", -698.6, 79, FACE_EAST, cubbies)
	place("CubbyBench", -693.5, 79, FACE_EAST, bench(13))
	place("Noticeboard", -687, 63, -40, noticeboard)

	-- foyer, south of the entrance doors
	place("Plant_DoorSouth", -698, 9, 0, plant(0.01, 37))
	place("FoyerBench", -699, -0.5, FACE_EAST, bench(11))
	place("Reception", -689, -11, FACE_EAST, reception)
	place("ReceptionChair", -693.6, -10, FACE_EAST, chair)
	place("Plant_Corner", -696.5, -24, 0, plant(-0.01, 71))

	-- north wall, west to east
	place("Lockers", -679, 93.6, FACE_SOUTH, lockers)
	place("WaterCooler", -665, 93.8, FACE_SOUTH, cooler)
	place("NorthBench", -653, 93.6, FACE_SOUTH, bench(13, towelAndBottle))
	place("Duffel", -648, 90.2, 14, duffel)
	place("BallRack", -634, 93.5, FACE_SOUTH, ballRack)
	place("VaultingBox", -615, 92.4, FACE_SOUTH, vaultingBox)
	place("Springboard", -615, 87.8, FACE_SOUTH, springboard)
	place("RopeStand", -600, 93.4, FACE_SOUTH, ropeStand)

	-- south wall, west to east
	place("ConeStacks", -654, -36.4, FACE_NORTH, coneStacks)
	place("SouthBench", -640, -37.4, FACE_NORTH, bench(15))
	place("RopePile", -627, -36, 0, ropePile)
	place("PommelHorse", -616, -36.2, FACE_NORTH, pommelHorse)
	place("BallCart", -601, -36.4, 172, ballCart)

	-- practice bays
	place("BayCones_North", 0, 0, 0, bayCones(BAY_MARK_ZS[1]))
	place("BayCones_South", 0, 0, 0, bayCones(BAY_MARK_ZS[2]))
end)
