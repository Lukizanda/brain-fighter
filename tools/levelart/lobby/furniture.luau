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

-- A practice ball; its place turns the seams, so no two in a row match.
local function practiceBall(model, o: CFrame, role: string, x, y, z, dia, name: string)
	ART.ball(model, name, o * CFrame.new(x, y, z) * CFrame.Angles(x * 1.7, y + z, x + y), dia, role)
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
-- A two-handled cup standing on y, in one of the Trophy roles.
local function cup(model, o: CFrame, x, y, s, metal: string)
	ART.meshProp(model, "trophy_cup", "Cup", o * CFrame.new(x, y, 0), s, { GymSteelLight = ART.PAL[metal][2] })
end

-- The old match ball: brown leather with dark seams.
local function prizeBall(model, o: CFrame, x, y, dia)
	local leather, seam = ART.PAL.BallLeather, ART.PAL.BallSeam
	local turned = o * CFrame.new(x, y, 0) * CFrame.Angles(x * 1.7, y, x + y)
	local skin = ART.meshProp(model, "practice_ball", "PrizeBall", turned * CFrame.new(0, -dia / 2, 0), dia, {
		GymVinyl = leather[2],
		GymLine = seam[2],
	})[1]
	skin.Material = leather[1]
end

-- A round knob on a backplate, on a door whose face is at z.
local function knob(model, o: CFrame, x, y, z)
	rod(model, o, "CabinetBrass", V3(x, y, z + 0.03), V3(x, y, z - 0.07), 0.62, "KnobPlate")
	ball(model, o, "CabinetBrass", x, y, z - 0.2, 0.35, "Knob")
end

local function trophyCabinet(model, o: CFrame)
	box(model, o, "GymTimberDark", -7.2, 7.2, 0, 0.6, -1.9, 1.9, "Foot")
	box(model, o, "GymTimber", -7, 7, 0.6, 2.8, -1.7, 1.7, "Base")
	for _, x in { -4.6, 0, 4.6 } do
		box(model, o, "GymTimberDark", x - 2.05, x + 2.05, 0.95, 2.45, -1.82, -1.65, "Door")
		knob(model, o, x + 1.5, 1.75, -1.82)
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
	cup(model, o, -4.3, 2.8, 0.85, "TrophySilver")
	cup(model, o, 0, 2.8, 1.1, "TrophyGold")
	cup(model, o, 4.3, 2.8, 0.85, "TrophyBronze")
	cup(model, o, -3.4, 5.95, 0.9, "TrophyGold")
	prizeBall(model, o, 0.6, 6.85, 1.8)
	cup(model, o, 4.1, 5.95, 0.75, "TrophySilver")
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
	-- notices pinned a little askew: grey rules for writing, never letters
	for i, s in { { -1.7, 5.8, 2.0, 2.4, 4 }, { 0.8, 5.5, 1.9, 2.6, -3 }, { -0.9, 3.7, 2.2, 1.3, -6 }, { 1.9, 3.9, 1.5, 1.6, 7 } } do
		local sheet = o * CFrame.new(s[1], s[2], -0.66 - i * 0.03) * CFrame.Angles(0, 0, rad(s[5]))
		box(model, sheet, if i == 3 then "GymDoor" else "GymLine", -s[3] / 2, s[3] / 2, -s[4] / 2, s[4] / 2, -0.06, 0.02, "Sheet")
		ball(model, sheet, "GymPaint", 0, s[4] / 2 - 0.25, -0.08, 0.26, "Pin")
		local function ink(role: string, x0, x1, y0, y1)
			box(model, sheet, role, x0, x1, y0, y1, -0.08, -0.05, "Ink")
		end
		local function rules(x0, x1, top, count: number)
			for n = 0, count - 1 do
				local short = if n == count - 1 then 0.4 else 0
				ink("GymVinylLight", x0, x1 - short, top - n * 0.26 - 0.1, top - n * 0.26)
			end
		end
		if i == 1 then -- a picture over three lines
			ink("GymWainscot", -0.75, 0.75, -0.2, 0.65)
			ink("GymPaint", -0.75, 0.75, -0.2, 0.1)
			rules(-0.75, 0.75, -0.42, 3)
		elseif i == 2 then -- a headed letter
			ink("GymPaint", -0.7, 0.7, 0.55, 0.8)
			rules(-0.7, 0.7, 0.3, 5)
		elseif i == 3 then -- a ticket with a stub
			ink("GymWainscot", -0.9, -0.55, -0.5, 0.2)
			rules(-0.35, 0.85, 0.1, 2)
		else -- a team table
			ink("GymWainscot", -0.55, 0.55, 0.15, 0.35)
			rules(-0.55, 0.55, 0, 3)
		end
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

