-- Checks the tutorial room and its hub door against the contract in
-- wiki/design/tutorial.md. Read-only. "problems: 0" is the done condition.
--
-- Self-contained: it can also be pasted into the command bar.
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("tutorial/check.luau")
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local V3 = Vector3.new
local ARENA_ID = "Template:Tutorial"
local PART_BUDGET = 250
local PANEL_RANGE = 22
local EYE_HEIGHT = 5
local ARENA_TAGS = { "ArenaSlot", "TutorialSpawn", "BlockSpawnVolume", "DeathZone", "ModePortal" }
local LETTER_Z = { F = -9, I = -3, R = 3, E = 9 }

local problems: { string } = {}
local facts: { string } = {}
local function expect(ok: any, text: string)
	if not ok then
		table.insert(problems, text)
	end
end
local function fact(text: string)
	table.insert(facts, text)
end

local template = ServerStorage.ArenaTemplates:FindFirstChild("Tutorial") :: Model
assert(template, "ServerStorage.ArenaTemplates.Tutorial is missing")
local pivot = template:GetPivot()
local function offset(position: Vector3): Vector3
	return pivot:PointToObjectSpace(position)
end
local function flat(a: Vector3, b: Vector3): number
	return V3(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

expect(CollectionService:HasTag(template, "ArenaSlot"), "model is not tagged ArenaSlot")
expect(template:GetAttribute("Mode") == "Tutorial", "model Mode is not Tutorial")
expect(template:GetAttribute("ArenaId") == ARENA_ID, "model ArenaId")

local dummy = template:FindFirstChild("TargetDummy") :: Model
expect(dummy, "no TargetDummy")

local all = template:GetDescendants()
table.insert(all, 1, template)
local spawns, exits, volumes = {}, {}, {}
local parts, dummyParts = 0, 0
for _, d in all do
	for _, tag in ARENA_TAGS do
		if CollectionService:HasTag(d, tag) then
			expect(d:GetAttribute("ArenaId") == ARENA_ID, d:GetFullName() .. " is tagged " .. tag .. " without the ArenaId")
		end
	end
	local id = d:GetAttribute("ArenaId")
	expect(id == nil or id == ARENA_ID, d:GetFullName() .. " has ArenaId " .. tostring(id))
	expect(d:GetAttribute("WordKit") == nil and d:GetAttribute("FossilTable") == nil, d.Name .. " asks for a word kit or fossil")
	if CollectionService:HasTag(d, "TutorialSpawn") then
		table.insert(spawns, d)
	elseif CollectionService:HasTag(d, "ModePortal") then
		table.insert(exits, d)
	elseif CollectionService:HasTag(d, "BlockSpawnVolume") then
		table.insert(volumes, d)
	end
	if d:IsA("BasePart") then
		if dummy and d:IsDescendantOf(dummy) then
			dummyParts += 1
		else
			parts += 1
			expect(d.Anchored, d:GetFullName() .. " is not anchored")
		end
	elseif d:IsA("TextLabel") or d:IsA("SurfaceGui") or d:IsA("Decal") then
		expect(dummy and d:IsDescendantOf(dummy), d:GetFullName() .. " draws on a surface")
	end
end
expect(parts <= PART_BUDGET, "over the part budget: " .. parts)
fact(string.format("parts %d of %d (plus the dummy rig's %d)", parts, PART_BUDGET, dummyParts))
expect(#spawns == 1, "TutorialSpawn pads: " .. #spawns)
expect(#exits == 1, "exit pads: " .. #exits)
expect(#volumes == 4, "letter volumes: " .. #volumes)

local spawn, exit = spawns[1], exits[1]
local spawnAt = offset(spawn.Position)
expect(math.abs(spawnAt.X + 20) < 0.01 and math.abs(spawnAt.Z) < 0.01, "spawn is not at x -20")
expect(math.abs(spawnAt.Y + spawn.Size.Y / 2) < 0.01, "spawn pad is not flush with the floor")
expect(pivot:VectorToObjectSpace(spawn.CFrame.LookVector).X > 0.99, "spawn does not face +X")

local seen = {}
for _, volume in volumes do
	local letter = string.match(volume:GetAttribute("LetterTable") or "", "^Letter_(%a)$")
	expect(letter and LETTER_Z[letter] and not seen[letter], volume.Name .. " LetterTable")
	seen[letter or "?"] = true
	local o = offset(volume.Position)
	expect((o - V3(0, 9, LETTER_Z[letter] or 0)).Magnitude < 0.01, volume.Name .. " is at " .. tostring(o))
	expect(volume:GetAttribute("ColorOnly") == "red", volume.Name .. " ColorOnly")
	expect(volume:GetAttribute("BlockQuota") == 1, volume.Name .. " BlockQuota")
	expect(volume.Size == V3(2, 1, 2), volume.Name .. " size")
end

expect(exit:GetAttribute("TargetArenaId") == "Lobby", "exit TargetArenaId")
expect(exit:GetAttribute("ModeLabel") == "door.back_to_lobby", "exit ModeLabel")
local fromSpawn = (exit.Position - spawn.Position).Magnitude
local fromLetters = math.huge
for _, volume in volumes do
	fromLetters = math.min(fromLetters, (exit.Position - volume.Position).Magnitude)
end
expect(fromSpawn > PANEL_RANGE, "exit is within panel range of the spawn")
expect(fromLetters > PANEL_RANGE, "exit is within panel range of a letter")
fact(string.format("exit pad: %.1f from spawn, %.1f from the nearest letter (panel range %d)", fromSpawn, fromLetters, PANEL_RANGE))

if dummy then
	expect(CollectionService:HasTag(dummy, "TrainingDummy") and CollectionService:HasTag(dummy, "Damageable"), "dummy tags")
	expect(dummy:GetAttribute("NameplateLabel") and dummy:GetAttribute("respawnTime"), "dummy attributes")
	expect(dummy:GetAttribute("ArenaId") == ARENA_ID, "dummy ArenaId")
	local o = offset(dummy:GetPivot().Position)
	expect(math.abs(o.X - 17) < 0.01 and math.abs(o.Z) < 0.01, "dummy is at " .. tostring(o))
	expect(pivot:VectorToObjectSpace(dummy:GetPivot().LookVector).X < -0.99, "dummy does not face the spawn")
	fact(string.format("dummy: %.1f from spawn", flat(dummy:GetPivot().Position, spawn.Position)))
end

-- Sight lines: does the segment from `a` to `b` pass through the part's box?
local function crosses(part: BasePart, a: Vector3, b: Vector3): boolean
	local from = part.CFrame:PointToObjectSpace(a)
	local run = part.CFrame:PointToObjectSpace(b) - from
	local half = part.Size / 2
	local low, high = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local p, d, h = (from :: any)[axis], (run :: any)[axis], (half :: any)[axis]
		if math.abs(d) < 1e-6 then
			if math.abs(p) > h then
				return false
			end
		else
			local t0, t1 = (-h - p) / d, (h - p) / d
			low = math.max(low, math.min(t0, t1))
			high = math.min(high, math.max(t0, t1))
		end
	end
	return low <= high
end

local eye = pivot * V3(-20, EYE_HEIGHT, 0)
local targets = {}
for _, volume in volumes do
	targets[volume.Name] = volume.Position
end
if dummy then
	targets["dummy torso"] = (dummy :: any).UpperTorso.Position
	targets["dummy head"] = (dummy :: any).Head.Position
end
for name, target in targets do
	for _, d in all do
		if d:IsA("BasePart") and d.Transparency < 1 and not (dummy and d:IsDescendantOf(dummy)) then
			expect(not crosses(d, eye, target), d.Name .. " blocks the sight line to " .. name)
		end
	end
end
-- Nothing at all stands between the spawn and the letters.
for _, d in all do
	if d:IsA("BasePart") and (d.CanCollide or d.Transparency < 1) then
		local o = offset(d.Position)
		local s = pivot:VectorToObjectSpace(d.CFrame:VectorToWorldSpace(d.Size))
		local hx, hy, hz = math.abs(s.X) / 2, math.abs(s.Y) / 2, math.abs(s.Z) / 2
		local between = o.X + hx > -19 and o.X - hx < 2 and o.Z + hz > -11 and o.Z - hz < 11
		expect(not (between and o.Y + hy > 0.3 and o.Y - hy < 15), d.Name .. " stands between the spawn and the letters")
	end
end

-- The hub door
local lobby = workspace.Lobby
local portal = lobby:FindFirstChild("Portal_Tutorial")
expect(portal, "no Workspace.Lobby.Portal_Tutorial")
if portal then
	local pad = portal.Pad :: BasePart
	expect(CollectionService:HasTag(pad, "ModePortal"), "hub pad tag")
	local wanted = { ArenaId = "Lobby", TargetMode = "Tutorial", TargetArenaId = "", ModeLabel = "door.tutorial" }
	for name, value in wanted do
		expect(pad:GetAttribute(name) == value, "hub pad " .. name .. " = " .. tostring(pad:GetAttribute(name)))
	end
	expect(pad:GetAttribute("SignHeight"), "hub pad SignHeight")
	local mount = pad:GetAttribute("SignMount")
	expect(mount and mount.Z > 0 and math.abs(mount.X) < 0.01, "hub pad SignMount does not point north")
	expect(math.abs(pad.Position.X + 680) < 0.01, "hub pad is not at x -680")
	for _, name in { "Lintel", "Glow" } do
		expect(portal:FindFirstChild(name), "hub portal has no " .. name)
	end
	local nearest = math.huge
	for _, spawnPad in lobby.Spawns:GetChildren() do
		local distance = (spawnPad.Position - pad.Position).Magnitude
		nearest = math.min(nearest, distance)
		fact(string.format("hub door from %s: %.1f", spawnPad.Name, distance))
	end
	expect(nearest > PANEL_RANGE, "hub pad is within panel range of a spawn")
	local art = workspace.LobbyArt:FindFirstChild("Lobby_Tutorial")
	expect(art, "no LobbyArt.Lobby_Tutorial")
end

local lines = { "tutorial check", "problems: " .. #problems }
for i, text in problems do
	if i <= 30 then
		table.insert(lines, "  " .. text)
	end
end
for _, text in facts do
	table.insert(lines, text)
end
return table.concat(lines, "\n")
