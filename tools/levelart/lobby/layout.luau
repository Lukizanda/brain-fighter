-- Lobby layout: the hub's GAMEPLAY parts (2026-12-25).
--
-- Not art. This file arranges the parts the game reads in Workspace.Lobby:
-- floor and walls (collision), the three portals, the spawn pads, the two
-- practice bays of letters and the two training dummies. It moves and resizes
-- the parts that are already there, so every tag and attribute the game wrote
-- or reads stays on them, and creates only what is missing (the second bay,
-- the second dummy and its plinth). A re-run puts everything back where this
-- file says, and makes every part visible again: the art passes in this
-- folder hide parts by setting Transparency = 1 and nothing else, so
-- "layout, then art" always rebuilds the lobby from the files.
--
-- The plan (user, 2026-12-25: rework the test layout; the hub items of
-- wiki/design/no-wait.md stage 7):
--   * a shorter hall, 174 x 140, east wall where it was
--   * the three doors in a row on the east wall, facing the spawn:
--     Duel (south), Boss Fight (middle, straight ahead), Bot Duel (north)
--     (user, 2027-01-01: the boss door is the middle one)
--   * spawns in the middle of the hall, about 100 studs from the doors,
--     facing them
--   * two practice bays of 12 letters each side of a clear middle aisle
--   * a dummy between each pair of doors
--   * the Boss Fight door leads to the gym island (IslandReview); the
--     temporary walk-through pad is removed
--
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("lobby/layout.luau")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

local V3 = Vector3.new

local FLOOR_TOP = 203

-- The shell. X runs west (-) to east (+); the doors are on the east wall.
local EAST_X = -530
local WEST_X = -704
local SOUTH_Z = -42
local NORTH_Z = 98
local MID_X = (EAST_X + WEST_X) / 2
local MID_Z = (SOUTH_Z + NORTH_Z) / 2
local LENGTH = EAST_X - WEST_X
local WIDTH = NORTH_Z - SOUTH_Z
local FLOOR_THICK = 2
local WALL_HEIGHT = 34
local WALL_THICK = 4
local PILLAR_SIZE = V3(10, 38, 10)

-- Doors: the pad's centre. All three share the Boss Fight door's facing.
local DOOR_X = -545
local DOORS = {
	{ model = "Portal_PvP", z = -14 },
	{ model = "Portal_PvE", z = 28 },
	{ model = "Portal_BotDuel", z = 70 },
}
local BOSS_PORTAL = "Portal_PvE"
local BOSS_TARGET_ARENA = "IslandReview"
local GLOW_TRANSPARENCY = 0.35
-- Where the game hangs each door's name, in studs over the pad: a banner
-- across the top of the door leaves, under the shape over the door. Checked
-- from the spawn in a playtest; higher up the trusses hide it.
local SIGN_HEIGHT = 20

-- Spawns, facing east. The SpawnLocation is the middle one.
local SPAWN_LOCATION = V3(-655, 0, 28)
local SPAWN_PADS = { V3(-655, 0, 16), V3(-655, 0, 40), V3(-665, 0, 22), V3(-665, 0, 34) }

-- Practice bays. A quota volume holds exactly that many letters.
local BAY_SIZE = V3(64, 16, 40)
local BAY_Y = 219 -- letters from 8 to 24 studs over the floor
local BAY_X = -622
local BAYS = {
	{ name = "BlockSpawnVolume_North", z = 64 },
	{ name = "BlockSpawnVolume_South", z = -8 },
}
local BAY_LETTERS = 12
local QUOTA_ATTRIBUTE = "BlockQuota"

-- Dummies: between the doors, in front of blank wall.
local DUMMY_X = -575
local DUMMIES = {
	{ name = "TargetDummy", plinth = "DummyPlinth", z = 4 },
	{ name = "TargetDummy_2", plinth = "DummyPlinth_2", z = 52 },
}

-- The dummies' look: a padded sparring dummy, navy body and pale head, so the
-- default grey rig does not read as a placeholder (user, 2026-12-25). The
-- colours are the gym palette's GymPaint and GymMat. Set on the BodyColors
-- object as well, because the Humanoid repaints the parts from it in play.
local DUMMY_BODY_COLOR = Color3.fromRGB(44, 58, 84)
local DUMMY_HEAD_COLOR = Color3.fromRGB(212, 200, 178)
local DUMMY_MATERIAL = Enum.Material.Fabric
local BODY_COLOR_PROPERTIES = {
	"TorsoColor3", "LeftArmColor3", "RightArmColor3", "LeftLegColor3", "RightLegColor3",
}
-- The seams, straps, chest target and face on top of that (user, 2027-01-02).
local padDummy = require(game.ServerStorage.LevelArtRun:Clone())("lobby/dummy.luau")

local TEMP_FOLDER = "TEMP_IslandWalkthrough"

