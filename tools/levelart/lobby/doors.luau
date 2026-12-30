-- Lobby east wall: the three doors into the game and the two dummy stations
-- (lobby/README.md, pass Lobby_Doors). The view a new player sees first.
--
-- Each door is a shallow entrance bay that steps out of the east wall to the
-- portal's pillars, so the pillars are inside the jambs and the doors face the
-- spawn with nothing in front of them. Doors set back on the wall itself would
-- be half hidden behind the pillars for the two side doors. Told apart by
-- surround colour and by what stands over the door:
--   Boss Fight  brick, a school bell in a brick bell arch
--   Duel        navy, two pennants facing each other
--   Bot Duel    teal, one ball on a bracket
--
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("lobby/doors.luau")
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local PASS = "Lobby_Doors"
local V3 = Vector3.new
local FLOOR = ART.LOBBY_FLOOR_Y

-- The east wall: room face at WALL_FACE, inside z WALL_Z0..WALL_Z1.
local WALL_FACE = -532
local WALL_BACK = -528
local WALL_Z0, WALL_Z1 = -40, 96
local RIB_Z = { -31.5, 89.5 } -- only between the end doors and the corner piers
local RIB_W = 1.2

-- A door bay, x from the room side (low) to the wall.
local BAY_BACK = -531.9 -- just inside the wall's face; layers end at their own depth
local JAMB_X = -547.3 -- encloses the pillar's front face at -547
local LEAF_X = -544.8 -- front of the door leaves
local CORE_X = -544.2 -- front of the navy backing behind leaves and light
local OPEN_HALF = 8 -- half width of the doorway
local DOOR_TOP = 225 -- underside of the head
local LEAF_EDGE = 7 -- outer edge of each leaf
local LEAF_GAP = 0.12 -- half the unlit joint between the leaves
local LEAF_Y0, LEAF_Y1 = FLOOR + 0.25, 223.9
local SEAM_W = 0.4
local SEAM_Z = 7.5 -- centre of the side light strips
local SEAM_Y = 224.4 -- centre of the top light strip

local CROWN_X = -545.8 -- centre plane of the things over the doors

-- Painted "stand here" panel, west of the doors and inside panel range.
local PAD_X0, PAD_X1 = -563, -545
local PAD_HALF_Z = 11
local PAD_TOP = FLOOR + 0.25 -- the shell's boards top out at +0.15
local PAD_BORDER = 1

local DUMMY_X = -575
local MAT_TOP = 204.5
local MAT_SIZE = 12.1 -- off the floor boards' joints
local DUMMY_FEET = 206.5 -- where the anchored dummy's feet hang
local MAT_BODY_TOP = FLOOR + 1.15
local BACKSTOP_HALF = 4.8 -- clear of the door plinths either side
local BACKSTOP_Y0, BACKSTOP_Y1 = FLOOR + 0.95, FLOOR + 13.6

local DOORS = {
	{ portal = "Portal_PvP", name = "Door_Duel", role = "GymPaint", half = 12, headTop = 227 },
	{ portal = "Portal_BotDuel", name = "Door_BotDuel", role = "GymWainscot", half = 11.5, headTop = 227 },
	{ portal = "Portal_PvE", name = "Door_BossFight", role = "GymBrick", half = 12.8, headTop = 228 },
}
local STATIONS = {
	{ plinth = "DummyPlinth", name = "Station_South" },
	{ plinth = "DummyPlinth_2", name = "Station_North" },
}