local PEG_TIP_Y = 7.9
local COAT_DROP = 3.2 -- a coat's origin is this far under its peg
-- An empty peg between coats: the sleeves are wider than one gap.
local COATS = {
	{ x = -7.2, prop = "coat_hooded", cloth = "GymVinyl" },
	{ x = -2.4, prop = "coat_varsity", cloth = "GymWainscot" },
	{ x = 2.4, prop = "coat_hooded", cloth = "GymTimber" },
	{ x = 7.2, prop = "coat_varsity", cloth = "GymVinylLight" },
}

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
	for _, x in { -4.8, 0, 4.8 } do -- the other four are inside the coats
		rod(model, o, "CabinetBrass", V3(x, 7.7, 0.58), V3(x, 7.7, 0.48), 0.62, "PegPlate")
		rod(model, o, "CabinetBrass", V3(x, 7.7, 0.6), V3(x, PEG_TIP_Y, -0.15), 0.22, "Peg")
		ball(model, o, "CabinetBrass", x, PEG_TIP_Y, -0.15, 0.42, "PegTip")
	end
	for _, c in COATS do
		ART.meshProp(model, c.prop, "Coat", o * CFrame.new(c.x, PEG_TIP_Y - COAT_DROP, 0.02), 1, { GymVinyl = ART.PAL[c.cloth][2] })
	end
	-- a gym bag, a backpack and a pair of shoes in three of the four cubbies
	ART.meshProp(model, "duffel", "Bag", o * CFrame.new(-6.67, 0.85, -0.15), 0.85)
	ART.meshProp(model, "backpack", "Backpack", o * CFrame.new(-2.25, 0.85, -0.1), 0.95)
	ART.meshProp(model, "sneaker", "Shoe", o * CFrame.new(1.65, 0.85, 0) * CFrame.Angles(0, rad(4), 0), 1)
	ART.meshProp(model, "sneaker", "Shoe", o * CFrame.new(2.85, 0.85, -0.1) * CFrame.Angles(0, rad(-9), 0), 1)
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

-- Ruled lines on a form lying flat, its top toward +Z (the clerk reads it).
local function formRules(model, o: CFrame)
	for n = 0, 3 do
		local z = 0.45 - n * 0.3
		box(model, o, if n == 0 then "GymPaint" else "GymVinylLight", -0.45, if n == 3 then 0.1 else 0.45, -0.02, 0.03, z - 0.05, z + 0.05, "FormLine")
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
	-- a call bell, loose forms, a clipboard, a lidded lost-property box
	ART.meshProp(model, "desk_bell", "Bell", o * CFrame.new(-3.8, 4, -0.6), 1)
	for i, turn in { -7, 5, -2 } do
		local sheet = o * CFrame.new(-1.7 + i * 0.08, 4 + i * 0.05, -0.4) * CFrame.Angles(0, rad(turn), 0)
		box(model, sheet, if i == 2 then "GymWallLight" else "GymLine", -0.6, 0.6, -0.05, 0, -0.8, 0.8, "Form")
		if i == 3 then
			formRules(model, sheet)
		end
	end
	local clipboard = o * CFrame.new(0.7, 4, -0.4) * CFrame.Angles(0, rad(12), 0)
	box(model, clipboard, "GymTimberDark", -0.75, 0.75, 0, 0.1, -1, 1, "Clipboard")
	box(model, clipboard, "GymLine", -0.62, 0.62, 0.05, 0.14, -0.9, 0.75, "ClipboardForm")
	box(model, clipboard, "GymSteelLight", -0.35, 0.35, 0.1, 0.26, 0.65, 0.95, "Clip")
	formRules(model, clipboard * CFrame.new(0, 0.14, -0.05))
	box(model, o, "GymVinyl", 2.9, 5.1, 4, 5.05, -0.8, 0.7, "LostBox")
	box(model, o, "GymPaint", 2.78, 5.22, 5.05, 5.35, -0.92, 0.82, "LostBoxLid")
	box(model, o, "GymLine", 3.5, 4.5, 4.35, 4.8, -0.86, -0.7, "LostBoxLabel")
	for _, x in { 3.12, 4.88 } do
		box(model, o, "GymSteelLight", x - 0.14, x + 0.14, 4.85, 5.2, -0.99, -0.75, "LostBoxCatch")
	end
	collider(model, o, -6.4, 6.4, 0, 4, -1.9, 1.5)
end