local lobby = workspace:FindFirstChild("Lobby")
assert(lobby, "Workspace.Lobby is missing")

local notes: { string } = {}
local function note(text: string)
	table.insert(notes, text)
end

local function need(parent: Instance, name: string): Instance
	local found = parent:FindFirstChild(name)
	assert(found, parent:GetFullName() .. "." .. name .. " is missing")
	return found
end

local function show(part: BasePart, transparency: number?)
	part.Transparency = transparency or 0
end

local function run()
	-- Shell
	local floor = need(lobby, "Floor") :: BasePart
	floor.Size = V3(LENGTH, FLOOR_THICK, WIDTH)
	floor.Position = V3(MID_X, FLOOR_TOP - FLOOR_THICK / 2, MID_Z)
	show(floor)

	local wallY = FLOOR_TOP - 1 + WALL_HEIGHT / 2
	local walls = {
		Wall_North = { V3(LENGTH, WALL_HEIGHT, WALL_THICK), V3(MID_X, wallY, NORTH_Z) },
		Wall_South = { V3(LENGTH, WALL_HEIGHT, WALL_THICK), V3(MID_X, wallY, SOUTH_Z) },
		Wall_West = { V3(WALL_THICK, WALL_HEIGHT, WIDTH), V3(WEST_X, wallY, MID_Z) },
		Wall_East = { V3(WALL_THICK, WALL_HEIGHT, WIDTH), V3(EAST_X, wallY, MID_Z) },
	}
	for name, spec in walls do
		local wall = need(lobby, name) :: BasePart
		wall.Size = spec[1]
		wall.Position = spec[2]
		show(wall)
	end

	local pillars = {}
	for _, child in lobby:GetChildren() do
		if child.Name == "Pillar_Corner" and child:IsA("BasePart") then
			table.insert(pillars, child)
		end
	end
	assert(#pillars == 4, "expected 4 Pillar_Corner parts, found " .. #pillars)
	local pillarY = FLOOR_TOP - 1 + PILLAR_SIZE.Y / 2
	local corners = {
		V3(WEST_X, pillarY, SOUTH_Z),
		V3(WEST_X, pillarY, NORTH_Z),
		V3(EAST_X, pillarY, SOUTH_Z),
		V3(EAST_X, pillarY, NORTH_Z),
	}
	for index, pillar in pillars do
		pillar.Size = PILLAR_SIZE
		pillar.Position = corners[index]
		show(pillar)
	end

	-- Doors
	local facing = (need(need(lobby, BOSS_PORTAL), "Pad") :: BasePart).CFrame.Rotation
	for _, door in DOORS do
		local model = need(lobby, door.model) :: Model
		local pad = need(model, "Pad") :: BasePart
		local wanted = CFrame.new(DOOR_X, pad.Position.Y, door.z) * facing
		model:PivotTo(wanted * pad.CFrame:Inverse() * model:GetPivot())
		pad:SetAttribute("SignHeight", SIGN_HEIGHT)
		for _, part in model:GetChildren() do
			if part:IsA("BasePart") then
				show(part, if part.Name == "Glow" then GLOW_TRANSPARENCY else 0)
			end
		end
	end
	local bossPad = need(need(lobby, BOSS_PORTAL), "Pad")
	if bossPad:GetAttribute("TargetArenaId") ~= BOSS_TARGET_ARENA then
		note("Boss Fight door: " .. tostring(bossPad:GetAttribute("TargetArenaId")) .. " -> " .. BOSS_TARGET_ARENA)
		bossPad:SetAttribute("TargetArenaId", BOSS_TARGET_ARENA)
	end

	-- Spawns
	local spawns = need(lobby, "Spawns")
	local function seat(part: BasePart, at: Vector3)
		-- Sunk flush with the floor: a hidden pad standing proud of it is an
		-- invisible ledge. SpawnManager adds its own height over the pad.
		local position = V3(at.X, FLOOR_TOP - part.Size.Y / 2, at.Z)
		part.CFrame = CFrame.lookAt(position, position + Vector3.xAxis)
		show(part)
	end
	seat(need(spawns, "LobbySpawnLocation") :: BasePart, SPAWN_LOCATION)
	for index, at in SPAWN_PADS do
		seat(need(spawns, "LobbySpawnPad_" .. index) :: BasePart, at)
	end

	-- Practice bays. The first run renames the one old volume.
	local old = lobby:FindFirstChild("BlockSpawnVolume")
	if old then
		old.Name = BAYS[1].name
		note("renamed BlockSpawnVolume -> " .. BAYS[1].name)
	end
	local firstBay = need(lobby, BAYS[1].name) :: BasePart
	for _, bay in BAYS do
		local volume = lobby:FindFirstChild(bay.name) :: BasePart?
		if not volume then
			volume = firstBay:Clone() -- carries the tag and ArenaId
			volume.Name = bay.name
			volume.Parent = lobby
			note("created " .. bay.name)
		end
		volume.Size = BAY_SIZE
		volume.CFrame = CFrame.new(BAY_X, BAY_Y, bay.z)
		volume:SetAttribute(QUOTA_ATTRIBUTE, BAY_LETTERS)
	end

	-- Dummies
	local firstDummy = need(lobby, DUMMIES[1].name) :: Model
	local firstPlinth = need(lobby, DUMMIES[1].plinth) :: BasePart
	local dummyOffset = firstDummy:GetPivot().Position - firstPlinth.Position
	for _, def in DUMMIES do
		local dummy = lobby:FindFirstChild(def.name) :: Model?
		if not dummy then
			dummy = firstDummy:Clone() -- carries the tags and attributes
			dummy.Name = def.name
			dummy.Parent = lobby
			note("created " .. def.name)
		end
		local plinth = lobby:FindFirstChild(def.plinth) :: BasePart?
		if not plinth then
			plinth = firstPlinth:Clone()
			plinth.Name = def.plinth
			plinth.Parent = lobby
			note("created " .. def.plinth)
		end
		plinth.Position = V3(DUMMY_X, plinth.Position.Y, def.z)
		show(plinth)
		-- Facing west, toward the spawn.
		local at = plinth.Position + dummyOffset
		dummy:PivotTo(CFrame.lookAt(at, at - Vector3.xAxis))
		for _, part in dummy:GetChildren() do
			if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
				part.Color = if part.Name == "Head" then DUMMY_HEAD_COLOR else DUMMY_BODY_COLOR
				part.Material = DUMMY_MATERIAL
			end
		end
		local bodyColors = dummy:FindFirstChildOfClass("BodyColors")
		if bodyColors then
			bodyColors.HeadColor3 = DUMMY_HEAD_COLOR
			for _, property in BODY_COLOR_PROPERTIES do
				(bodyColors :: any)[property] = DUMMY_BODY_COLOR
			end
		end
		padDummy(dummy)
	end

	-- The temporary pad to the island, and its arrival point
	local temp = workspace:FindFirstChild(TEMP_FOLDER)
	if temp then
		temp:Destroy()
		note("removed Workspace." .. TEMP_FOLDER)
	end
end

local recording = ChangeHistoryService:TryBeginRecording("Lobby layout")
local ok, err = pcall(run)
if recording then
	ChangeHistoryService:FinishRecording(
		recording,
		if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
	)
end
assert(ok, err)

-- The fourth door, on the south wall, has a file of its own (portal parts and
-- art), so it can be applied without this one.
note(require(game.ServerStorage.LevelArtRun:Clone())("lobby/tutorial_door.luau"))

-- Report: what a reader needs to check the result without opening Studio.
local lines = { "Lobby layout applied" }
for _, text in notes do
	table.insert(lines, "  " .. text)
end
local function at(part: BasePart): string
	return string.format("(%.1f, %.1f, %.1f)", part.Position.X, part.Position.Y, part.Position.Z)
end
table.insert(lines, string.format("hall %d x %d, x %d..%d, z %d..%d", LENGTH, WIDTH, WEST_X, EAST_X, SOUTH_Z, NORTH_Z))
for _, door in DOORS do
	local pad = lobby[door.model].Pad
	table.insert(lines, string.format(
		"%s pad %s label '%s' -> %s%s",
		door.model, at(pad), tostring(pad:GetAttribute("ModeLabel")),
		tostring(pad:GetAttribute("TargetArenaId")), tostring(pad:GetAttribute("TargetMode") or "")
	))
end
local spawnLocation = lobby.Spawns.LobbySpawnLocation
table.insert(lines, string.format(
	"spawn %s facing (%.0f, %.0f, %.0f), %.0f studs from the middle door's pad",
	at(spawnLocation), spawnLocation.CFrame.LookVector.X, spawnLocation.CFrame.LookVector.Y,
	spawnLocation.CFrame.LookVector.Z, (lobby.Portal_BotDuel.Pad.Position - spawnLocation.Position).Magnitude
))
for _, bay in BAYS do
	local volume = lobby[bay.name]
	table.insert(lines, string.format("%s %s quota %s", bay.name, at(volume), tostring(volume:GetAttribute(QUOTA_ATTRIBUTE))))
end
for _, def in DUMMIES do
	local pivot = lobby[def.name]:GetPivot()
	table.insert(lines, string.format(
		"%s (%.1f, %.1f, %.1f) facing (%.0f, %.0f)",
		def.name, pivot.Position.X, pivot.Position.Y, pivot.Position.Z, pivot.LookVector.X, pivot.LookVector.Z
	))
end
return table.concat(lines, "\n")
