-- Bot duel arena: the layout and its shell ("Face-Off", chosen by the user
-- 2026-12-31).
--
-- Rebuilds ServerStorage.ArenaTemplates.BotDuel at 200 x 140 (it was 136 x 96):
-- both sides start 80 studs apart in the open, facing each other, with cover a
-- short run away. The numbers below are the layout; every offset is from the
-- template's pivot, human side at -X, and everything but the exit is mirrored.
--
-- What it makes from scratch: the shell, the cover boxes, the pads, the letter
-- zones, the wall trim and the roof. What it only moves: the signs, the doorway
-- and the court lines, which were authored in Studio.
-- The first run keeps the arena it replaces as ServerStorage.<BACKUP_NAME>.
--
-- Run this file, then botduel/cover.luau, which dresses the cover and the pads,
-- then greybox/bounds.luau (the invisible walls over these ones), then
-- botduel/preview.luau. `BotDuelConstants` (home zones, goal limits,
-- waypoints) and the playtest bot's DUEL_SPOTS describe this layout: change them
-- together. Test: `bot_duel_layout_fits_the_bot`.
--
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("botduel/arena.luau")
local ServerStorage = game:GetService("ServerStorage")

local ART = require(ServerStorage.LevelArtPrelude:Clone())

local V3 = Vector3.new
local BACKUP_NAME = "BotDuel_Backup_136x96_2026-12-31"

----------------------------------------------------------------------
-- The layout
----------------------------------------------------------------------
local WIDTH, DEPTH = 200, 140 -- inner floor, X and Z
local WALL_H, WALL_T = 16, 2
local SPAWN_X = 40

-- Mirrored to all four quarters, or over one axis for a zero.
local COVER = {
	{ name = "Screen", x = 44, z = 18, size = V3(4, 8, 16) }, -- the opening's cover
	{ name = "Pillar", x = 18, z = 32, size = V3(4, 8, 14) },
	{ name = "Lane", x = 0, z = 52, size = V3(16, 8, 4) },
	-- Two with a gap: behind the bot at the start there must be pale wall. In
	-- front of a slate cabinet its grey body could hardly be seen.
	{ name = "Back", x = 76, z = 17, size = V3(4, 8, 14) },
	{ name = "Corner", x = 64, z = 48, size = V3(14, 8, 4) },
}
local ZONE_Y = 12.5 -- bodies pass underneath
local ZONES = {
	{ name = "Zone_Home", x = 82, z = 40, size = V3(14, 4, 24), letters = "Common", quota = 2, home = true },
	{ name = "Zone_Side", x = 38, z = 44, size = V3(16, 4, 14), letters = "Standard", quota = 2 },
	{ name = "Zone_Lane", x = 0, z = 36, size = V3(20, 4, 12), letters = "Standard", quota = 2 },
	{ name = "Zone_Centre", x = 0, z = 0, size = V3(16, 4, 16), letters = "Premium", quota = 2 },
}
-- The exit: a walled alcove off the west wall.
local DOOR_Z, DOOR_W, ALCOVE_D = -38, 16, 20
local DEATH_ZONE = V3(320, 20, 240)

-- Roof: high enough that a lobbed bomb (about 25 up) passes under it.
local TRUSS_Y = 38
local TRUSS_X = { -75, -25, 25, 75 }
local LAMP_Z = { -34, 34 }
local LAMP_RANGE, LAMP_BRIGHTNESS = 52, 0.6

----------------------------------------------------------------------

local templates = assert(ServerStorage:FindFirstChild("ArenaTemplates"), "ServerStorage.ArenaTemplates is missing")
local template = assert(templates:FindFirstChild("BotDuel"), "ServerStorage.ArenaTemplates.BotDuel is missing")
local pivot: CFrame = template:GetPivot()
local halfW, halfD = WIDTH / 2, DEPTH / 2

local function at(x: number, y: number, z: number): CFrame
	return pivot * CFrame.new(x, y, z)
end

local function put(parent: Instance, name: string, role: string, x: number, y: number, z: number, size: Vector3): BasePart
	return ART.prim(parent, { role = role, name = name, size = size, cf = at(x, y, z), shadow = false })
