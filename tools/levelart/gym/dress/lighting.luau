-- Gym dress pass: local lights on the school-gym boss island. Takes the place of
-- dress/lighting.luau. The sky, sun, haze and grade are game code
-- (client/Arena/ArenaLighting) and are not touched. Run after gym/dress/setpieces.luau:
-- it reads that pass's floodlights and roof lamps.
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("gym/dress/lighting.luau")
--
-- Rules (wiki/design/boss-arena.md, Lighting):
--   * Colours come from palette roles.
--   * No light on a breakable, or within BREAKABLE_CLEAR of one.
--   * Holders sit outside the letter bands and lanes. Shadows off.
local CollectionService = game:GetService("CollectionService")
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local PASS = "Gym_Lighting"
local OLD_PASS = "Dress_Lighting"
local SOURCE_PASS = "Gym_SetPieces"
local BREAKABLE_TAG = "BreakableWall"
local BREAKABLE_CLEAR = 6

-- Floodlights: a spot from just in front of the lamp bank, tipped down into the hall.
-- The asset's lamps face its -Z; the offset is in the model's pivot space.
local FLOOD_OFFSET = Vector3.new(0, 2.4, -2.2)
local FLOOD_PITCH = 35 -- degrees below level
local FLOOD_ANGLE = 80
local FLOOD_RANGE = 40
local FLOOD_BRIGHTNESS = 0.6

local STORE_LIFT = 4 -- above the chamber volume's centre
local STORE_BACK = 4 -- toward the chamber's back wall, away from the plug
local STORE_RANGE = 14
local STORE_BRIGHTNESS = 0.6

-- Over the centre circle: its reach at the floor stays inside radius 22.
local CENTRE_HEIGHT = 3 -- above the greybox dais top
local CENTRE_RANGE = 20
local CENTRE_BRIGHTNESS = 0.6

local LAMPS = 10
local LAMP_DROP = 0.8 -- below the glow disc's centre
local LAMP_RANGE = 52 -- the pendants hang 42 up: enough to reach the court
local LAMP_BRIGHTNESS = 0.35

local HOLDER_SIZE = Vector3.new(0.2, 0.2, 0.2)

local center = ART.islandCenter()
local lines = {}

local function breakables(): { BasePart }
	local found = {}
	for _, p in CollectionService:GetTagged(BREAKABLE_TAG) do
		if p:IsA("BasePart") and p:IsDescendantOf(ART.island()) then
			table.insert(found, p)
		end
	end
	return found
end

local function distToPart(p: Vector3, part: BasePart): number
	local l = part.CFrame:PointToObjectSpace(p)
	local h = part.Size / 2
	return (l - Vector3.new(math.clamp(l.X, -h.X, h.X), math.clamp(l.Y, -h.Y, h.Y), math.clamp(l.Z, -h.Z, h.Z))).Magnitude
end

local function add(folder: Instance, class: string, name: string, cf: CFrame, role: string, range: number, brightness: number): Light
	local holder = ART.prim(folder, {
		role = role,
		name = name,
		size = HOLDER_SIZE,
		cf = cf,
		transparency = 1,
		shadow = false,
	})
	local light = Instance.new(class) :: any
	light.Color = ART.PAL[role][2]
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = holder

	local nearest, nearestName = math.huge, "none"
	for _, wall in breakables() do
		local d = distToPart(cf.Position, wall)
		if d < nearest then
			nearest, nearestName = d, wall.Name
		end
	end
	assert(nearest >= BREAKABLE_CLEAR, string.format("%s is %.1f from %s", name, nearest, nearestName))
	local rel = cf.Position - center
	table.insert(
		lines,
		string.format(
			"%s %s: x %+.1f z %+.1f, %.1f over floor, %s, range %g, brightness %g, nearest breakable %.1f (%s)",
			name, class, rel.X, rel.Z, rel.Y, role, range, brightness, nearest, nearestName
		)
	)
	return light
end

