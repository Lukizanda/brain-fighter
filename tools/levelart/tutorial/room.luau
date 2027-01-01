-- Tutorial room template (Phase 21, wiki/design/tutorial.md).
--
-- Rebuilds ServerStorage.ArenaTemplates.Tutorial from scratch: the shell, the
-- spawn pad, the four letter volumes, the training dummy, the exit and the
-- dressing. Every offset is from the template's pivot, the centre of the floor
-- top; the player faces +X, so +Z is their right.
--
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("tutorial/room.luau")
-- then tutorial/check.luau.
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local ART = require(ServerStorage.LevelArtPrelude:Clone())

local V3 = Vector3.new

local PIVOT = CFrame.new(-600, 203, -800)
local ARENA_ID = "Template:Tutorial"
local MODE = "Tutorial"

-- The room, inner faces.
local HALF_X, HALF_Z = 28, 20
local WALL_H, WALL_T = 16, 2
-- Invisible walls and ceiling over the open roof: a dash can fling a body up.
local BOUND_TOP = 40

local SPAWN_X = -20
local LETTER_Y = 9
local LETTERS = {
	{ letter = "F", z = -9 },
	{ letter = "I", z = -3 },
	{ letter = "R", z = 3 },
	{ letter = "E", z = 9 },
}
local DUMMY_X = 17
local DUMMY_PIVOT_Y = 3.5 -- the rig's pivot is at its feet, as on the lobby's stations

-- The exit: a doorway in the +X wall with a shallow alcove behind it.
local DOOR_Z, DOOR_HALF, DOOR_H = 13, 4.5, 12
local ALCOVE_END = 34 -- inner face of the alcove's back wall
local EXIT_PAD_X = 28

local TRUSS_Y = 26
local TRUSS_X = { -18, 2, 20 }
local LAMP_Z = { -10, 10 }
local LAMP_TRUSS = { [-18] = true, [20] = true }
local LAMP_RANGE, LAMP_BRIGHTNESS = 34, 0.55

local templates = assert(ServerStorage:FindFirstChild("ArenaTemplates"), "ServerStorage.ArenaTemplates is missing")
local lobbyDummy = assert(workspace.Lobby:FindFirstChild("TargetDummy"), "Workspace.Lobby.TargetDummy is missing")

local function at(x: number, y: number, z: number): CFrame
	return PIVOT * CFrame.new(x, y, z)