end

-- The quarter names: H(uman) or B(ot) by X, N or S by Z.
local function mirrored(entry: any, each: (name: string, x: number, z: number) -> ())
	for _, sx in if entry.x == 0 then { 1 } else { -1, 1 } do
		for _, sz in if entry.z == 0 then { 1 } else { -1, 1 } do
			local side = if entry.x == 0 then "" elseif sx < 0 then "Human" else "Bot"
			local half = if entry.z == 0 then "" elseif sz < 0 then "S" else "N"
			local suffix = side .. half
			each(entry.name .. (if suffix == "" then "" else "_" .. suffix), sx * entry.x, sz * entry.z)
		end
	end
end

local function sample(folder: string): BasePart
	local part = template[folder]:FindFirstChildWhichIsA("BasePart"):Clone()
	part:ClearAllChildren()
	return part
end

local function buildShell(arenaId: string)
	local shell = template.Shell
	shell:ClearAllChildren()
	local function solid(name: string, role: string, x: number, y: number, z: number, size: Vector3): BasePart
		local part = ART.prim(shell, { role = role, name = name, size = size, cf = at(x, y, z), collide = true })
		part:SetAttribute("ArenaId", arenaId)
		return part
	end
	local midH = WALL_H / 2
	local wallX, wallZ = halfW + WALL_T / 2, halfD + WALL_T / 2
	local floor = solid("Floor", "GymFloor", 0, -1, 0, V3(WIDTH, 2, DEPTH))
	for name, sign in { Wall_North = 1, Wall_South = -1 } do
		solid(name, "GymWall", 0, midH, sign * wallZ, V3(WIDTH + WALL_T * 2, WALL_H, WALL_T))
	end
	solid("Wall_East", "GymWall", wallX, midH, 0, V3(WALL_T, WALL_H, DEPTH))
	-- The west wall in two pieces, with the doorway between them.
	local doorN, doorS = DOOR_Z + DOOR_W / 2, DOOR_Z - DOOR_W / 2
	solid("Wall_West_A", "GymWall", -wallX, midH, (halfD + doorN) / 2, V3(WALL_T, WALL_H, halfD - doorN))
	solid("Wall_West_B", "GymWall", -wallX, midH, (doorS - halfD) / 2, V3(WALL_T, WALL_H, doorS + halfD))
	local alcoveX = -(halfW + WALL_T + ALCOVE_D / 2)
	local alcoveL = ALCOVE_D + WALL_T
	solid("Alcove_Floor", "GymFloor", alcoveX + WALL_T / 2, -1, DOOR_Z, V3(alcoveL, 2, DOOR_W))
	solid("Alcove_Wall_West", "GymWall", -(halfW + WALL_T * 1.5 + ALCOVE_D), midH, DOOR_Z, V3(WALL_T, WALL_H, DOOR_W + WALL_T * 2))
	solid("Alcove_Wall_North", "GymWall", alcoveX, midH, doorN + WALL_T / 2, V3(alcoveL, WALL_H, WALL_T))
	solid("Alcove_Wall_South", "GymWall", alcoveX, midH, doorS - WALL_T / 2, V3(alcoveL, WALL_H, WALL_T))
	return floor
end

local function buildCover()
	local source = sample("Cover")
	template.Cover:ClearAllChildren()
	for _, entry in COVER do
		mirrored(entry, function(name, x, z)
			local box = source:Clone()
			box.Name = name
			box.Size = entry.size
			box.CFrame = at(x, entry.size.Y / 2, z)
			box.Parent = template.Cover
		end)
	end
end

local function buildZones()
	local source = sample("LetterZones")
	template.LetterZones:ClearAllChildren()
	for _, entry in ZONES do
		mirrored(entry, function(name, x, z)
			local zone = source:Clone()
			zone.Name = name
			zone.Size = entry.size
			zone.CFrame = at(x, ZONE_Y, z)
			zone:SetAttribute("LetterTable", entry.letters)
			zone:SetAttribute("BlockQuota", entry.quota)
			zone:SetAttribute("HomeOf", if not entry.home then nil elseif x < 0 then "Human" else "Bot")
			zone.Parent = template.LetterZones
		end)
	end