local function group(parent: Instance, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

-- A block by its world extents.
local function box(parent, role, name, x0, x1, y0, y1, z0, z1, color: Color3?, shadow: boolean?)
	return ART.prim(parent, {
		role = role,
		name = name,
		size = V3(x1 - x0, y1 - y0, z1 - z0),
		cf = CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		color = color,
		shadow = shadow,
	})
end

-- A cylinder standing upright.
local function post(parent, role, name, diameter, y0, y1, x, z)
	return ART.prim(parent, {
		role = role,
		name = name,
		shape = "Cylinder",
		size = V3(y1 - y0, diameter, diameter),
		cf = CFrame.new(x, (y0 + y1) / 2, z) * CFrame.Angles(0, 0, math.rad(90)),
	})
end

local function ball(parent, role, name, diameter, x, y, z)
	return ART.prim(parent, {
		role = role,
		name = name,
		shape = "Ball",
		size = V3(diameter, diameter, diameter),
		cf = CFrame.new(x, y, z),
	})
end

----------------------------------------------------------------------
-- The wall, in the hall's recipe
----------------------------------------------------------------------
local function buildWall(folder: Instance)
	local wall = group(folder, "Wall")
	local function layer(role, name, face, back, y0, y1, trim)
		box(wall, role, name, face, back, y0, y1, WALL_Z0 + trim, WALL_Z1 - trim)
	end
	layer("GymWall", "Wall", WALL_FACE, WALL_BACK, FLOOR - 1, FLOOR + 33.2, 0)
	layer("GymTimberDark", "Skirting", WALL_FACE - 0.35, -531.4, FLOOR, FLOOR + 0.9, 0.04)
	layer("GymWainscot", "Wainscot", WALL_FACE - 0.2, -531.5, FLOOR + 0.9, FLOOR + 5.6, 0.08)
	layer("GymTimber", "Rail", WALL_FACE - 0.35, -531.3, FLOOR + 5.6, FLOOR + 6.2, 0.12)
	layer("GymTimber", "Cap", WALL_FACE - 0.3, WALL_BACK + 0.3, FLOOR + 33.15, FLOOR + 34, -0.04)
	for i, z in RIB_Z do
		box(wall, "GymTimber", "Rib_" .. i, WALL_FACE - 0.45, -531.2, FLOOR - 0.05, FLOOR + 33.25, z - RIB_W / 2, z + RIB_W / 2)
	end
end

----------------------------------------------------------------------
-- What stands over each door
----------------------------------------------------------------------
-- A school bell hung in a brick arch with a timber beam.
local function crownBell(model: Model, z: number, base: number)
	for _, s in { -1, 1 } do
		box(model, "GymBrick", "ArchPost", CROWN_X - 1.1, CROWN_X + 1.1, base - 0.05, 235.65, z + s * 7.1 - 1.1, z + s * 7.1 + 1.1)
	end
	box(model, "GymTimber", "ArchBeam", CROWN_X - 1.4, CROWN_X + 1.4, 235.6, 236.95, z - 9, z + 9)
	post(model, "GymSteel", "Yoke", 1.6, 235, 235.75, CROWN_X, z)
	ball(model, "GymSteel", "Crown", 5.2, CROWN_X, 232.8, z)
	post(model, "GymSteel", "Shoulder", 5.6, 231.3, 232.95, CROWN_X, z)
	post(model, "GymSteel", "Waist", 7, 230.4, 231.4, CROWN_X, z)
	post(model, "GymSteelLight", "Lip", 9.2, 229.55, 230.5, CROWN_X, z)
	ball(model, "GymSteel", "Clapper", 1.5, CROWN_X, 229.45, z)
end

-- Two pennants on poles, flying toward each other.
local function crownPennants(model: Model, z: number, base: number)
	local poleZ, run, half, mid = 9.5, 8, 3.3, 232.4
	for _, s in { -1, 1 } do
		local pz = z + s * poleZ
		post(model, "GymSteelLight", "Pole", 0.7, base - 0.05, 236.2, CROWN_X, pz)
		ball(model, "GymSteelLight", "Finial", 1.1, CROWN_X, 236.4, pz)
		for _, hang in { false, true } do
			ART.wedge(model, {
				role = "GymPaint",
				name = "Pennant",
				width = 0.5,
				height = half,
				run = run,
				center = V3(CROWN_X, mid + (if hang then -half / 2 else half / 2), pz - s * (0.2 + run / 2)),
				highToward = V3(0, 0, s),
				hang = hang,
			})
		end
		box(model, "GymLine", "PennantStripe", CROWN_X - 0.35, CROWN_X + 0.35, mid - 2.5, mid + 2.5, pz - s * 1.7 - 0.45, pz - s * 1.7 + 0.45)
	end
end

-- One big practice ball in a steel cup.
local function crownBall(model: Model, z: number, base: number)
	box(model, "GymSteel", "BracketPlate", CROWN_X - 1.8, CROWN_X + 1.8, base - 0.05, base + 0.7, z - 3, z + 3)
	post(model, "GymSteel", "BracketStem", 2.2, base + 0.65, 229.55, CROWN_X, z)
	post(model, "GymSteel", "BracketCup", 4.2, 229.5, 230.3, CROWN_X, z)
	ball(model, "GymWainscot", "Ball", 6.8, CROWN_X, 233.3, z)
	post(model, "GymLine", "BallBand", 6.95, 232.95, 233.65, CROWN_X, z)
end

local CROWNS = {
	Door_Duel = crownPennants,
	Door_BotDuel = crownBall,
	Door_BossFight = crownBell,
}

----------------------------------------------------------------------
-- A door bay
----------------------------------------------------------------------
local function buildDoor(folder: Instance, def, z: number)
	local model = group(folder, def.name)
	local role, half, headTop = def.role, def.half, def.headTop
	local trim = ART.shade(role, 0.06)

	-- backing: everything dark behind the leaves and the light
	box(model, "GymPaint", "Backing", CORE_X, BAY_BACK, FLOOR - 0.05, DOOR_TOP + 0.05, z - OPEN_HALF - 0.05, z + OPEN_HALF + 0.05)

	for _, s in { -1, 1 } do
		local function side(r, name, x0, x1, y0, y1, a, b, color: Color3?)
			box(model, r, name, x0, x1, y0, y1, math.min(z + s * a, z + s * b), math.max(z + s * a, z + s * b), color)
		end
		side(role, "Jamb", JAMB_X, BAY_BACK + 0.05, FLOOR + 0.5, DOOR_TOP + 0.1, OPEN_HALF, half)
		side(role, "Pilaster", JAMB_X - 0.35, JAMB_X + 0.3, FLOOR + 1.35, DOOR_TOP - 0.4, OPEN_HALF + 0.7, half - 0.6, trim)
		side("GymTimberDark", "Plinth", JAMB_X - 0.55, BAY_BACK + 0.15, FLOOR - 0.15, FLOOR + 1.4, OPEN_HALF - 0.1, half + 0.25)

		-- the leaf and its fittings
		side("GymDoor", "Leaf", LEAF_X, CORE_X + 0.05, LEAF_Y0, LEAF_Y1, LEAF_GAP, LEAF_EDGE)
		side("GymPaint", "Window", LEAF_X - 0.15, LEAF_X + 0.05, 214, 221, 1.1, 2.9)
		side("GymSteel", "PushBar", LEAF_X - 0.45, LEAF_X + 0.05, 210.6, 211.4, 0.8, 5.8)
		side("GymDoorDark", "KickPlate", LEAF_X - 0.1, LEAF_X + 0.05, LEAF_Y0 + 0.4, 206.2, 0.6, 6.5)

		side("GateSeam", "Seam_Side", CORE_X - 0.3, CORE_X + 0.1, LEAF_Y0 + 0.05, SEAM_Y - SEAM_W / 2, SEAM_Z - SEAM_W / 2, SEAM_Z + SEAM_W / 2)
	end
	box(model, "GateSeam", "Seam_Top", CORE_X - 0.3, CORE_X + 0.1, SEAM_Y - SEAM_W / 2, SEAM_Y + SEAM_W / 2, z - SEAM_Z - SEAM_W / 2, z + SEAM_Z + SEAM_W / 2)

	box(model, role, "Head", JAMB_X - 0.5, BAY_BACK + 0.1, DOOR_TOP, headTop, z - half - 0.3, z + half + 0.3)
	box(model, "GymTimber", "HeadCap", JAMB_X - 0.9, BAY_BACK + 0.2, headTop - 0.05, headTop + 0.6, z - half - 0.7, z + half + 0.7)

	CROWNS[def.name](model, z, headTop + 0.6)

	-- the bay is solid: the doorway face and the fronts of the jambs
	ART.lobbyCollide(model, def.name .. "_Bay", CFrame.new((-545 + WALL_FACE) / 2, FLOOR + 11.5, z), V3(WALL_FACE + 545, 23, half * 2))
	for i, s in { -1, 1 } do
		ART.lobbyCollide(model, def.name .. "_Jamb" .. i, CFrame.new((JAMB_X - 545) / 2, FLOOR + 11.5, z + s * (OPEN_HALF + half) / 2), V3(-545 - JAMB_X, 23, half - OPEN_HALF))
	end

	-- painted threshold: where to stand
	local mat = group(model, "Threshold")
	box(mat, "GymPaint", "Panel", PAD_X0 + PAD_BORDER, PAD_X1 - PAD_BORDER, FLOOR - 0.05, PAD_TOP - 0.05, z - PAD_HALF_Z + PAD_BORDER, z + PAD_HALF_Z - PAD_BORDER, nil, false)
	for _, s in { -1, 1 } do
		box(mat, "GymLine", "Border_Side", PAD_X0, PAD_X1, FLOOR - 0.05, PAD_TOP, z + s * PAD_HALF_Z - (if s > 0 then PAD_BORDER else 0), z + s * PAD_HALF_Z + (if s > 0 then 0 else PAD_BORDER), nil, false)
	end
	box(mat, "GymLine", "Border_Front", PAD_X0, PAD_X0 + PAD_BORDER, FLOOR - 0.05, PAD_TOP, z - PAD_HALF_Z + PAD_BORDER, z + PAD_HALF_Z - PAD_BORDER, nil, false)
	box(mat, "GymLine", "Border_Back", PAD_X1 - PAD_BORDER, PAD_X1, FLOOR - 0.05, PAD_TOP, z - PAD_HALF_Z + PAD_BORDER, z + PAD_HALF_Z - PAD_BORDER, nil, false)
end

----------------------------------------------------------------------
-- A dummy station: crash mat, weighted dummy base, wall padding
--
-- Padding in the lobby is navy vinyl with white seams and teal patches, not
-- pale canvas: pale slabs read as greybox in daylight.
----------------------------------------------------------------------
-- A folding crash mat, x by z, top at MAT_TOP.
local function crashMat(parent: Instance, x: number, z: number)
	local model = group(parent, "CrashMat")
	local h = MAT_SIZE / 2
	local top = h - 0.35 -- the top layer is inset, so the edge looks rounded
	local function slab(role, name, x0, x1, y0, y1, z0, z1, color: Color3?)
		box(model, role, name, x + x0, x + x1, y0, y1, z + z0, z + z1, color)
	end
	slab("GymPaint", "Body", -h, h, FLOOR - 0.05, MAT_BODY_TOP, -h, h)
	slab("GymPaint", "Top", -top, top, MAT_BODY_TOP - 0.05, MAT_TOP - 0.12, -top, top, ART.shade("GymPaint", 0.06))

	-- white piping round the top, and the two fold seams across it
	local lip = top - 0.05 -- just inside the top layer's side
	local edge = lip - 0.3
	for _, s in { -1, 1 } do
		slab("GymLine", "Piping_Side", -lip, lip, MAT_TOP - 0.2, MAT_TOP - 0.05, math.min(s * edge, s * lip), math.max(s * edge, s * lip))
		slab("GymLine", "Piping_End", math.min(s * edge, s * lip), math.max(s * edge, s * lip), MAT_TOP - 0.2, MAT_TOP - 0.05, -edge, edge)
		slab("GymLine", "FoldSeam", -edge, edge, MAT_TOP - 0.2, MAT_TOP - 0.05, s * 1.9 - 0.18, s * 1.9 + 0.18)
		-- piping round the sides of the body
		slab("GymLine", "SideSeam_X", -h + 1.4, h - 1.4, MAT_BODY_TOP - 0.25, MAT_BODY_TOP - 0.07, math.min(s * (h - 0.1), s * (h + 0.06)), math.max(s * (h - 0.1), s * (h + 0.06)))
		slab("GymLine", "SideSeam_Z", math.min(s * (h - 0.1), s * (h + 0.06)), math.max(s * (h - 0.1), s * (h + 0.06)), MAT_BODY_TOP - 0.25, MAT_BODY_TOP - 0.07, -h + 1.4, h - 1.4)
	end

	-- teal corner patches, wrapped down the sides
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local function corner(name, inner, outer, y0, y1)
				slab("GymWainscot", name, math.min(sx * inner, sx * outer), math.max(sx * inner, sx * outer), y0, y1, math.min(sz * inner, sz * outer), math.max(sz * inner, sz * outer))
			end
			corner("CornerWrap", h - 1.5, h + 0.1, FLOOR + 0.05, MAT_BODY_TOP + 0.05)
			corner("CornerPatch", top - 1.5, top + 0.1, MAT_BODY_TOP - 0.1, MAT_TOP)
		end
	end

	-- two carry handles on every side
	for _, s in { -1, 1 } do
		for _, along in { -2.6, 2.6 } do
			for _, axis in { "X", "Z" } do
				-- out0..out1 away from the mat's centre, a0..a1 along the side
				local function piece(name, out0, out1, a0, a1, y0, y1)
					local lo, hi = math.min(s * out0, s * out1), math.max(s * out0, s * out1)
					if axis == "X" then
						slab("GymSteelLight", name, lo, hi, y0, y1, along + a0, along + a1)
					else
						slab("GymSteelLight", name, along + a0, along + a1, y0, y1, lo, hi)
					end
				end
				piece("Handle_Grip", h + 0.3, h + 0.55, -1, 1, FLOOR + 0.4, FLOOR + 0.75)
				piece("Handle_Stub", h - 0.05, h + 0.35, -0.95, -0.65, FLOOR + 0.45, FLOOR + 0.7)
				piece("Handle_Stub", h - 0.05, h + 0.35, 0.65, 0.95, FLOOR + 0.45, FLOOR + 0.7)
			end
		end
	end
end

-- The dummy hangs over the mat: a weighted round base carries its feet.
local function dummyBase(parent: Instance, x: number, z: number)
	local model = group(parent, "DummyBase")
	post(model, "GymSteel", "Weight", 4.4, MAT_TOP - 0.1, MAT_TOP + 0.7, x, z)
	post(model, "GymWainscot", "Ring", 3.6, MAT_TOP + 0.65, MAT_TOP + 1.0, x, z)
	post(model, "GymSteel", "Dome", 2.6, MAT_TOP + 0.95, MAT_TOP + 1.3, x, z)
	post(model, "GymSteelLight", "Post", 0.8, MAT_TOP + 1.25, DUMMY_FEET - 0.25, x, z)
	box(model, "GymSteel", "FootPlate", x - 0.9, x + 0.9, DUMMY_FEET - 0.3, DUMMY_FEET - 0.02, z - 1.3, z + 1.3)
end

-- Wall padding: three tufted panels in a timber frame on the wall.
local function wallPadding(parent: Instance, z: number)
	local model = group(parent, "WallPadding")
	local half, stile = BACKSTOP_HALF, 0.55
	box(model, "GymSteel", "Backing", WALL_FACE - 0.8, -531.7, BACKSTOP_Y0 + 0.1, BACKSTOP_Y1 - 0.1, z - half + 0.1, z + half - 0.1)
	box(model, "GymTimber", "Frame_Top", WALL_FACE - 2.1, -531.6, BACKSTOP_Y1 - 1, BACKSTOP_Y1, z - half - 0.1, z + half + 0.1)
	box(model, "GymTimber", "Frame_Bottom", WALL_FACE - 1.9, -531.6, BACKSTOP_Y0, BACKSTOP_Y0 + 0.8, z - half - 0.1, z + half + 0.1)
	for _, s in { -1, 1 } do
		local a, b = z + s * (half - stile), z + s * half
		box(model, "GymTimber", "Frame_Post", WALL_FACE - 1.8, -531.55, BACKSTOP_Y0 + 0.75, BACKSTOP_Y1 - 0.95, math.min(a, b), math.max(a, b))
	end

	local width, gap = 2.6, 0.25
	local y0, y1 = BACKSTOP_Y0 + 0.95, BACKSTOP_Y1 - 1.15
	local cushion = ART.shade("GymPaint", 0.07)
	for i = -1, 1 do
		local c = z + i * (width + gap)
		box(model, "GymPaint", "Panel", WALL_FACE - 1.45, WALL_FACE - 0.7, y0, y1, c - width / 2, c + width / 2)
		box(model, "GymPaint", "Cushion", WALL_FACE - 1.7, WALL_FACE - 1.4, y0 + 0.3, y1 - 0.3, c - width / 2 + 0.25, c + width / 2 - 0.25, cushion)
		for _, y in { y0 + 0.5, y1 - 0.68 } do
			box(model, "GymLine", "Seam", WALL_FACE - 1.77, WALL_FACE - 1.65, y, y + 0.18, c - width / 2 + 0.34, c + width / 2 - 0.34)
		end
		for _, y in { y0 + 2.2, y0 + 4, y1 - 2.2 } do
			ball(model, "GymLine", "Button", 0.55, WALL_FACE - 1.7, y, c)
		end
	end
	-- one teal strap buckled across all three
	local strap = y0 + 5.7
	box(model, "GymWainscot", "Strap", WALL_FACE - 1.95, WALL_FACE - 1.6, strap, strap + 1, z - half + 0.45, z + half - 0.45)
	for _, i in { -1, 1 } do
		local c = z + i * (width + gap) / 2
		box(model, "GymSteelLight", "Buckle", WALL_FACE - 2.1, WALL_FACE - 1.9, strap - 0.12, strap + 1.12, c - 0.4, c + 0.4)
	end
end

local function buildStation(folder: Instance, name: string, z: number)
	local model = group(folder, name)
	crashMat(model, DUMMY_X, z)
	dummyBase(model, DUMMY_X, z)
	wallPadding(model, z)
end

return ART.lobbyPass(PASS, function(folder)
	local lobby = ART.lobby()
	ART.lobbyHide(lobby:FindFirstChild("Wall_East") :: BasePart)
	buildWall(folder)

	for _, def in DOORS do
		local portal = lobby:FindFirstChild(def.portal) :: Model
		local pad = portal:FindFirstChild("Pad") :: BasePart
		for _, part in portal:GetChildren() do
			if part:IsA("BasePart") then
				ART.lobbyHide(part)
			end
		end
		buildDoor(folder, def, pad.Position.Z)
	end

	for _, station in STATIONS do
		local plinth = lobby:FindFirstChild(station.plinth) :: BasePart
		ART.lobbyHide(plinth)
		buildStation(folder, station.name, plinth.Position.Z)
	end
end)