end

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- A block by its extents, offsets from the pivot.
local function box(parent: Instance, role: string, name: string, x0, x1, y0, y1, z0, z1, color: Color3?): BasePart
	return ART.prim(parent, {
		role = role,
		name = name,
		size = V3(x1 - x0, y1 - y0, z1 - z0),
		cf = at((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		color = color,
		shadow = false,
	})
end

local function post(parent: Instance, role: string, name: string, dia: number, y0, y1, x, z): BasePart
	return ART.prim(parent, {
		role = role,
		name = name,
		shape = "Cylinder",
		size = V3(y1 - y0, dia, dia),
		cf = at(x, (y0 + y1) / 2, z) * CFrame.Angles(0, 0, math.pi / 2),
		shadow = false,
	})
end

local function ball(parent: Instance, role: string, name: string, dia: number, x, y, z): BasePart
	return ART.prim(parent, { role = role, name = name, shape = "Ball", size = V3(dia, dia, dia), cf = at(x, y, z) })
end

-- An invisible gameplay part: a pad or a volume.
local function marker(parent: Instance, name: string, cf: CFrame, size: Vector3, tag: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cf
	part.Transparency = 1
	part.CanCollide = false
	part.CastShadow = false
	part:SetAttribute("ArenaId", ARENA_ID)
	CollectionService:AddTag(part, tag)
	part.Parent = parent
	return part
end

----------------------------------------------------------------------
-- Collision: floor, walls, the bounds over them
----------------------------------------------------------------------
local function buildShell(shell: Instance)
	local function solid(role: string, name: string, x0, x1, y0, y1, z0, z1): BasePart
		local part = box(shell, role, name, x0, x1, y0, y1, z0, z1)
		part.CanCollide = true
		part.CanQuery = true
		part:SetAttribute("ArenaId", ARENA_ID)
		return part
	end
	local outX, outZ = HALF_X + WALL_T, HALF_Z + WALL_T
	local doorS, doorN = DOOR_Z - DOOR_HALF, DOOR_Z + DOOR_HALF
	solid("GymFloor", "Floor", -outX, outX, -2, 0, -outZ, outZ)
	solid("GymWall", "Wall_North", -outX, outX, 0, WALL_H, HALF_Z, outZ)
	solid("GymWall", "Wall_South", -outX, outX, 0, WALL_H, -outZ, -HALF_Z)
	solid("GymWall", "Wall_West", -outX, -HALF_X, 0, WALL_H, -HALF_Z, HALF_Z)
	solid("GymWall", "Wall_East_A", HALF_X, outX, 0, WALL_H, -HALF_Z, doorS)
	solid("GymWall", "Wall_East_B", HALF_X, outX, 0, WALL_H, doorN, HALF_Z)
	solid("GymWall", "Wall_East_Head", HALF_X, outX, DOOR_H, WALL_H, doorS, doorN)

	local endX = ALCOVE_END + WALL_T
	solid("GymFloor", "Alcove_Floor", outX, endX, -2, 0, doorS - WALL_T, doorN + WALL_T)
	solid("GymWall", "Alcove_Back", ALCOVE_END, endX, 0, DOOR_H + 1, doorS - WALL_T, doorN + WALL_T)
	solid("GymWall", "Alcove_South", outX, ALCOVE_END, 0, DOOR_H + 1, doorS - WALL_T, doorS)
	solid("GymWall", "Alcove_North", outX, ALCOVE_END, 0, DOOR_H + 1, doorN, doorN + WALL_T)
	solid("GymTimber", "Alcove_Roof", outX, endX, DOOR_H + 1, DOOR_H + 2, doorS - WALL_T, doorN + WALL_T)

	local function bound(x0, x1, y0, y1, z0, z1)
		local part = solid("GymWall", "Fall_Collider", x0, x1, y0, y1, z0, z1)
		part.Transparency = 1
	end
	bound(-outX, outX, WALL_H, BOUND_TOP, HALF_Z, outZ)
	bound(-outX, outX, WALL_H, BOUND_TOP, -outZ, -HALF_Z)
	bound(-outX, -HALF_X, WALL_H, BOUND_TOP, -HALF_Z, HALF_Z)
	bound(HALF_X, outX, WALL_H, BOUND_TOP, -HALF_Z, HALF_Z)
	bound(-outX, outX, BOUND_TOP, BOUND_TOP + WALL_T, -outZ, outZ)
end

----------------------------------------------------------------------
-- Gameplay parts
----------------------------------------------------------------------
local function buildMarkers(template: Model)
	local pads = folder(template, "Pads")
	local spawnAt = at(SPAWN_X, -0.2, 0).Position
	marker(pads, "TutorialSpawn", CFrame.lookAt(spawnAt, spawnAt + Vector3.xAxis), V3(6, 0.4, 6), "TutorialSpawn")

	local exit = marker(pads, "LobbyReturnPad", at(EXIT_PAD_X, 0.2, DOOR_Z), V3(8, 0.4, 8), "ModePortal")
	exit:SetAttribute("TargetArenaId", "Lobby")
	exit:SetAttribute("ModeLabel", "door.back_to_lobby")
	-- Flat over the door and half size: the hub's turning sign filled the view
	-- behind the letters.
	exit:SetAttribute("SignMount", V3(-1.6, 0, 0))
	exit:SetAttribute("SignHeight", 17.3)
	exit:SetAttribute("SignScale", 0.5)

	local zones = folder(template, "LetterZones")
	for _, entry in LETTERS do
		local zone = marker(zones, "Letter_" .. entry.letter, at(0, LETTER_Y, entry.z), V3(2, 1, 2), "BlockSpawnVolume")
		zone.CanQuery = false
		zone.CanTouch = false
		zone:SetAttribute("LetterTable", "Letter_" .. entry.letter)
		zone:SetAttribute("ColorOnly", "red")
		zone:SetAttribute("BlockQuota", 1)
	end

	local dummy = lobbyDummy:Clone()
	dummy.Name = "TargetDummy"
	dummy:SetAttribute("ArenaId", ARENA_ID)
	local feet = at(DUMMY_X, DUMMY_PIVOT_Y, 0).Position
	dummy:PivotTo(CFrame.lookAt(feet, feet - Vector3.xAxis))
	dummy.Parent = template
end

----------------------------------------------------------------------
-- Floor paint
----------------------------------------------------------------------
local function buildCourt(parent: Instance)
	local function paint(role: string, name: string, x0, x1, z0, z1, top: number)
		box(parent, role, name, x0, x1, top - 0.2, top, z0, z1)
	end
	-- run-off border, then the boundary line inside it
	local bx, bz = HALF_X - 3, HALF_Z - 3
	paint("GymRunoff", "Runoff_N", -HALF_X, HALF_X, bz, HALF_Z, 0.05)
	paint("GymRunoff", "Runoff_S", -HALF_X, HALF_X, -HALF_Z, -bz, 0.05)
	paint("GymRunoff", "Runoff_W", -HALF_X, -bx, -bz, bz, 0.05)
	paint("GymRunoff", "Runoff_E", bx, HALF_X, -bz, bz, 0.05)
	paint("GymLine", "Boundary_N", -bx, bx, bz - 0.4, bz, 0.1)
	paint("GymLine", "Boundary_S", -bx, bx, -bz, -bz + 0.4, 0.1)
	paint("GymLine", "Boundary_W", -bx, -bx + 0.4, -bz + 0.4, bz - 0.4, 0.1)
	paint("GymLine", "Boundary_E", bx - 0.4, bx, -bz + 0.4, bz - 0.4, 0.1)
	-- the strip the letters hang over
	paint("GymLine", "Key_Line", -3.4, 3.4, -12.4, 12.4, 0.1)
	paint("GymPaint", "Key", -3, 3, -12, 12, 0.15)
	-- where to stand for the exit
	paint("GymLine", "Exit_Line", 22, HALF_X, DOOR_Z - DOOR_HALF - 0.4, DOOR_Z + DOOR_HALF + 0.4, 0.15)
	paint("GymPaint", "Exit_Mat", 22.5, HALF_X, DOOR_Z - DOOR_HALF + 0.1, DOOR_Z + DOOR_HALF - 0.1, 0.2)
end

----------------------------------------------------------------------
-- Walls
----------------------------------------------------------------------
-- Skirting, wainscot, rail and cap along one stretch of wall. `inward` points
-- from the wall into the room; (x, z) is on the wall's inner face.
local function trim(parent: Instance, name: string, x: number, z: number, length: number, inward: Vector3)
	local alongX = inward.X == 0
	local function strip(piece: string, role: string, y: number, height: number, thick: number, off: number)
		local cx, cz = x + inward.X * off, z + inward.Z * off
		local hx, hz = (if alongX then length else thick) / 2, (if alongX then thick else length) / 2
		box(parent, role, name .. "_" .. piece, cx - hx, cx + hx, y - height / 2, y + height / 2, cz - hz, cz + hz)
	end
	strip("Skirting", "GymTimberDark", 0.45, 0.9, 0.3, 0.15)
	strip("Wainscot", "GymWainscot", 3.25, 4.7, 0.2, 0.1)
	strip("Rail", "GymTimber", 5.9, 0.6, 0.4, 0.2)
end

local function buildWalls(parent: Instance)
	local doorS, doorN = DOOR_Z - DOOR_HALF, DOOR_Z + DOOR_HALF
	trim(parent, "North", 0, HALF_Z, HALF_X * 2, -Vector3.zAxis)
	trim(parent, "South", 0, -HALF_Z, HALF_X * 2, Vector3.zAxis)
	trim(parent, "West", -HALF_X, 0, HALF_Z * 2, Vector3.xAxis)
	trim(parent, "EastA", HALF_X, (doorS - HALF_Z) / 2, doorS + HALF_Z, -Vector3.xAxis)
	trim(parent, "EastB", HALF_X, (doorN + HALF_Z) / 2, HALF_Z - doorN, -Vector3.xAxis)

	local capY0, capY1 = WALL_H - 0.05, WALL_H + 0.8
	local outX, outZ = HALF_X + WALL_T + 0.3, HALF_Z + WALL_T + 0.3
	box(parent, "GymTimber", "Cap_N", -outX, outX, capY0, capY1, HALF_Z - 0.3, outZ)
	box(parent, "GymTimber", "Cap_S", -outX, outX, capY0, capY1, -outZ, -HALF_Z + 0.3)
	box(parent, "GymTimber", "Cap_W", -outX, -HALF_X + 0.3, capY0, capY1, -HALF_Z + 0.3, HALF_Z - 0.3)
	box(parent, "GymTimber", "Cap_E", HALF_X - 0.3, outX, capY0, capY1, -HALF_Z + 0.3, HALF_Z - 0.3)

	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local x, z = sx * (HALF_X - 0.5), sz * (HALF_Z - 0.5)
			box(parent, "GymTimber", "CornerPost", x - 0.55, x + 0.55, 0, capY0 + 0.02, z - 0.55, z + 0.55)
		end
	end

	-- high windows on both long walls, ribs between them
	for _, s in { -1, 1 } do
		local function layer(role: string, name: string, x0, x1, y0, y1, depth: number)
			local a, b = s * HALF_Z, s * (HALF_Z - depth)
			box(parent, role, name, x0, x1, y0, y1, math.min(a, b), math.max(a, b))
		end
		for _, x in { -14, 2, 18 } do
			layer("GymTimber", "WindowFrame", x - 4, x + 4, 8.5, 13.5, 0.2)
			layer("Crystal", "WindowGlass", x - 3.5, x + 3.5, 9, 13, 0.3)
			layer("GymTimber", "Mullion", x - 0.2, x + 0.2, 9, 13, 0.4)
			layer("GymTimber", "Sill", x - 4.4, x + 4.4, 8, 8.6, 0.6)
		end
		for _, x in { -6, 10 } do
			layer("GymTimber", "Rib", x - 0.6, x + 0.6, 0, WALL_H - 0.05, 0.5)
		end
	end
end

----------------------------------------------------------------------
-- The exit
----------------------------------------------------------------------
local function buildExit(parent: Instance)
	local doorS, doorN = DOOR_Z - DOOR_HALF, DOOR_Z + DOOR_HALF
	local face = HALF_X
	-- navy surround standing proud of the wall
	box(parent, "GymPaint", "Jamb_S", face - 0.9, face + 0.1, 0, DOOR_H, doorS - 1.4, doorS + 0.02)
	box(parent, "GymPaint", "Jamb_N", face - 0.9, face + 0.1, 0, DOOR_H, doorN - 0.02, doorN + 1.4)
	box(parent, "GymPaint", "Head", face - 1.1, face + 0.1, DOOR_H - 0.02, DOOR_H + 2, doorS - 1.7, doorN + 1.7)
	box(parent, "GymTimber", "HeadCap", face - 1.4, face + 0.1, DOOR_H + 1.95, DOOR_H + 2.6, doorS - 2.1, doorN + 2.1)
	-- a shut pale door at the back with light round it: the hub's "way in"
	local back = ALCOVE_END
	box(parent, "GymPaint", "Backing", back - 0.2, back, 0, DOOR_H + 1, doorS, doorN)
	box(parent, "GymDoor", "Leaf", back - 0.6, back - 0.15, 0.2, 10.4, doorS + 1.2, doorN - 1.2)
	box(parent, "GateSeam", "Seam_S", back - 0.45, back - 0.15, 0.2, 11.2, doorS + 0.4, doorS + 0.9)
	box(parent, "GateSeam", "Seam_N", back - 0.45, back - 0.15, 0.2, 11.2, doorN - 0.9, doorN - 0.4)
	box(parent, "GateSeam", "Seam_Top", back - 0.45, back - 0.15, 10.7, 11.2, doorS + 0.88, doorN - 0.88)
	box(parent, "GymSteel", "PushBar", back - 0.95, back - 0.55, 4.6, 5.3, DOOR_Z - 2.4, DOOR_Z + 2.4)
	box(parent, "GymPaint", "Window", back - 0.7, back - 0.5, 6.6, 9.2, DOOR_Z - 1, DOOR_Z + 1)
	-- a lamp strip over the doorway, seen from across the room
	box(parent, "GateSeam", "DoorLight", face - 1.25, face - 1, DOOR_H + 0.7, DOOR_H + 1.3, DOOR_Z - 3, DOOR_Z + 3)
end

----------------------------------------------------------------------
-- The dummy's station: a crash mat and a weighted base, as in the lobby
----------------------------------------------------------------------
local function buildStation(parent: Instance)
	local x, h = DUMMY_X, 4.5
	local body = box(parent, "GymPaint", "Mat", x - h, x + h, 0, 1.15, -h, h)
	body.CanCollide = true
	body.CanQuery = true
	box(parent, "GymPaint", "MatTop", x - h + 0.35, x + h - 0.35, 1.1, 1.38, -h + 0.35, h - 0.35, ART.shade("GymPaint", 0.06))
	for _, s in { -1, 1 } do
		local e = h - 0.6
		box(parent, "GymLine", "Piping_Side", x - e, x + e, 1.3, 1.45, s * e - 0.15, s * e + 0.15)
		box(parent, "GymLine", "Piping_End", x + s * e - 0.15, x + s * e + 0.15, 1.3, 1.45, -e + 0.15, e - 0.15)
		for _, sz in { -1, 1 } do
			-- wrapped down the sides, just proud of the mat's top
			local cx, cz = x + s * (h - 0.6), sz * (h - 0.6)
			box(parent, "GymWainscot", "CornerPatch", cx - 0.68, cx + 0.68, 0.05, 1.42, cz - 0.68, cz + 0.68)
		end
	end
	post(parent, "GymSteel", "Weight", 4.4, 1.4, 2.2, x, 0)
	post(parent, "GymWainscot", "Ring", 3.6, 2.15, 2.5, x, 0)
	post(parent, "GymSteel", "Dome", 2.6, 2.45, 2.8, x, 0)
	post(parent, "GymSteelLight", "Post", 0.8, 2.75, 3.25, x, 0)
	box(parent, "GymSteel", "FootPlate", x - 0.9, x + 0.9, 3.2, 3.48, -1.3, 1.3)
end

----------------------------------------------------------------------
-- Quiet dressing at the back of the room, away from what matters
----------------------------------------------------------------------
local function buildProps(parent: Instance)
	-- wall bars on the left wall beside the spawn
	local wallZ = -HALF_Z
	for _, x in { -24, -20, -16 } do
		box(parent, "GymTimber", "Bar_Upright", x - 0.25, x + 0.25, 0, 11, wallZ, wallZ + 1)
	end
	for i = 1, 8 do
		local y = 1.2 * i + 0.4
		box(parent, "GymTimberDark", "Bar_Rung", -23.9, -16.1, y, y + 0.3, wallZ + 0.6, wallZ + 0.9)
	end
	-- a rack of balls in the back right corner
	local x0, x1, z0, z1 = -26.4, -19.6, 16.2, 19.2
	for _, x in { x0, x1 - 0.3 } do
		for _, z in { z0, z1 - 0.3 } do
			box(parent, "GymSteel", "Rack_Leg", x, x + 0.3, 0, 3.4, z, z + 0.3)
		end
	end
	box(parent, "GymSteel", "Rack_Shelf", x0, x1, 1.2, 1.45, z0, z1)
	for i, role in { "GymWainscot", "GymPaint", "GymWainscot" } do
		ball(parent, role, "Ball", 2.1, x0 + 1.2 + (i - 1) * 2.2, 2.45, (z0 + z1) / 2)
	end
	local proxy = box(parent, "GymSteel", "Rack_Collider", x0, x1, 0, 3.5, z0, z1)
	proxy.Transparency = 1
	proxy.CanCollide = true
	proxy.CanQuery = true
end

----------------------------------------------------------------------
-- The open roof
----------------------------------------------------------------------
local function buildRoof(parent: Instance)
	local postZ = HALF_Z + WALL_T / 2
	for _, x in TRUSS_X do
		box(parent, "GymTimber", "Truss", x - 0.4, x + 0.4, TRUSS_Y - 0.6, TRUSS_Y + 0.6, -HALF_Z - WALL_T, HALF_Z + WALL_T)
		for _, s in { -1, 1 } do
			local z = s * postZ
			box(parent, "GymTimber", "TrussPost", x - 0.5, x + 0.5, WALL_H + 0.75, TRUSS_Y - 0.55, z - 0.5, z + 0.5)
		end
		if LAMP_TRUSS[x] then
			for _, z in LAMP_Z do
				box(parent, "GymTimberDark", "LampCord", x - 0.1, x + 0.1, TRUSS_Y - 3, TRUSS_Y - 0.55, z - 0.1, z + 0.1)
				post(parent, "GymLampShade", "LampShade", 2.8, TRUSS_Y - 3.8, TRUSS_Y - 2.95, x, z)
				local glow = post(parent, "GymLamp", "LampGlow", 2.2, TRUSS_Y - 4.05, TRUSS_Y - 3.75, x, z)
				local light = Instance.new("PointLight")
				light.Color = Color3.new(1, 0.886, 0.667)
				light.Range = LAMP_RANGE
				light.Brightness = LAMP_BRIGHTNESS
				light.Shadows = false
				light.Parent = glow
			end
		end
	end
end

ART.run("Tutorial room template", function()
	local old = templates:FindFirstChild("Tutorial")
	if old then
		old:Destroy()
	end
	local template = Instance.new("Model")
	template.Name = "Tutorial"
	template:SetAttribute("Mode", MODE)
	template:SetAttribute("ArenaId", ARENA_ID)
	CollectionService:AddTag(template, "ArenaSlot")

	buildShell(folder(template, "Shell"))
	buildMarkers(template)
	local dressing = folder(template, "Dressing")
	buildCourt(folder(dressing, "Court"))
	buildWalls(folder(dressing, "Walls"))
	buildExit(folder(dressing, "Exit"))
	buildStation(folder(dressing, "Station"))
	buildProps(folder(dressing, "Props"))
	buildRoof(folder(dressing, "Roof"))

	template.WorldPivot = PIVOT
	template.Parent = templates
end)

return "Tutorial template built at " .. tostring(PIVOT.Position)