local function only(prefix: string): BasePart
	local found = ART.greybox(prefix)
	assert(#found == 1, string.format("expected one %s on the island, found %d", prefix, #found))
	return found[1]
end

local audit = ART.dress(PASS, function(folder)
	ART.undress(OLD_PASS)

	local root = workspace:FindFirstChild(ART.DRESS_ROOT_NAME)
	local source = root and root:FindFirstChild(SOURCE_PASS)
	assert(source, "run gym/dress/setpieces.luau first")

	-- Floodlights
	-- Each mast is its own Model, named Floodlight_<n>, wherever the set-pieces
	-- pass keeps it (it regrouped its art into Models on 2026-12-24).
	local masts: { Instance } = {}
	for _, d in source:GetDescendants() do
		if d:IsA("Model") and d.Name:match("^Floodlight_%d+$") then
			table.insert(masts, d)
		end
	end
	assert(#masts > 0, SOURCE_PASS .. " has no Floodlight_<n> models")
	table.sort(masts, function(a, b)
		return a.Name < b.Name
	end)
	for i, mast in masts do
		local cf = (mast :: Model):GetPivot() * CFrame.new(FLOOD_OFFSET) * CFrame.Angles(math.rad(-FLOOD_PITCH), 0, 0)
		local light = add(folder, "SpotLight", "Light_Flood_" .. i, cf, "Crystal", FLOOD_RANGE, FLOOD_BRIGHTNESS) :: SpotLight
		light.Face = Enum.NormalId.Front
		light.Angle = FLOOD_ANGLE
	end

	-- Equipment store: the chamber is the hold zone's volume; its back is away from the plug.
	local chamber = only("Hold_CaveRidge")
	local plug = only("Gate_CaveRidge")
	local away = (chamber.Position - plug.Position) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 1e-3 then away.Unit else Vector3.zero
	local storeAt = chamber.Position + Vector3.new(0, STORE_LIFT, 0) + away * STORE_BACK
	add(folder, "PointLight", "Light_Store", CFrame.new(storeAt), "GateSeam", STORE_RANGE, STORE_BRIGHTNESS)

	-- Centre circle. The dais is a Cylinder on its side: Size.X is its height.
	local dais = only("Dais_Boss")
	local centreAt = dais.Position + Vector3.new(0, dais.Size.X / 2 + CENTRE_HEIGHT, 0)
	add(folder, "PointLight", "Light_Centre", CFrame.new(centreAt), "GymLine", CENTRE_RANGE, CENTRE_BRIGHTNESS)
	local height = centreAt.Y - center.Y
	table.insert(lines, string.format("  centre light reaches radius %.1f at the floor", math.sqrt(CENTRE_RANGE ^ 2 - height ^ 2)))

	-- Roof pendants nearest the hall's centre line (the line the trusses cross, along Z).
	-- Searched by look across the whole pass: GymLamp is used on roof lamps only.
	local roof = source
	local glows: { BasePart } = {}
	local wanted = ART.PAL.GymLamp
	for _, d in roof:GetDescendants() do
		if d:IsA("BasePart") and d.Material == wanted[1] and d.Color:ToHex() == wanted[2]:ToHex() then
			table.insert(glows, d)
		end
	end
	assert(#glows >= LAMPS, "found only " .. #glows .. " lamp glows")
	-- One lamp per truss line first, then a second on the lines nearest the middle.
	local byLine: { [number]: { BasePart } } = {}
	local offsets: { number } = {}
	for _, glow in glows do
		local z = math.floor(glow.Position.Z - center.Z + 0.5)
		if not byLine[z] then
			byLine[z] = {}
			table.insert(offsets, z)
		end
		table.insert(byLine[z], glow)
	end
	table.sort(offsets, function(a, b)
		if math.abs(a) ~= math.abs(b) then
			return math.abs(a) < math.abs(b)
		end
		return a < b
	end)
	for _, z in offsets do
		table.sort(byLine[z], function(a, b)
			local da, db = math.abs(a.Position.X - center.X), math.abs(b.Position.X - center.X)
			if da ~= db then
				return da < db
			end
			return a.Position.X < b.Position.X
		end)
	end
	local chosen: { BasePart } = {}
	local rank = 1
	while #chosen < LAMPS do
		for _, z in offsets do
			if #chosen < LAMPS and byLine[z][rank] then
				table.insert(chosen, byLine[z][rank])
			end
		end
		rank += 1
	end
	table.sort(chosen, function(a, b)
		if math.abs(a.Position.Z - b.Position.Z) > 0.5 then
			return a.Position.Z < b.Position.Z
		end
		return a.Position.X < b.Position.X
	end)
	for i, glow in chosen do
		local at = glow.Position - Vector3.new(0, LAMP_DROP, 0)
		add(folder, "PointLight", "Light_Lamp_" .. i, CFrame.new(at), "GymLamp", LAMP_RANGE, LAMP_BRIGHTNESS)
	end
end)

return audit .. "\n" .. table.concat(lines, "\n")