end

-- One pad a side, face to face. The pads keep their tags and attributes.
local function placePads()
	local pads = template.Pads
	local spare = pads:FindFirstChild("HumanSpawn_2")
	if spare then
		spare:Destroy()
	end
	local padY = pads.BotSpawn.Size.Y / 2
	local human, bot = at(-SPAWN_X, padY, 0), at(SPAWN_X, padY, 0)
	pads.HumanSpawn_1.CFrame = CFrame.lookAt(human.Position, bot.Position)
	pads.BotSpawn.CFrame = CFrame.lookAt(bot.Position, human.Position)
	pads.LobbyReturnPad.CFrame = at(-(halfW + WALL_T * 2 + ALCOVE_D / 2), padY, DOOR_Z)
end

-- Skirting, wainscot, rail and cap along one stretch of wall. `inward` points
-- from the wall into the room.
local function trim(parent: Instance, name: string, x: number, z: number, length: number, inward: Vector3)
	local alongX = inward.X == 0
	local function strip(piece: string, role: string, y: number, height: number, thick: number, off: number)
		put(parent, name .. "_" .. piece, role, x + inward.X * off, y, z + inward.Z * off,
			if alongX then V3(length, height, thick) else V3(thick, height, length))
	end
	strip("Skirting", "GymTimberDark", 0.45, 0.9, 0.3, 0.15)
	strip("Wainscot", "GymWainscot", 3.25, 4.7, 0.2, 0.1)
	strip("Rail", "GymTimber", 5.9, 0.6, 0.4, 0.2)
	strip("Cap", "GymTimber", WALL_H + 0.4, 0.8, 2.6, -WALL_T / 2)
end

local function buildTrim()
	local walls = template.Dressing.Walls
	walls:ClearAllChildren()
	local doorN, doorS = DOOR_Z + DOOR_W / 2, DOOR_Z - DOOR_W / 2
	local west = -(halfW + WALL_T)
	trim(walls, "North", 0, halfD, WIDTH, -Vector3.zAxis)
	trim(walls, "South", 0, -halfD, WIDTH, Vector3.zAxis)
	trim(walls, "East", halfW, 0, DEPTH, -Vector3.xAxis)
	trim(walls, "WestA", -halfW, (halfD + doorN) / 2, halfD - doorN, Vector3.xAxis)
	trim(walls, "WestB", -halfW, (doorS - halfD) / 2, doorS + halfD, Vector3.xAxis)
	trim(walls, "AlcoveWest", west - ALCOVE_D, DOOR_Z, DOOR_W, Vector3.xAxis)
	trim(walls, "AlcoveNorth", west - ALCOVE_D / 2, doorN, ALCOVE_D, -Vector3.zAxis)
	trim(walls, "AlcoveSouth", west - ALCOVE_D / 2, doorS, ALCOVE_D, Vector3.zAxis)

	local midH = WALL_H / 2
	for _, x in TRUSS_X do
		put(walls, "Rib_N", "GymTimber", x, midH, halfD - 0.25, V3(1.2, WALL_H, 0.5))
		put(walls, "Rib_S", "GymTimber", x, midH, -halfD + 0.25, V3(1.2, WALL_H, 0.5))
	end
	for _, z in { -58, 0, 34 } do
		put(walls, "Rib_E", "GymTimber", halfW - 0.25, midH, z, V3(0.5, WALL_H, 1.2))
		put(walls, "Rib_W", "GymTimber", -halfW + 0.25, midH, z, V3(0.5, WALL_H, 1.2))
	end
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			put(walls, "CornerPost", "GymTimber", sx * (halfW - 0.5), midH, sz * (halfD - 0.5), V3(1, WALL_H, 1))
		end
	end
	local plinthX, plinthZ = halfW + WALL_T / 2, halfD + WALL_T / 2
	put(walls, "Plinth_N", "GymTimberDark", 0, -1.5, plinthZ, V3(WIDTH + WALL_T * 2, 3, WALL_T))
	put(walls, "Plinth_S", "GymTimberDark", 0, -1.5, -plinthZ, V3(WIDTH + WALL_T * 2, 3, WALL_T))
	put(walls, "Plinth_E", "GymTimberDark", plinthX, -1.5, 0, V3(WALL_T, 3, DEPTH))
	put(walls, "Plinth_W", "GymTimberDark", -plinthX, -1.5, (halfD + doorN) / 2, V3(WALL_T, 3, halfD - doorN))