local function chair(model, o: CFrame)
	ART.meshProp(model, "school_chair", "Chair", o, 1)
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
	for i = 1, LOCKERS do
		local x = -half + (i - 0.5) * LOCKER_W
		local role = if i % 2 == 0 then "GymVinyl" else "GymVinylLight"
		ART.meshProp(model, "locker", "Locker", o * CFrame.new(x, 0, 0), 1, { GymPaint = ART.PAL[role][2] })
	end
	collider(model, o, -half - 0.2, half + 0.2, 0, 9.4, -1.6, 1.55)
end

local BOTTLE_TRANSPARENCY = 0.35

local function cooler(model, o: CFrame)
	for _, part in ART.meshProp(model, "water_cooler", "Cooler", o, 1) do
		if part.Name == "Cooler_Crystal" then
			part.Transparency = BOTTLE_TRANSPARENCY
		end
	end
	collider(model, o, -1.35, 1.35, 0, 7.8, -1.6, 1.25)
end

local function towelAndBottle(model, o: CFrame)
	ART.meshProp(model, "folded_towel", "Towel", o * CFrame.new(-3.5, 2.4, 0) * CFrame.Angles(0, rad(5), 0), 1)
	ART.meshProp(model, "sports_bottle", "Bottle", o * CFrame.new(3.4, 2.4, 0.3), 1)
end

local function duffel(model, o: CFrame)
	ART.meshProp(model, "duffel", "Duffel", o, 1)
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
				practiceBall(model, o, roles[(i + row) % 4 + 1], -3.9 + i * 2.55, y + BALL_DIA / 2, 0, BALL_DIA, "Ball")
			end
		end
	end
	collider(model, o, -5.9, 5.9, 0, 6.75, -1.5, 1.5)
end

local function vaultingBox(model, o: CFrame)
	ART.meshProp(model, "vaulting_box", "VaultingBox", o, 1)
	collider(model, o, -4.6, 4.6, 0, 6.1, -2.2, 2.2)
end

local function springboard(model, o: CFrame)
	ART.meshProp(model, "springboard", "Springboard", o, 1)
	collider(model, o, -2.4, 2.4, 0, 1.2, -1.6, 1.6)
end

-- The hanks' rope rides over its peg: this far above the peg's middle.
local COIL_OVER_PEG = 0.36

local function ropeStand(model, o: CFrame)
	for _, sx in { -1, 1 } do
		box(model, o, "GymTimberDark", sx * 3.4 - 0.3, sx * 3.4 + 0.3, 0.35, 7.6, -0.3, 0.3, "Post")
		box(model, o, "GymTimberDark", sx * 3.4 - 0.45, sx * 3.4 + 0.45, 0, 0.35, -1.4, 1.4, "Foot")
	end
	box(model, o, "GymTimber", -3.9, 3.9, 6.5, 7.2, -0.45, 0.4, "Rail")
	for _, x in { -1.8, 1.8 } do
		rod(model, o, "GymSteelLight", V3(x, 6.85, -0.4), V3(x, 7, -1.2), 0.35, "Peg")
	end
	local hook = o * CFrame.new(0, 6.95 + COIL_OVER_PEG, -0.85)
	ART.meshProp(model, "rope_coil", "Rope", hook * CFrame.new(-1.8, 0, 0), 1)
	ART.meshProp(model, "rope_coil", "Rope", hook * CFrame.new(1.8, 0, 0) * CFrame.Angles(0, math.pi, 0), 1.08, {
		GymMatDark = ART.shade("GymTimber", 0.06),
	})
	collider(model, o, -3.9, 3.9, 0, 7.6, -1.4, 1.4)
end

-- A coil of rope laid on the floor, its loose tail toward +X.
local function ropePile(model, o: CFrame)
	ART.meshProp(model, "rope_pile", "Rope", o, 1)
end

-- Stacked cones are whole cones nested in each other, each turned a little.
local STACK_SCALE = 1.2
local STACK_STEP = 0.45
local STACK_TURN_DEGREES = 9

local function coneStack(model, o: CFrame, x, z, count: number)
	for i = 0, count - 1 do
		ART.cone(model, o * CFrame.new(x, i * STACK_STEP, z) * CFrame.Angles(0, rad((i - 1) * STACK_TURN_DEGREES), 0), STACK_SCALE)
	end
end

local function coneStacks(model, o: CFrame)
	coneStack(model, o, -1.6, 0, 4)
	coneStack(model, o, 1.3, 0.4, 2)
	ART.cone(model, o * CFrame.new(3.8, 0, -0.8), STACK_SCALE)
	collider(model, o, -2.7, 2.4, 0, 4.3, -1.1, 1.5)
end

local function pommelHorse(model, o: CFrame)
	ART.meshProp(model, "pommel_horse", "PommelHorse", o, 1)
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
		practiceBall(model, o, b[4], b[1], b[2], b[3], BALL_DIA, "Ball")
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