end

local function buildRoof()
	local roof = template.Dressing.Roof
	roof:ClearAllChildren()
	local postBottom = WALL_H + 0.8
	local postZ = halfD + WALL_T / 2
	for _, x in TRUSS_X do
		put(roof, "Truss", "GymTimber", x, TRUSS_Y, 0, V3(0.8, 1.2, DEPTH + WALL_T * 2))
		for _, z in { -postZ, postZ } do
			put(roof, "TrussPost", "GymTimber", x, (postBottom + TRUSS_Y - 0.6) / 2, z, V3(1, TRUSS_Y - 0.6 - postBottom, 1))
		end
		for _, z in LAMP_Z do
			put(roof, "LampCord", "GymTimberDark", x, TRUSS_Y - 1.8, z, V3(0.2, 2.4, 0.2))
			-- Cylinders lie along X: stood up, as the old lamps were.
			local up = CFrame.Angles(0, 0, math.pi / 2)
			ART.prim(roof, { role = "GymLampShade", name = "LampShade", shape = "Cylinder", shadow = false,
				size = V3(0.8, 2.8, 2.8), cf = at(x, TRUSS_Y - 3.4, z) * up })
			local glow = ART.prim(roof, { role = "GymLamp", name = "LampGlow", shape = "Cylinder", shadow = false,
				size = V3(0.3, 2.2, 2.2), cf = at(x, TRUSS_Y - 3.9, z) * up })
			local light = Instance.new("PointLight")
			light.Color = Color3.new(1, 0.886, 0.667)
			light.Range = LAMP_RANGE
			light.Brightness = LAMP_BRIGHTNESS
			light.Parent = glow
		end
	end
end

-- Signs and doorway follow the walls they hang on, by how far those moved.
local function moveAuthored(dx: number, dz: number)
	local function shift(part: Instance, by: Vector3)
		if part:IsA("BasePart") then
			part.CFrame = part.CFrame + pivot:VectorToWorldSpace(by)
		end
	end
	for _, part in template.Dressing.Signs:GetChildren() do
		local wall = part.Name:match("^(%a+)_")
		shift(part, if wall == "East" then V3(dx, 0, 0)
			elseif wall == "West" then V3(-dx, 0, 0)
			elseif wall == "North" then V3(0, 0, dz)
			else V3(0, 0, -dz))
	end
	for _, part in template.Dressing.Doorway:GetChildren() do
		shift(part, V3(-dx, 0, 0))
	end
end

ART.run("Bot duel arena: Face-Off layout", function()
	if not ServerStorage:FindFirstChild(BACKUP_NAME) then
		local backup = template:Clone()
		backup.Name = BACKUP_NAME
		backup.Parent = ServerStorage
	end
	local oldFloor: Vector3 = template.Shell.Floor.Size
	moveAuthored((WIDTH - oldFloor.X) / 2, (DEPTH - oldFloor.Z) / 2)
	local floor = buildShell(template:GetAttribute("ArenaId"))
	template.Dressing.CourtLines.Adornee = floor
	buildCover()
	buildZones()
	placePads()
	buildTrim()
	buildRoof()
	template.DeathZone.Size = DEATH_ZONE
	template:PivotTo(pivot)
end)

return string.format("Bot duel arena: %d x %d, %d cover, %d letter zones; pivot kept: %s",
	WIDTH, DEPTH, #template.Cover:GetChildren(), #template.LetterZones:GetChildren(),
	tostring(template:GetPivot() == pivot))
