-- Level-art prelude. Dev tooling, not game code: nothing in the game requires it.
-- `levelart.project.json` maps it to ServerStorage.LevelArtPrelude, which every
-- level-art file requires:
--   local ART = require(game.ServerStorage.LevelArtPrelude:Clone())
-- The :Clone() defeats the Edit-mode require cache. See README.md.

local AssetService = game:GetService("AssetService")
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ServerStorage = game:GetService("ServerStorage")

local ART = {}

----------------------------------------------------------------------
-- Stage
----------------------------------------------------------------------
ART.ROOT_NAME = "LevelArtShowcase"
-- ServerStorage folder for content players must not download: everything in the
-- Workspace streams to them.
ART.DEV_CONTENT_NAME = "DevContent"
ART.FLOOR_Y = 200 -- top of the showcase floor; every asset origin sits on it
ART.STAGE_CENTER = Vector3.new(400, ART.FLOOR_Y, 1250)

-- One strip per kit. `z` is the strip's centre line, assets are laid out along
-- +X between xMin and xMax, and face -Z (the review camera stands at lower Z).
ART.ROWS = {
	Rocks = { z = 1120, xMin = 170, xMax = 630, depth = 80 },
	Terrain = { z = 1250, xMin = 170, xMax = 630, depth = 110 },
	SetPieces = { z = 1380, xMin = 170, xMax = 630, depth = 90 },
	-- Points of interest: landmark pieces with no greybox box of their own. Behind
	-- the vignette, because they are tall.
	POI = { z = 1690, xMin = 170, xMax = 630, depth = 120 },
	-- The school-gym theme (2026-12-24, gym/README.md): its own strips, further
	-- along +Z, so the rock kit stays on the stage for comparison.
	GymCover = { z = 1900, xMin = 170, xMax = 630, depth = 90 },
	GymHall = { z = 2040, xMin = 170, xMax = 630, depth = 120 },
	GymSet = { z = 2190, xMin = 170, xMax = 630, depth = 120 },
	GymPOI = { z = 2350, xMin = 170, xMax = 630, depth = 120 },
}

----------------------------------------------------------------------
-- Palette: the only colours and materials an asset may use.
----------------------------------------------------------------------
-- Role names say what the player should read, so a kit never picks a hue.
-- Reserved and absent on purpose: letter red / green / blue and wildcard gold.
local M = Enum.Material
-- Designer rulings (wiki/design/boss-arena.md, Level art): large surfaces
-- S <= 25%, playfield S <= 35%, floor V 30-45%, breakables light and warm-grey
-- so the damage tint toward (46, 38, 32) shows, neon only as thin strips.
ART.PAL = {
	-- Permanent rock (cores): cold, dark, Basalt. Never breaks.
	Bedrock = { M.Basalt, Color3.fromRGB(58, 62, 74) },
	BedrockLight = { M.Basalt, Color3.fromRGB(76, 80, 94) },
	-- Ridge and cliff: cold mid grey-blue, Slate.
	Cliff = { M.Slate, Color3.fromRGB(100, 105, 118) },
	CliffLight = { M.Slate, Color3.fromRGB(126, 131, 144) },
	CliffDark = { M.Slate, Color3.fromRGB(72, 76, 88) },
	-- Breakable letter-stone: desaturated tan, the lightest rock on the island.
	Letterstone = { M.Sandstone, Color3.fromRGB(156, 138, 116) },
	LetterstoneLight = { M.Sandstone, Color3.fromRGB(176, 158, 134) },
	LetterstoneDark = { M.Rock, Color3.fromRGB(132, 116, 98) },
	-- Regenerating gate: cut pale stone with cool light in the seams.
	GateStone = { M.Limestone, Color3.fromRGB(150, 150, 156) },
	GateStoneDark = { M.Limestone, Color3.fromRGB(116, 117, 126) },
	-- A step down from #d8ecff, which bloomed into a white smear in a narrow
	-- joint under the dusk (designer, 2026-11-19).
	GateSeam = { M.Neon, Color3.fromRGB(184, 204, 228) },
	-- Ground: dark, flat, low saturation. Moss is olive, never letter green.
	Turf = { M.Grass, Color3.fromRGB(88, 98, 76) },
	TurfLight = { M.LeafyGrass, Color3.fromRGB(96, 104, 80) },
	Soil = { M.Ground, Color3.fromRGB(92, 84, 78) },
	Flagstone = { M.Pavement, Color3.fromRGB(104, 106, 114) },
	FlagstoneDark = { M.Cobblestone, Color3.fromRGB(84, 86, 96) },
	-- Boss dais: the only plum on the island.
	Plum = { M.Slate, Color3.fromRGB(74, 52, 82) },
	PlumLight = { M.Marble, Color3.fromRGB(104, 80, 114) },
	Rune = { M.Neon, Color3.fromRGB(214, 150, 255) },
	-- Pads and built things.
	Trim = { M.Metal, Color3.fromRGB(70, 74, 86) },
	TrimLight = { M.Metal, Color3.fromRGB(150, 156, 170) },
	Timber = { M.WoodPlanks, Color3.fromRGB(112, 98, 88) },
	PadArrive = { M.Neon, Color3.fromRGB(53, 201, 192) },
	PadEnter = { M.Neon, Color3.fromRGB(255, 170, 60) },
	PadReturn = { M.Neon, Color3.fromRGB(240, 240, 250) },
	Crystal = { M.Glass, Color3.fromRGB(196, 206, 232) },
	-- A landmark's light (the beacon's lantern): cooler and greyer than
	-- GateSeam, so the sealed-gate glow stays unique to gates (designer, 2026-11-19).
	Lamp = { M.Neon, Color3.fromRGB(196, 206, 232) },
	-- The fall pits under the three exits (2026-11-21): pale bone fangs on a
	-- dark shelf, so "you die here" reads from a ledge 40 studs up with no
	-- reserved hue and no neon. Pits only: pale and sharp must mean lethal.
	Fang = { M.Salt, Color3.fromRGB(206, 200, 188) },
	FangDark = { M.Slate, Color3.fromRGB(128, 124, 120) },
	-- School-gym theme (2026-12-24): the bot duel arena's look, measured from
	-- ServerStorage.ArenaTemplates.BotDuel. What each role means to a player is in
	-- gym/README.md. Gym kits use these roles plus GateSeam, Crystal (window
	-- glass), Fang / FangDark (pits only) and the Pad* roles; no rock roles.
	-- The court: plank boards, a grain-free run-off border, painted lines.
	GymFloor = { M.WoodPlanks, Color3.fromRGB(176, 140, 102) },
	GymFloorDark = { M.WoodPlanks, Color3.fromRGB(152, 120, 88) },
	GymRunoff = { M.SmoothPlastic, Color3.fromRGB(88, 110, 106) },
	GymLine = { M.SmoothPlastic, Color3.fromRGB(236, 232, 222) },
	GymPaint = { M.SmoothPlastic, Color3.fromRGB(44, 58, 84) },
	-- The hall: cream wall, teal wainscot, timber trim.
	GymWall = { M.SmoothPlastic, Color3.fromRGB(190, 174, 146) },
	GymWallLight = { M.SmoothPlastic, Color3.fromRGB(206, 192, 166) },
	GymWainscot = { M.SmoothPlastic, Color3.fromRGB(108, 142, 136) },
	GymTimber = { M.Wood, Color3.fromRGB(146, 116, 86) },
	GymTimberDark = { M.Wood, Color3.fromRGB(98, 80, 64) },
	-- Warmed a little and the lamp shade darkened on 2026-12-24: in daylight the
	-- mats read cold white-grey and the shades a loud pale cyan.
	-- Breakable: pale canvas padding, the lightest thing in the hall, so the
	-- damage tint toward (46, 38, 32) shows and a fossil glyph reads on it.
	GymMat = { M.Fabric, Color3.fromRGB(212, 200, 178) },
	GymMatLight = { M.Fabric, Color3.fromRGB(228, 218, 198) },
	GymMatDark = { M.Fabric, Color3.fromRGB(180, 168, 146) },
	-- Permanent cover: slate-blue vinyl on dark steel (the bot arena's screens).
	GymVinyl = { M.Fabric, Color3.fromRGB(88, 103, 118) },
	GymVinylLight = { M.Fabric, Color3.fromRGB(108, 122, 138) },
	GymSteel = { M.Metal, Color3.fromRGB(70, 76, 90) },
	GymSteelLight = { M.Metal, Color3.fromRGB(150, 156, 170) },
	-- Regenerating gates: pale double doors; the light in the joints is GateSeam.
	GymDoor = { M.SmoothPlastic, Color3.fromRGB(198, 196, 190) },
	GymDoorDark = { M.SmoothPlastic, Color3.fromRGB(160, 160, 158) },
	-- Roof lamps (the bot arena's pendants). Warm, so roof height only: never
	-- below +30 over the floor, where it would sit beside wildcard gold.
	GymLamp = { M.Neon, Color3.fromRGB(255, 226, 170) },
	GymLampShade = { M.SmoothPlastic, Color3.fromRGB(96, 128, 122) },
	-- The slab the hall stands on, seen from the pits and the ready room.
	GymConcrete = { M.Concrete, Color3.fromRGB(120, 122, 128) },
	GymConcreteDark = { M.Concrete, Color3.fromRGB(84, 86, 94) },
	-- Lobby only: the Boss Fight door's surround. A muted brick, well under the
	-- boss's own orange and letter red in chroma.
	GymBrick = { M.Brick, Color3.fromRGB(150, 96, 78) },
	-- Training cones, in the lobby and the arena: traffic orange because a teal
	-- cone did not read as a cone (user, 2026-12-29; arena added by the art
	-- director for the polish pass). Small floor props only, never a surface.
	GymCone = { M.SmoothPlastic, Color3.fromRGB(226, 104, 36) },
	-- The island's gates only (user, 2027-01-02: plain GymDoor read as a grey slab).
	-- The grain is the detail: nothing may stand on the face the letters are drawn on.
	GateDoor = { M.Wood, Color3.fromRGB(214, 190, 156) },
	GateShutter = { M.WoodPlanks, Color3.fromRGB(206, 190, 164) },
	-- Trophies behind glass, in the lobby and on the island, and the lobby's small
	-- brass fittings (user, 2027-01-02). Each is browner or paler than the reserved
	-- colour it is near. Small things only, never a surface.
	TrophyGold = { M.Metal, Color3.fromRGB(164, 126, 64) },
	TrophySilver = { M.Metal, Color3.fromRGB(186, 190, 200) },
	TrophyBronze = { M.Metal, Color3.fromRGB(118, 78, 56) },
	CabinetBrass = { M.Metal, Color3.fromRGB(128, 100, 58) },
	BallLeather = { M.Leather, Color3.fromRGB(116, 69, 43) },
	BallSeam = { M.SmoothPlastic, Color3.fromRGB(48, 34, 28) },
	-- Stage only.
	Stage = { M.SmoothPlastic, Color3.fromRGB(40, 42, 48) },
	StageSign = { M.SmoothPlastic, Color3.fromRGB(24, 25, 30) },
}

----------------------------------------------------------------------
-- Folders
----------------------------------------------------------------------
-- The storage folder, or nil in a place that has none yet.
function ART.devContent(): Instance?
	return ServerStorage:FindFirstChild(ART.DEV_CONTENT_NAME)
end

-- The showcase: in the Workspace while someone is reviewing it, otherwise in
-- storage.
function ART.root(): Folder
	local stored = ART.devContent()
	local root = workspace:FindFirstChild(ART.ROOT_NAME) or (stored and stored:FindFirstChild(ART.ROOT_NAME))
	if not root then
		root = Instance.new("Folder")
		root.Name = ART.ROOT_NAME
		root.Parent = workspace
	end
	return root
end

function ART.folder(name: string): Folder
	local root = ART.root()
	local folder = root:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = root
	end
	return folder
end

----------------------------------------------------------------------
-- Primitives
----------------------------------------------------------------------
-- Every art part: anchored, smooth surfaces, a palette role, no tags, no
-- attributes that the game reads. `spec.collide` defaults to false: collision
-- is the GreyboxRef's job (see ART.asset).
type Spec = {
	role: string,
	size: Vector3,
	cf: CFrame,
	name: string?,
	shape: string?, -- "Block" | "Ball" | "Cylinder" | "Wedge" | "CornerWedge"
	collide: boolean?,
	transparency: number?,
	reflectance: number?,
	shadow: boolean?,
	color: Color3?, -- only to nudge a role's colour by a few points; see ART.shade
}

function ART.shade(role: string, delta: number): Color3
	local base = ART.PAL[role][2]
	local h, s, v = base:ToHSV()
	return Color3.fromHSV(h, s, math.clamp(v + delta, 0, 1))
end

function ART.prim(parent: Instance, spec: Spec): BasePart
	local pal = ART.PAL[spec.role]
	assert(pal, "unknown palette role: " .. tostring(spec.role))
	local shape = spec.shape or "Block"
	local part: BasePart
	if shape == "Wedge" then
		part = Instance.new("WedgePart")
	elseif shape == "CornerWedge" then
		part = Instance.new("CornerWedgePart")
	else
		local p = Instance.new("Part")
		p.Shape = Enum.PartType[shape]
		part = p
	end
	part.Name = spec.name or (spec.role .. "_" .. shape)
	part.Anchored = true
	part.Massless = true
	part.Material = pal[1]
	part.Color = spec.color or pal[2]
	part.Size = spec.size
	part.CFrame = spec.cf
	part.CanCollide = spec.collide == true
	part.CanQuery = spec.collide == true
	part.CanTouch = false
	part.CastShadow = spec.shadow ~= false
	part.Transparency = spec.transparency or 0
	part.Reflectance = spec.reflectance or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- A WedgePart, placed by what it does rather than by a CFrame.
-- A wedge's Size is (width, height, run). Its tall vertical face is at local
-- +Z and its slope falls away toward local -Z (checked by raycast in Studio).
--   center      world position of the centre of the wedge's bounding box
--   highToward  world horizontal direction the tall face points to
--   hang        true turns it upside down: the thick end is on top and the
--               slope faces down, for overhangs and the taper under a rock
--   roll        optional degrees about the run axis, to break regularity
type WedgeSpec = {
	role: string,
	width: number,
	height: number,
	run: number,
	center: Vector3,
	highToward: Vector3,
	hang: boolean?,
	roll: number?,
	name: string?,
	color: Color3?,
}

function ART.wedge(parent: Instance, spec: WedgeSpec): BasePart
	local flat = Vector3.new(spec.highToward.X, 0, spec.highToward.Z).Unit
	local cf = CFrame.lookAt(spec.center, spec.center - flat)
	if spec.hang then
		cf *= CFrame.Angles(0, 0, math.pi)
	end
	if spec.roll then
		cf *= CFrame.Angles(0, 0, math.rad(spec.roll))
	end
	return ART.prim(parent, {
		role = spec.role,
		name = spec.name,
		shape = "Wedge",
		size = Vector3.new(spec.width, spec.height, spec.run),
		cf = cf,
		color = spec.color,
	})
end

-- A thin flat right triangle: the right angle at `corner`, its two legs the
-- vectors `legA` and `legB` (world space, perpendicular).
function ART.tri(parent: Instance, role: string, corner: Vector3, legA: Vector3, legB: Vector3, thick: number, name: string?, color: Color3?): BasePart
	local y, z = legA.Unit, -legB.Unit
	return ART.prim(parent, {
		role = role,
		name = name,
		shape = "Wedge",
		size = Vector3.new(thick, legA.Magnitude, legB.Magnitude),
		cf = CFrame.fromMatrix(corner + (legA + legB) / 2, y:Cross(z), y, z),
		color = color,
	})
end

----------------------------------------------------------------------
-- Mesh props
----------------------------------------------------------------------
-- Small props modelled in Blender (tools/meshart). One mesh per palette role:
-- `size` and `center` are in studs at scale 1, from the prop's manifest, with the
-- origin at the middle of the prop's underside.
type MeshPiece = { role: string, mesh: string, size: Vector3, center: Vector3, material: Enum.Material?, precise: boolean? } -- material: in place of the role's own; precise: never simplified with distance
ART.MESHES = {
	-- The lobby's painted floor lines, 112.9 by 125.8: flat sheets 0.02 over the
	-- boards, origin at the middle of the spawn circle. Model asset 82081013080813.
	lobby_court = {
		{ role = "GymLine", mesh = "rbxassetid://88689314791331", size = Vector3.new(112.9, 0.12, 125.8), center = Vector3.new(14.55, -0.04, 0), precise = true },
		{ role = "GymPaint", mesh = "rbxassetid://127837350614611", size = Vector3.new(74.9, 0.12, 88), center = Vector3.new(33.55, -0.04, 0), precise = true },
	},
	-- A potted agave, 5.3 wide, 7.4 tall. Model asset 71126951118068.
	potted_plant = {
		{ role = "GymTimberDark", mesh = "rbxassetid://114675082990985", size = Vector3.new(2.6, 3.14, 2.6), center = Vector3.new(0, 1.57, 0) },
		{ role = "GymDoorDark", mesh = "rbxassetid://92032429684830", size = Vector3.new(3.04, 1.97, 3.04), center = Vector3.new(0, 1.435, 0) },
		{ role = "GymDoor", mesh = "rbxassetid://80595145963803", size = Vector3.new(3.3, 0.58, 3.3), center = Vector3.new(0, 2.65, 0) },
		{ role = "GymWainscot", mesh = "rbxassetid://125729509473697", size = Vector3.new(5.3447, 4.2149, 4.9196), center = Vector3.new(0.1334, 4.8547, 0.3618) },
		{ role = "GymLampShade", mesh = "rbxassetid://113108523727292", size = Vector3.new(4.4088, 4.5155, 5.3319), center = Vector3.new(-0.3242, 5.0007, -0.379) },
	},
	-- 1.68 wide, 2.24 tall. Model asset 92612544883251.
	training_cone = {
		{ role = "GymCone", mesh = "rbxassetid://87382787663724", size = Vector3.new(1.68, 2.24, 1.68), center = Vector3.new(0, 1.12, 0) },
		{ role = "GymLine", mesh = "rbxassetid://136787076634347", size = Vector3.new(0.816, 0.54, 0.816), center = Vector3.new(0, 1.27, 0) },
	},
	-- The sharpened end of a giant pencil with a shaft 3.5 wide. Model asset 127618236347268.
	pencil_tip = {
		{ role = "Fang", mesh = "rbxassetid://116934428023990", size = Vector3.new(3.5, 2.7125, 3.5), center = Vector3.new(0, 1.3563, 0) },
		{ role = "GymSteel", mesh = "rbxassetid://79441782309306", size = Vector3.new(1.4972, 1.8952, 1.4972), center = Vector3.new(0, 3.6601, 0) },
	},
	-- A coil of rope on the floor with a loose tail. Model asset 124599368104901.
	rope_pile = {
		{ role = "GymMatDark", mesh = "rbxassetid://78088575777455", size = Vector3.new(5.8025, 0.96, 3.9614), center = Vector3.new(1.0492, 0.46, 0.1293) },
		{ role = "GymTimberDark", mesh = "rbxassetid://91027871366343", size = Vector3.new(0.4512, 0.48, 0.4811), center = Vector3.new(3.95, 0.19, 1.9) },
	},
	-- A hollow cast bell, mouth down: 10 across the mouth, 8.7 tall. Model asset 122001197876928.
	school_bell = {
		{ role = "GymSteel", mesh = "rbxassetid://81919658271780", size = Vector3.new(10, 8.4252, 10), center = Vector3.new(0, 4.5126, 0) },
		{ role = "GymSteelLight", mesh = "rbxassetid://71623607895750", size = Vector3.new(10.2, 6.34, 10.2), center = Vector3.new(0, 2.82, 0) },
	},
	-- One locker of a run, 3 wide, 9.4 tall. Recolour GymPaint, the painted steel. Model asset 89195713985253.
	locker = {
		{ role = "GymPaint", mesh = "rbxassetid://111737071604530", size = Vector3.new(2.98, 8.35, 2.98), center = Vector3.new(0, 4.775, -0.09) },
		{ role = "GymSteel", mesh = "rbxassetid://109062738369831", size = Vector3.new(3, 9.4, 3.17), center = Vector3.new(0, 4.7, -0.035) },
		{ role = "GymSteelLight", mesh = "rbxassetid://105030217068422", size = Vector3.new(1.32, 1.7, 0.34), center = Vector3.new(0.16, 4.8, -1.55) },
	},
	-- A toggle coat on a peg 3.2 over its origin. Recolour GymVinyl, the cloth. Model asset 79451827060148.
	coat_hooded = {
		{ role = "GymVinyl", mesh = "rbxassetid://85469695135388", size = Vector3.new(2.7457, 3.53, 1.0125), center = Vector3.new(0, 1.765, 0.0462) },
		{ role = "GymLine", mesh = "rbxassetid://122520098792503", size = Vector3.new(0.4266, 1.9812, 0.16), center = Vector3.new(0, 1.6956, -0.44) },
		{ role = "GymPaint", mesh = "rbxassetid://136525360966020", size = Vector3.new(2.8, 3.241, 0.6653), center = Vector3.new(0, 1.6795, -0.1473) },
	},
	-- A varsity jacket on a peg 3.2 over its origin. Recolour GymVinyl, the cloth. Model asset 96649000603735.
	coat_varsity = {
		{ role = "GymVinyl", mesh = "rbxassetid://135633422294463", size = Vector3.new(1.9878, 2.07, 0.8343), center = Vector3.new(0, 1.985, 0.0228) },
		{ role = "GymLine", mesh = "rbxassetid://73786687677517", size = Vector3.new(2.8487, 2.1267, 0.8898), center = Vector3.new(0, 1.6563, -0.0751) },
		{ role = "GymPaint", mesh = "rbxassetid://132237907010163", size = Vector3.new(2.7638, 2.9, 0.87), center = Vector3.new(-0.0081, 1.79, -0.035) },
	},
	-- One high-top, 1.95 long. Model asset 122638321858123.
	sneaker = {
		{ role = "GymPaint", mesh = "rbxassetid://87970822146039", size = Vector3.new(0.8617, 1.06, 1.83), center = Vector3.new(0, 0.77, -0.265) },
		{ role = "GymLine", mesh = "rbxassetid://91488354995981", size = Vector3.new(0.9227, 1.2248, 1.94), center = Vector3.new(0, 0.6124, -0.27) },
	},
	-- 2.3 wide, 2.6 tall. Model asset 99206553625343.
	backpack = {
		{ role = "GymWainscot", mesh = "rbxassetid://108328919109650", size = Vector3.new(1.9548, 2.4, 1.2367), center = Vector3.new(-0, 1.2, 0.1), material = M.Fabric },
		{ role = "GymVinylLight", mesh = "rbxassetid://115664232012708", size = Vector3.new(2.2931, 1.2, 1.371), center = Vector3.new(0, 0.72, -0.1727) },
		{ role = "GymPaint", mesh = "rbxassetid://132266139391022", size = Vector3.new(1.8241, 2.6121, 1.8907), center = Vector3.new(-0.0002, 1.4439, 0.1053) },
		{ role = "GymSteelLight", mesh = "rbxassetid://114582919289731", size = Vector3.new(0.48, 0.42, 0.5), center = Vector3.new(0.66, 1.07, -0.65) },
	},
	-- A gym bag along X, 4.4 long. Model asset 105630909552007.
	duffel = {
		{ role = "GymVinyl", mesh = "rbxassetid://110573969909236", size = Vector3.new(4.28, 1.9394, 2.36), center = Vector3.new(0, 0.9897, 0) },
		{ role = "GymPaint", mesh = "rbxassetid://84749945686310", size = Vector3.new(4.4, 2.6131, 2.226), center = Vector3.new(0, 1.2966, 0) },
		{ role = "GymLine", mesh = "rbxassetid://136164398351269", size = Vector3.new(4.0741, 1.8611, 2.0051), center = Vector3.new(0, 0.95, 0) },
		{ role = "GymSteelLight", mesh = "rbxassetid://82847398975343", size = Vector3.new(3.5, 0.16, 0.2), center = Vector3.new(0, 1.98, 0) },
	},
	-- 2.35 tall, 2.4 across the handles. Model asset 94150117863014.
	trophy_cup = {
		{ role = "GymSteelLight", mesh = "rbxassetid://71489768827256", size = Vector3.new(2.3694, 2.01, 1.72), center = Vector3.new(0, 1.345, 0) },
		{ role = "GymTimberDark", mesh = "rbxassetid://134062398640618", size = Vector3.new(1.3, 0.36, 1.3), center = Vector3.new(0, 0.18, 0) },
	},
	-- 1 across, on its origin. Use ART.ball. Model asset 84178958454756.
	practice_ball = {
		{ role = "GymVinyl", mesh = "rbxassetid://88390582641605", size = Vector3.new(0.9998, 0.9987, 0.9916), center = Vector3.new(0, 0.5, 0) },
		{ role = "GymLine", mesh = "rbxassetid://112748020156972", size = Vector3.new(0.9971, 0.965, 0.9585), center = Vector3.new(0, 0.5, 0) },
	},
	-- 2.7 wide, 7.8 tall. Crystal is the bottle. Model asset 120927997798841.
	water_cooler = {
		{ role = "GymSteel", mesh = "rbxassetid://140446739131269", size = Vector3.new(2.4, 2.39, 2.44), center = Vector3.new(0, 1.195, -0.12) },
		{ role = "GymDoor", mesh = "rbxassetid://75271077627042", size = Vector3.new(2.6, 4.27, 2.51), center = Vector3.new(0, 2.485, -0.055) },
		{ role = "GymPaint", mesh = "rbxassetid://96596366628669", size = Vector3.new(2, 1.4, 0.7), center = Vector3.new(0, 2.9, -0.85) },
		{ role = "GymSteelLight", mesh = "rbxassetid://74463769640459", size = Vector3.new(1.7, 1.1684, 0.8788), center = Vector3.new(0, 2.8042, -0.9806) },
		{ role = "GymWainscot", mesh = "rbxassetid://114512699482241", size = Vector3.new(0.32, 0.2, 0.48), center = Vector3.new(-0.45, 3.38, -0.96) },
		{ role = "Crystal", mesh = "rbxassetid://86699599408992", size = Vector3.new(2.3, 3.25, 2.3), center = Vector3.new(0, 6.175, 0) },
	},
	-- A pole with its flag toward +X, 9.6 tall. Model asset 120037064040649.
	pennant = {
		{ role = "GymSteelLight", mesh = "rbxassetid://81206023179810", size = Vector3.new(1.1, 9.6, 1.0724), center = Vector3.new(0, 4.8, 0) },
		{ role = "GymPaint", mesh = "rbxassetid://138674641148425", size = Vector3.new(8.7225, 6.68, 1.0329), center = Vector3.new(3.9613, 5.1, -0.0423) },
		{ role = "GymLine", mesh = "rbxassetid://110090033966608", size = Vector3.new(0.7429, 5.656, 0.5406), center = Vector3.new(1.9142, 5.0859, 0.1588) },
	},
	-- A hank of rope hung from its origin, 3.6 long. Model asset 80793770968116.
	rope_coil = {
		{ role = "GymMatDark", mesh = "rbxassetid://110296527309520", size = Vector3.new(2.8973, 3.8218, 0.7383), center = Vector3.new(-0.0108, -1.7133, 0.0021) },
		{ role = "GymTimberDark", mesh = "rbxassetid://124984836230322", size = Vector3.new(0.5064, 0.4363, 0.4964), center = Vector3.new(0.9069, -2.6003, 0.0542) },
	},
	-- 7.8 long, 6.3 tall. Model asset 90127294860131.
	pommel_horse = {
		{ role = "GymVinyl", mesh = "rbxassetid://71613364644084", size = Vector3.new(7.8, 2.2256, 2.4839), center = Vector3.new(0, 4, 0), material = M.Leather },
		{ role = "GymVinylLight", mesh = "rbxassetid://129950990309513", size = Vector3.new(6.78, 2.3448, 2.5833), center = Vector3.new(0, 4, 0), material = M.Leather },
		{ role = "GymTimber", mesh = "rbxassetid://97700650537167", size = Vector3.new(4.0468, 1.3618, 0.4), center = Vector3.new(0, 5.6791, 0) },
		{ role = "GymSteel", mesh = "rbxassetid://86868350528235", size = Vector3.new(6.6, 3.1268, 3.56), center = Vector3.new(0, 1.5634, 0) },
		{ role = "GymSteelLight", mesh = "rbxassetid://94699125775963", size = Vector3.new(5.4996, 5.0503, 0.68), center = Vector3.new(0, 2.7149, 0) },
	},
	-- 9.2 long, 6.1 tall. Model asset 71701761232269.
	vaulting_box = {
		{ role = "GymTimber", mesh = "rbxassetid://123322334598858", size = Vector3.new(9.1528, 5.02, 4.3783), center = Vector3.new(0, 2.54, 0) },
		{ role = "GymTimberDark", mesh = "rbxassetid://97320760354982", size = Vector3.new(9.1, 4.13, 4.4025), center = Vector3.new(0, 2.54, 0) },
		{ role = "GymVinyl", mesh = "rbxassetid://129540944552883", size = Vector3.new(7.04, 1.06, 3.54), center = Vector3.new(0, 5.57, 0), material = M.Leather },
		{ role = "GymLine", mesh = "rbxassetid://80527517001264", size = Vector3.new(4.4, 0.12, 3.6), center = Vector3.new(0, 5.36, 0) },
	},
	-- 4.8 wide, its high end toward +Z. Model asset 116377654418296.
	springboard = {
		{ role = "GymSteel", mesh = "rbxassetid://96039084564504", size = Vector3.new(4.24, 0.22, 3.1), center = Vector3.new(0, 0.11, 0.05) },
		{ role = "GymSteelLight", mesh = "rbxassetid://109423131706783", size = Vector3.new(3.6575, 1.0587, 0.6243), center = Vector3.new(0.0011, 0.62, 0.9513) },
		{ role = "GymTimber", mesh = "rbxassetid://102787613457223", size = Vector3.new(4.8, 1.2741, 3.2981), center = Vector3.new(0, 0.8406, 0.0227) },
		{ role = "GymPaint", mesh = "rbxassetid://129186982289945", size = Vector3.new(4.1, 0.9754, 2.579), center = Vector3.new(-0, 1.0411, 0.3714) },
		{ role = "GymLine", mesh = "rbxassetid://104848583618274", size = Vector3.new(4.1, 0.1228, 0.2062), center = Vector3.new(0, 1.3975, 1.1812) },
	},
	-- 1.2 across. Model asset 79505750780325.
	desk_bell = {
		{ role = "GymSteel", mesh = "rbxassetid://86062843299495", size = Vector3.new(1.2, 1.03, 1.2), center = Vector3.new(0, 0.515, 0) },
		{ role = "GymSteelLight", mesh = "rbxassetid://129843466520481", size = Vector3.new(1.06, 0.55, 1.06), center = Vector3.new(0, 0.535, 0) },
	},
	-- Two towels, 2.2 wide. Model asset 89751480087916.
	folded_towel = {
		{ role = "GymWainscot", mesh = "rbxassetid://115262674477931", size = Vector3.new(2.2, 0.465, 1.9075), center = Vector3.new(0, 0.2325, 0) },
		{ role = "GymLine", mesh = "rbxassetid://134203498664890", size = Vector3.new(1.9, 0.3075, 1.5038), center = Vector3.new(0, 0.6262, -0.0769) },
	},
	-- 1.95 tall. Model asset 101787340356117.
	sports_bottle = {
		{ role = "GymVinyl", mesh = "rbxassetid://115253498046687", size = Vector3.new(0.84, 1.42, 0.8272), center = Vector3.new(0, 0.71, 0) },
		{ role = "GymPaint", mesh = "rbxassetid://90534070283270", size = Vector3.new(0.76, 0.59, 0.7485), center = Vector3.new(0, 1.675, 0) },
		{ role = "GymLine", mesh = "rbxassetid://134143490989409", size = Vector3.new(0.87, 0.26, 0.8568), center = Vector3.new(0, 0.33, 0) },
	},
	-- A graduation cap: board 12.4 square, tassel at +X. Model asset 131301955489399.
	mortarboard = {
		{ role = "GymPaint", mesh = "rbxassetid://83623877073460", size = Vector3.new(17.354, 4.7, 17.354), center = Vector3.new(0, 2.35, 0) },
		{ role = "GymLine", mesh = "rbxassetid://128096316742924", size = Vector3.new(10.7713, 6.1967, 2), center = Vector3.new(4.3856, 2.1816, 0) },
	},
	-- 12.1 square, 1.45 thick. The piping (GymLine) is 0.4% under its modelled
	-- size, which keeps it beneath the corner patches. Model asset 98770070185747.
	crash_mat = {
		{ role = "GymPaint", mesh = "rbxassetid://81357611020542", size = Vector3.new(12.1, 1.45, 12.1), center = Vector3.new(0, 0.725, 0), material = M.Leather },
		{ role = "GymLine", mesh = "rbxassetid://73415530827237", size = Vector3.new(12.2, 1.129, 12.2), center = Vector3.new(0, 0.9107, 0) },
		{ role = "GymWainscot", mesh = "rbxassetid://122231326006755", size = Vector3.new(12.24, 1.43, 12.24), center = Vector3.new(0, 0.777, 0) },
		{ role = "GymSteelLight", mesh = "rbxassetid://140310177502134", size = Vector3.new(12.86, 0.371, 12.86), center = Vector3.new(0, 0.7255, 0) },
	},
	-- The training dummy's foot, 4.4 across, 1.98 tall. Model asset 87431420994420.
	dummy_base = {
		{ role = "GymSteel", mesh = "rbxassetid://129166190950470", size = Vector3.new(4.4, 1.98, 4.4), center = Vector3.new(0, 0.99, 0) },
		{ role = "GymWainscot", mesh = "rbxassetid://123402498563876", size = Vector3.new(4, 0.26, 4), center = Vector3.new(0, 0.85, 0) },
		{ role = "GymSteelLight", mesh = "rbxassetid://99394869649269", size = Vector3.new(2.66, 0.75, 2.3036), center = Vector3.new(0, 1.375, 0) },
	},
	-- A buttoned wall pad, 2.6 by 10.55, back on z = 0. Model asset 118681624013522.
	tufted_pad = {
		{ role = "GymPaint", mesh = "rbxassetid://117330554978046", size = Vector3.new(2.6, 10.55, 0.95), center = Vector3.new(0, 5.275, -0.475) },
		{ role = "GymLine", mesh = "rbxassetid://115677893215826", size = Vector3.new(0.5, 8.05, 0.22), center = Vector3.new(0, 5.275, -0.66) },
	},
	-- Six lamps on a post, 11.6 wide, facing -Z. Model asset 110689981704820.
	floodlight = {
		{ role = "GymSteel", mesh = "rbxassetid://100143197689265", size = Vector3.new(11, 9.5312, 4.4), center = Vector3.new(0, 4.7656, 0) },
		{ role = "GymSteelLight", mesh = "rbxassetid://84510265183915", size = Vector3.new(10.995, 8.9317, 3.785), center = Vector3.new(0, 5.0158, 0) },
		{ role = "Crystal", mesh = "rbxassetid://123265439893778", size = Vector3.new(10.47, 3.7419, 0.9192), center = Vector3.new(0, 7.5127, -0.6167) },
	},
	-- A hollow lampshade, 6.2 across, 2.6 tall. Use ART.lampShade. Model asset 77579016037119.
	pendant_shade = {
		{ role = "GymLampShade", mesh = "rbxassetid://106548414320975", size = Vector3.new(6.2, 2.6, 6.2), center = Vector3.new(0, 1.3, 0) },
	},
	-- 2.4 wide, 5 tall. Model asset 82154295923372.
	school_chair = {
		{ role = "GymTimber", mesh = "rbxassetid://121806727881538", size = Vector3.new(2.3, 2.95, 2.38), center = Vector3.new(0, 3.425, -0.01) },
		{ role = "GymSteel", mesh = "rbxassetid://100018992074559", size = Vector3.new(2.2725, 4.5912, 2.5333), center = Vector3.new(-0, 2.3179, 0.0172) },
		{ role = "GymPaint", mesh = "rbxassetid://93474774220061", size = Vector3.new(2.3701, 0.235, 2.6332), center = Vector3.new(0, 0.0996, 0.0176) },
	},
} :: { [string]: { MeshPiece } }

local meshTemplates: { [string]: MeshPart } = {}

-- Yields the first time a mesh is used. Parts are named `<prefix>_<role>` and
-- returned in the table's order. `scale` may stretch an axis; `colors` nudges a
-- role's colour (see ART.shade).
function ART.meshProp(parent: Instance, prop: string, prefix: string, origin: CFrame, scale: number | Vector3, colors: { [string]: Color3 }?): { MeshPart }
	local pieces = ART.MESHES[prop]
	assert(pieces, "unknown mesh prop: " .. prop)
	local by = if typeof(scale) == "Vector3" then scale else Vector3.one * scale
	local made: { MeshPart } = {}
	for _, piece in pieces do
		local template = meshTemplates[piece.mesh]
		if not template then
			template = AssetService:CreateMeshPartAsync(Content.fromUri(piece.mesh), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
				RenderFidelity = if piece.precise then Enum.RenderFidelity.Precise else Enum.RenderFidelity.Automatic,
			})
			meshTemplates[piece.mesh] = template
		end
		local pal = ART.PAL[piece.role]
		local part = template:Clone()
		part.Name = prefix .. "_" .. piece.role
		part.Anchored = true
		part.Massless = true
		part.Material = piece.material or pal[1]
		part.Color = (colors and colors[piece.role]) or pal[2]
		part.Size = piece.size * by
		part.CFrame = origin * CFrame.new(piece.center * by)
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Parent = parent
		table.insert(made, part)
	end
	return made
end

-- Whether a part is one of ART.MESHES, for the audits.
function ART.isMeshProp(part: Instance): boolean
	if part:IsA("MeshPart") then
		for _, pieces in ART.MESHES do
			for _, piece in pieces do
				if piece.mesh == part.MeshId then
					return true
				end
			end
		end
	end
	return false
end

-- The one cone of the game. `origin` is the middle of the base's underside. Part
-- names start with "Cone": the scatter pass finds them by it.
function ART.cone(parent: Instance, origin: CFrame, scale: number)
	ART.meshProp(parent, "training_cone", "Cone", origin, scale)
end

local PALE_BALL = 0.75 -- HSV value over which white seams stop showing

-- A panelled practice ball centred on `center`, whose rotation turns the seams.
function ART.ball(parent: Instance, prefix: string, center: CFrame, diameter: number, role: string)
	local color = ART.PAL[role][2]
	local _, _, value = color:ToHSV()
	ART.meshProp(parent, "practice_ball", prefix, center * CFrame.new(0, -diameter / 2, 0), diameter, {
		GymVinyl = color,
		GymLine = if value > PALE_BALL then ART.PAL.GymPaint[2] else nil,
	})
end

local SHADE_WIDTH, SHADE_HEIGHT = 6.2, 2.6

-- A pendant lampshade. `rim` is the middle of its open underside: the glowing
-- disc sits just inside. Keeps the name the dress and lighting passes look for.
function ART.lampShade(parent: Instance, rim: CFrame, width: number, height: number): MeshPart
	local across = width / SHADE_WIDTH
	local shade = ART.meshProp(parent, "pendant_shade", "Lamp", rim, Vector3.new(across, height / SHADE_HEIGHT, across))[1]
	shade.Name = "LampShade"
	shade.CastShadow = false
	return shade
end

----------------------------------------------------------------------
-- Assets
----------------------------------------------------------------------
-- One asset = one Model in its kit folder, authored in the local space of the
-- greybox piece it will replace:
--   origin  = centre of the greybox box's footprint, at floor level, +Y up,
--             local X along the box's Size.X, local Z along its Size.Z
--   GreyboxRef = an invisible part the exact size of that greybox box, at
--             `refOffset` (the box centre in local space). It is the model's
--             PrimaryPart, so the swap can drop the model onto a greybox part
--             with `model:PivotTo(greyboxPart.CFrame)`.
-- Re-running a kit rebuilds its assets in place (same name = replaced).
type AssetDef = {
	kit: string, -- kit folder, e.g. "Kit_Rocks"
	name: string, -- e.g. "Cover_Low_A"
	at: Vector3, -- world position of the asset origin (on the stage floor)
	yaw: number?, -- degrees about Y for display
	greybox: Vector3, -- size of the greybox box this asset stands for
	refOffset: Vector3?, -- box centre in local space; default (0, greybox.Y/2, 0)
	class: string, -- greybox prefix it replaces: "Cover", "Core", "Gate", ...
	note: string?, -- one line shown on the sign
	build: (model: Model, origin: CFrame) -> (),
}

function ART.asset(def: AssetDef): Model
	local folder = ART.folder(def.kit)
	local old = folder:FindFirstChild(def.name)
	if old then
		old:Destroy()
	end
	local origin = CFrame.new(def.at) * CFrame.Angles(0, math.rad(def.yaw or 0), 0)

	local model = Instance.new("Model")
	model.Name = def.name

	local ref = Instance.new("Part")
	ref.Name = "GreyboxRef"
	ref.Anchored = true
	ref.Size = def.greybox
	ref.CFrame = origin * CFrame.new(def.refOffset or Vector3.new(0, def.greybox.Y / 2, 0))
	ref.Transparency = 1
	ref.CanCollide = false
	ref.CanQuery = false
	ref.CanTouch = false
	ref.CastShadow = false
	ref.Parent = model
	model.PrimaryPart = ref

	def.build(model, origin)

	local count = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d ~= ref then
			count += 1
		end
	end
	model:SetAttribute("ArtClass", def.class)
	model:SetAttribute("GreyboxSize", def.greybox)
	model:SetAttribute("PartCount", count)
	if def.note then
		model:SetAttribute("Note", def.note)
	end
	model.Parent = folder

	ART.sign(def.kit, def.name, def.at, def.greybox, count, def.note)
	return model
end

-- A floor sign in front of (‑Z of) the asset: its name, the greybox size it
-- stands for, its part count and a note.
function ART.sign(kit: string, name: string, at: Vector3, greybox: Vector3, count: number, note: string?)
	local signs = ART.folder("_Signs")
	local id = kit .. "." .. name
	local old = signs:FindFirstChild(id)
	if old then
		old:Destroy()
	end
	local depth = math.max(greybox.X, greybox.Z) / 2 + 9
	local plate = ART.prim(signs, {
		role = "StageSign",
		name = id,
		-- A Top-face SurfaceGui reads along the part's local Z, so the plate is
		-- long in Z and turned to run along the strip.
		size = Vector3.new(7, 0.4, 16),
		cf = CFrame.new(at.X, ART.FLOOR_Y + 0.2, at.Z - depth) * CFrame.Angles(0, math.rad(-90), 0),
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Parent = plate
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Rotation = 180 -- upright for a viewer standing on the -Z side
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(235, 235, 240)
	label.Text = string.format(
		"%s\ngreybox %g x %g x %g  ·  %d parts%s",
		name,
		greybox.X,
		greybox.Y,
		greybox.Z,
		count,
		if note then "\n" .. note else ""
	)
	label.Parent = gui
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.04, 0)
	pad.PaddingRight = UDim.new(0.04, 0)
	pad.PaddingTop = UDim.new(0.08, 0)
	pad.PaddingBottom = UDim.new(0.08, 0)
	pad.Parent = label
end

----------------------------------------------------------------------
-- Breakables
----------------------------------------------------------------------
-- A breakable wall is ONE BasePart in the game (tag BreakableWall), and the
-- wall-visuals client tints and fades that part. The designer's convention for
-- multi-part art, which a later code change will follow:
--   Body     the greybox Block at its exact size: visible, the main mass, and
--            the face the fossil / key glyph is drawn on. In the game this is
--            the tagged part. In the showcase it is NOT tagged.
--   Deco_<n> BaseParts parented directly under Body: take the damage tint and
--            the fade with it.
--   Seam_<n> glow strips parented directly under Body: fade only, no tint.
-- At most ART.MAX_WALL_CHILDREN children, none more than 1 stud outside the Body
-- box (tall cover and spires: 3 studs above +12, designer ruling 2026-11-18),
-- none over the glyph square on the two broad faces (the pair across the thinnest
-- horizontal axis; the square is 0.7 x min(face width, face height), centred).
-- The game client sets no limit; this keeps a wall cheap. 12 is still the norm:
-- the ceiling went to 16 on 2026-12-24 for the gym theme's roller shutter, whose
-- slats cannot cross the key square and so cost two parts each.
ART.MAX_WALL_CHILDREN = 16

type BreakableDef = {
	kit: string,
	name: string,
	at: Vector3,
	yaw: number?,
	size: Vector3, -- the greybox Block
	sink: number?, -- studs the box sits below the floor (cover: 1)
	bodyRole: string,
	class: string,
	note: string?,
	build: (body: BasePart, origin: CFrame) -> (),
}

function ART.breakable(def: BreakableDef): Model
	local sink = def.sink or 0
	local model = ART.asset({
		kit = def.kit,
		name = def.name,
		at = def.at,
		yaw = def.yaw,
		greybox = def.size,
		refOffset = Vector3.new(0, def.size.Y / 2 - sink, 0),
		class = def.class,
		note = def.note,
		build = function(asset, origin)
			local body = ART.prim(asset, {
				role = def.bodyRole,
				name = "Body",
				size = def.size,
				cf = origin * CFrame.new(0, def.size.Y / 2 - sink, 0),
			})
			def.build(body, origin)
			local children = 0
			for _, child in body:GetChildren() do
				if child:IsA("BasePart") then
					assert(
						child.Name:match("^Deco_%d+$") or child.Name:match("^Seam_%d+$"),
						def.name .. ": child of Body must be Deco_<n> or Seam_<n>, got " .. child.Name
					)
					children += 1
				end
			end
			assert(
				children <= ART.MAX_WALL_CHILDREN,
				def.name .. ": more than " .. ART.MAX_WALL_CHILDREN .. " children under Body"
			)
		end,
	})
	model:SetAttribute("Breakable", true)
	return model
end

-- The game's damage look, applied by hand for review. `fraction` is the lerp
-- toward the damage tint (cracked 0.30, critical 0.60); `transparency` is the
-- part transparency (critical 0.15, regen ghost 0.82).
local DAMAGE_TINT = Color3.fromRGB(46, 38, 32)
function ART.damage(model: Model, fraction: number, transparency: number)
	local body = model:FindFirstChild("Body") :: BasePart
	local function apply(part: BasePart, tint: boolean)
		if tint then
			part.Color = part.Color:Lerp(DAMAGE_TINT, fraction)
		end
		part.Transparency = math.max(part.Transparency, transparency)
	end
	apply(body, true)
	for _, child in body:GetChildren() do
		if child:IsA("BasePart") then
			apply(child, child.Name:match("^Deco_") ~= nil)
		end
	end
end

-- Tile colours a letter is drawn in, both palettes (Shared/Core/Colors).
ART.TILE = {
	default = {
		red = Color3.fromHex("#dc2626"),
		green = Color3.fromHex("#16a34a"),
		blue = Color3.fromHex("#2563eb"),
		wild = Color3.fromHex("#eab308"),
	},
	high_contrast = {
		red = Color3.fromRGB(213, 94, 0),
		green = Color3.fromRGB(0, 158, 115),
		blue = Color3.fromRGB(0, 114, 178),
		wild = Color3.fromRGB(240, 228, 66),
	},
}

-- The fossil / key glyph as the game draws it on a wall's two broad faces
-- (BreakableWallVisuals + FossilConstants.Glyph), for testing a rock's read.
function ART.glyph(body: BasePart, letter: string, tile: string, palette: string?)
	local size = body.Size
	local faces, faceWidth
	if size.X < size.Z then
		faces, faceWidth = { Enum.NormalId.Right, Enum.NormalId.Left }, size.Z
	else
		faces, faceWidth = { Enum.NormalId.Front, Enum.NormalId.Back }, size.X
	end
	local tint = ART.TILE[palette or "default"][tile]:Lerp(Color3.new(1, 1, 1), 0.35)
	for _, face in faces do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "TestGlyph"
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 24
		gui.LightInfluence = 0
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0.5)
		local side = math.min(faceWidth, size.Y) * 0.7 * 24
		label.Size = UDim2.fromOffset(side, side)
		label.TextScaled = true
		label.Font = Enum.Font.GothamBlack
		label.Text = letter
		label.TextColor3 = tint
		label.TextTransparency = 0.1
		label.Parent = gui
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 3
		stroke.Color = Color3.fromRGB(20, 16, 12)
		stroke.Parent = label
		gui.Parent = body
	end
end

-- A stand-in letter block (4 x 4 x 4, glyph on every face) for judging art
-- against the letters. Untagged: the game does not know it exists.
function ART.letterBlock(parent: Instance, position: Vector3, letter: string, tile: string, palette: string?): Part
	local color = ART.TILE[palette or "default"][tile]
	local block = Instance.new("Part")
	block.Name = "TestLetter_" .. letter
	block.Anchored = true
	block.Size = Vector3.new(4, 4, 4)
	block.CFrame = CFrame.new(position) * CFrame.Angles(math.rad(12), math.rad(25), 0)
	block.Material = Enum.Material.SmoothPlastic
	block.Color = color
	block.CanCollide = false
	block.CanQuery = false
	block.CanTouch = false
	block.TopSurface = Enum.SurfaceType.Smooth
	block.BottomSurface = Enum.SurfaceType.Smooth
	for _, face in Enum.NormalId:GetEnumItems() do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.LightInfluence = 0
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 24
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundColor3 = color:Lerp(Color3.new(0, 0, 0), 0.45)
		label.BorderSizePixel = 0
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.Text = letter
		label.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.7)
		label.Parent = gui
		gui.Parent = block
	end
	block.Parent = parent
	return block
end

-- Wrap a whole kit run in one undo waypoint.
function ART.run(label: string, fn: () -> ())
	local ok, recording = pcall(function()
		return ChangeHistoryService:TryBeginRecording(label)
	end)
	local success, err = pcall(fn)
	if ok and recording then
		ChangeHistoryService:FinishRecording(
			recording,
			if success then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel
		)
	end
	if not success then
		error(err, 0)
	end
end

-- Part counts and bounds of every asset in a kit, for the artist's own report.
function ART.report(kit: string): string
	local lines = {}
	for _, model in ART.folder(kit):GetChildren() do
		if model:IsA("Model") then
			local _, size = model:GetBoundingBox()
			table.insert(
				lines,
				string.format(
					"%s parts=%d bounds(%.1f, %.1f, %.1f) greybox(%s)",
					model.Name,
					model:GetAttribute("PartCount") or -1,
					size.X,
					size.Y,
					size.Z,
					tostring(model:GetAttribute("GreyboxSize"))
				)
			)
		end
	end
	table.sort(lines)
	return table.concat(lines, "\n")
end

----------------------------------------------------------------------
-- Dressing the island
----------------------------------------------------------------------
-- The second half of the kit: putting the art on the real greybox. A dress
-- pass is one file under dress/ that owns a named pass ("Dress_Rocks", ...).
-- Everything a pass does is recorded so `ART.undress(pass)` puts the greybox
-- back exactly, and `ART.dress` undresses first, so re-running a file is safe.
--
-- A pass may do four things, all through the helpers below:
--   place   clone a showcase asset onto a greybox part (the part is hidden
--           and stays the collision); the clone lives in the art folder
--   adopt   turn a BreakableWall greybox part into an asset's Body: the part
--           takes the Body's material and colour and gets its Deco_/Seam_
--           children. The part keeps its tag, attributes, size and place
--   skin    give a greybox part a palette role and leave it visible
--   hide    make a greybox part invisible (it still collides)
-- and it may build bespoke art with ART.prim into `ART.dressFolder(pass)`.
-- No helper moves, resizes, renames, re-tags or deletes a greybox part.
ART.ISLAND_NAME = "IslandReview"
ART.READY_ROOM_NAME = "IslandReviewReadyRoom"
ART.DRESS_ROOT_NAME = "IslandReviewArt"
-- A fitted clone stretched beyond this on any axis is reported by ART.audit:
-- past it a rock stops looking like the rock the artist made.
ART.FIT_MIN = 0.6
ART.FIT_MAX = 1.6

local ATTR_PASS = "ArtPass"
local ATTR_COLOR = "ArtOrigColor"
local ATTR_MATERIAL = "ArtOrigMaterial"
local ATTR_TRANSPARENCY = "ArtOrigTransparency"
local ATTR_ADDED = "ArtAdded" -- on a Deco_/Seam_ child a pass parented under a wall
local ATTR_FOR = "ArtFor" -- on a placed model: the greybox part's name
local ATTR_STRETCH = "ArtStretch" -- on a placed / adopted piece: the fit scale

function ART.island(): Model
	local arena = workspace:FindFirstChild("Arena")
	local island = arena and arena:FindFirstChild(ART.ISLAND_NAME)
	assert(island and island:IsA("Model"), "Workspace.Arena." .. ART.ISLAND_NAME .. " is missing")
	return island
end

function ART.readyRoom(): Model?
	local arena = workspace:FindFirstChild("Arena")
	return arena and arena:FindFirstChild(ART.READY_ROOM_NAME) :: Model?
end

-- Centre of the island at the top of the walkable floor.
function ART.islandCenter(): Vector3
	local island = ART.island()
	return Vector3.new(
		island:GetAttribute("CenterX") :: number,
		island:GetAttribute("FloorY") :: number,
		island:GetAttribute("CenterZ") :: number
	)
end

-- Greybox parts of the island whose name starts with `prefix`, in a stable
-- order (names repeat on the island, so order by position, not by name).
function ART.greybox(prefix: string): { BasePart }
	local found = {}
	for _, d in ART.island():GetDescendants() do
		if d:IsA("BasePart") and d.Name:sub(1, #prefix) == prefix and not d:GetAttribute(ATTR_ADDED) then
			table.insert(found, d)
		end
	end
	table.sort(found, function(a, b)
		if a.Name ~= b.Name then
			return a.Name < b.Name
		end
		if a.Position.X ~= b.Position.X then
			return a.Position.X < b.Position.X
		end
		return a.Position.Z < b.Position.Z
	end)
	return found
end

-- Where a pass keeps the art it builds: Workspace.IslandReviewArt.<pass>.
-- Outside Workspace.Arena on purpose, so no arena scan ever walks it.
function ART.dressFolder(pass: string): Folder
	local root = workspace:FindFirstChild(ART.DRESS_ROOT_NAME)
	if not root then
		root = Instance.new("Folder")
		root.Name = ART.DRESS_ROOT_NAME
		root.Parent = workspace
	end
	local folder = root:FindFirstChild(pass)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = pass
		folder.Parent = root
	end
	return folder
end

-- The horizontal direction from `part` to the island centre, in the part's
-- own space. Its largest component says which local face looks inward.
function ART.towardCenter(part: BasePart): Vector3
	local c = ART.islandCenter()
	local world = Vector3.new(c.X - part.Position.X, 0, c.Z - part.Position.Z)
	if world.Magnitude < 1e-3 then
		return Vector3.zero
	end
	return part.CFrame:VectorToObjectSpace(world.Unit)
end

local function claim(pass: string, part: BasePart)
	local owner = part:GetAttribute(ATTR_PASS)
	assert(
		owner == nil or owner == pass,
		string.format("%s is already dressed by %s; %s must not touch it", part.Name, tostring(owner), pass)
	)
	if owner == nil then
		part:SetAttribute(ATTR_PASS, pass)
		part:SetAttribute(ATTR_COLOR, part.Color)
		part:SetAttribute(ATTR_MATERIAL, part.Material.Name)
		part:SetAttribute(ATTR_TRANSPARENCY, part.Transparency)
	end
end

-- Make a greybox part invisible. It keeps colliding and answering raycasts.
function ART.hide(pass: string, part: BasePart)
	claim(pass, part)
	part.Transparency = 1
end

-- Give a greybox part a palette role and leave it visible.
function ART.skin(pass: string, part: BasePart, role: string, color: Color3?)
	local pal = ART.PAL[role]
	assert(pal, "unknown palette role: " .. tostring(role))
	claim(pass, part)
	part.Material = pal[1]
	part.Color = color or pal[2]
end

local function showcaseAsset(kit: string, asset: string): Model
	local folder = ART.root():FindFirstChild(kit)
	local model = folder and folder:FindFirstChild(asset)
	assert(model and model:IsA("Model"), "no showcase asset " .. kit .. "/" .. asset .. " (run the kit first)")
	return model
end

-- Move one part from `from`'s space into `to`'s space, stretching by `scale`
-- per axis of that space. A rotated part cannot be sheared, so each of its
-- own axes takes the stretch along the direction it points in.
local function refit(part: BasePart, from: CFrame, to: CFrame, scale: Vector3)
	local rel = from:ToObjectSpace(part.CFrame)
	local function along(axis: Vector3): number
		return (axis * scale).Magnitude
	end
	local fx, fy, fz = along(rel.XVector), along(rel.YVector), along(rel.ZVector)
	if part:IsA("Part") and part.Shape == Enum.PartType.Ball then
		local f = (fx + fy + fz) / 3
		fx, fy, fz = f, f, f
	elseif part:IsA("Part") and part.Shape == Enum.PartType.Cylinder then
		local f = (fy + fz) / 2
		fy, fz = f, f
	end
	part.Size = Vector3.new(part.Size.X * fx, part.Size.Y * fy, part.Size.Z * fz)
	part.CFrame = to * CFrame.new(rel.Position * scale) * rel.Rotation
end

local function stretchOf(scale: Vector3): string
	return string.format("%.2f, %.2f, %.2f", scale.X, scale.Y, scale.Z)
end

type PlaceOpts = {
	name: string?, -- model name in the art folder; default "<part>__<asset>"
	turn: number?, -- 0 / 90 / 180 / 270 about the box's Y: which way the asset faces
	at: CFrame?, -- the box's CFrame, if not the part's own (a Cylinder lying on its side)
	size: Vector3?, -- the box's size, if not the part's own
	keepVisible: boolean?, -- true leaves the greybox part visible under the art
}

-- Clone showcase asset `kit`/`asset` onto a greybox part: the clone's
-- GreyboxRef is stretched to the part's box and laid over it, every art part
-- following. The greybox part is hidden and stays the collision. Returns the
-- clone, which lives in the pass's art folder.
function ART.place(pass: string, kit: string, asset: string, part: BasePart, opts: PlaceOpts?): Model
	local o: PlaceOpts = opts or {}
	local source = showcaseAsset(kit, asset)
	local clone = source:Clone()
	local ref = clone.PrimaryPart
	assert(ref and ref.Name == "GreyboxRef", asset .. " has no GreyboxRef")

	local turn = (o.turn or 0) % 360
	assert(turn % 90 == 0, "turn must be a multiple of 90")
	local box = o.size or part.Size
	local boxCf = (o.at or part.CFrame) * CFrame.Angles(0, math.rad(turn), 0)
	if turn % 180 ~= 0 then
		box = Vector3.new(box.Z, box.Y, box.X)
	end
	local scale = box / ref.Size

	local from = ref.CFrame
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") and d ~= ref then
			refit(d, from, boxCf, scale)
		elseif d:IsA("SurfaceGui") and d.Name == "TestGlyph" then
			d:Destroy()
		end
	end
	ref.Size = box
	ref.CFrame = boxCf

	clone.Name = o.name or (part.Name .. "__" .. asset)
	clone:SetAttribute(ATTR_FOR, part.Name)
	clone:SetAttribute(ATTR_STRETCH, stretchOf(scale))
	clone.Parent = ART.dressFolder(pass)
	if not o.keepVisible then
		ART.hide(pass, part)
	else
		claim(pass, part)
	end
	return clone
end

-- Turn a BreakableWall greybox part into the Body of breakable asset
-- `kit`/`asset`: the part takes the Body's material and colour, and clones of
-- the Body's Deco_/Seam_ children are stretched to the part and parented
-- under it. `flip` turns the decoration 180 degrees about the part's Y.
function ART.adopt(pass: string, kit: string, asset: string, wall: BasePart, flip: boolean?)
	local source = showcaseAsset(kit, asset)
	local body = source:FindFirstChild("Body")
	assert(body and body:IsA("BasePart"), asset .. " is not a breakable asset (no Body)")
	claim(pass, wall)
	wall.Material = body.Material
	wall.Color = body.Color

	local scale = wall.Size / body.Size
	local to = wall.CFrame * CFrame.Angles(0, if flip then math.pi else 0, 0)
	for _, child in body:GetChildren() do
		if child:IsA("BasePart") then
			local piece = child:Clone()
			refit(piece, body.CFrame, to, scale)
			piece:SetAttribute(ATTR_ADDED, pass)
			piece:SetAttribute(ATTR_STRETCH, stretchOf(scale))
			piece.Parent = wall
		end
	end
end

-- Put back everything `pass` did: its art folder goes, the Deco_/Seam_
-- children it added go, and every greybox part it claimed gets its original
-- colour, material and transparency back.
function ART.undress(pass: string)
	local root = workspace:FindFirstChild(ART.DRESS_ROOT_NAME)
	local folder = root and root:FindFirstChild(pass)
	if folder then
		folder:Destroy()
	end
	local scopes: { Instance } = { ART.island() }
	local ready = ART.readyRoom()
	if ready then
		table.insert(scopes, ready)
	end
	for _, scope in scopes do
		for _, d in scope:GetDescendants() do
			if d:IsA("BasePart") then
				if d:GetAttribute(ATTR_ADDED) == pass then
					d:Destroy()
				elseif d:GetAttribute(ATTR_PASS) == pass then
					d.Color = d:GetAttribute(ATTR_COLOR) :: Color3
					d.Material = (Enum.Material :: any)[d:GetAttribute(ATTR_MATERIAL) :: string]
					d.Transparency = d:GetAttribute(ATTR_TRANSPARENCY) :: number
					d:SetAttribute(ATTR_PASS, nil)
					d:SetAttribute(ATTR_COLOR, nil)
					d:SetAttribute(ATTR_MATERIAL, nil)
					d:SetAttribute(ATTR_TRANSPARENCY, nil)
				end
			end
		end
	end
end

-- Run a dress pass: one undo waypoint, undressed first, audited after.
-- Returns the audit text, so `return ART.dress(...)` reports from the file.
function ART.dress(pass: string, fn: (folder: Folder) -> ()): string
	ART.run(pass, function()
		ART.undress(pass)
		fn(ART.dressFolder(pass))
	end)
	return ART.audit(pass)
end

-- What a pass left behind, checked against the rules every art part obeys.
-- "problems: 0" is the done condition for a pass.
function ART.audit(pass: string): string
	local CollectionService = game:GetService("CollectionService")
	local problems = {}
	local artParts, models, adopted, hidden, skinned, deco = 0, 0, 0, 0, 0, 0
	local function note(text: string)
		if #problems < 40 then
			table.insert(problems, text)
		end
	end
	local function checkArt(d: BasePart)
		artParts += 1
		if not d.Anchored then
			note(d:GetFullName() .. " is not anchored")
		end
		if d.CanCollide or d.CanQuery or d.CanTouch then
			note(d:GetFullName() .. " collides, answers queries or touches")
		end
		if #CollectionService:GetTags(d) > 0 then
			note(d:GetFullName() .. " carries a tag")
		end
		if d:GetAttribute("ArenaId") ~= nil then
			note(d:GetFullName() .. " carries an ArenaId")
		end
	end
	local function checkStretch(inst: Instance)
		local text = inst:GetAttribute(ATTR_STRETCH)
		if type(text) ~= "string" then
			return
		end
		for number in text:gmatch("[%d%.]+") do
			local f = tonumber(number) :: number
			if f < ART.FIT_MIN or f > ART.FIT_MAX then
				note(string.format("%s is stretched (%s)", inst:GetFullName(), text))
				break
			end
		end
	end

	local root = workspace:FindFirstChild(ART.DRESS_ROOT_NAME)
	local folder = root and root:FindFirstChild(pass)
	if folder then
		for _, d in folder:GetDescendants() do
			if d:IsA("BasePart") then
				checkArt(d)
			elseif d:IsA("Model") then
				if d:GetAttribute(ATTR_FOR) ~= nil then
					models += 1
					checkStretch(d)
				end
			end
		end
	end
	local scopes: { Instance } = { ART.island() }
	local ready = ART.readyRoom()
	if ready then
		table.insert(scopes, ready)
	end
	for _, scope in scopes do
		for _, d in scope:GetDescendants() do
			if d:IsA("BasePart") then
				if d:GetAttribute(ATTR_ADDED) == pass then
					deco += 1
					checkArt(d)
					if not (d.Name:match("^Deco_%d+$") or d.Name:match("^Seam_%d+$")) then
						note(d:GetFullName() .. " is under a wall but not named Deco_<n> or Seam_<n>")
					end
				elseif d:GetAttribute(ATTR_PASS) == pass then
					if d.Transparency >= 1 then
						hidden += 1
					elseif CollectionService:HasTag(d, "BreakableWall") then
						adopted += 1
						local count = 0
						for _, child in d:GetChildren() do
							if child:IsA("BasePart") then
								count += 1
								if count == 1 then
									checkStretch(child)
								end
							end
						end
						if count > ART.MAX_WALL_CHILDREN then
							note(d.Name .. " has more than " .. ART.MAX_WALL_CHILDREN .. " art children")
						end
					else
						skinned += 1
					end
				end
			end
		end
	end
	return string.format(
		"%s: %d art parts in the folder (%d placed models), %d walls adopted with %d children, %d greybox hidden, %d skinned\nproblems: %d%s",
		pass,
		artParts,
		models,
		adopted,
		deco,
		hidden,
		skinned,
		#problems,
		if #problems > 0 then "\n  " .. table.concat(problems, "\n  ") else ""
	)
end

-- Greybox parts no pass has claimed yet and that a player can still see:
-- the lead's list of what is left to dress.
function ART.undressed(): string
	local counts: { [string]: number } = {}
	local scopes: { Instance } = { ART.island() }
	local ready = ART.readyRoom()
	if ready then
		table.insert(scopes, ready)
	end
	for _, scope in scopes do
		for _, d in scope:GetDescendants() do
			if
				d:IsA("BasePart")
				and d.Transparency < 1
				and d:GetAttribute(ATTR_PASS) == nil
				and d:GetAttribute(ATTR_ADDED) == nil
			then
				local key = (d.Name:gsub("_%d+$", ""))
				counts[key] = (counts[key] or 0) + 1
			end
		end
	end
	local lines = {}
	for key, count in counts do
		table.insert(lines, string.format("%s x%d", key, count))
	end
	table.sort(lines)
	return if #lines > 0 then table.concat(lines, "\n") else "nothing left"
end

----------------------------------------------------------------------
-- Points of interest
----------------------------------------------------------------------
-- A POI is a landmark with no greybox box of its own, so it carries its own
-- proposed collision: a few invisible boxes named Collide_<n> (ART.proxy). The
-- visible art still does not collide. `footprint` is the box the whole piece
-- fits in (its GreyboxRef), and `placement` says where it may stand:
--   "rim"       on or just outside the ridge ring, any height
--   "outside"   beyond the ring: floating, or on another island
--   "playfield" inside the ring: nothing above +12, lanes and letter bands clear
--   "hub"       lobby, ready room or a future level; no arena rules apply
type PoiDef = {
	kit: string?, -- showcase folder; default "Kit_POI" (the gym theme uses "Kit_GymPOI")
	name: string,
	at: Vector3,
	yaw: number?,
	footprint: Vector3,
	placement: string,
	note: string?,
	build: (model: Model, origin: CFrame) -> (),
}

local POI_PLACEMENTS = { rim = true, outside = true, playfield = true, hub = true }

function ART.poi(def: PoiDef): Model
	assert(POI_PLACEMENTS[def.placement], def.name .. ": unknown placement " .. tostring(def.placement))
	local model = ART.asset({
		kit = def.kit or "Kit_POI",
		name = def.name,
		at = def.at,
		yaw = def.yaw,
		greybox = def.footprint,
		class = "POI",
		note = def.placement .. (if def.note then " · " .. def.note else ""),
		build = def.build,
	})
	model:SetAttribute("PoiPlacement", def.placement)
	local proxies = 0
	for _, child in model:GetChildren() do
		if child.Name:match("^Collide_%d+$") then
			proxies += 1
		end
	end
	assert(proxies > 0, def.name .. ": a POI needs at least one ART.proxy collision box")
	model:SetAttribute("ProxyCount", proxies)
	-- PartCount is the visible art only.
	model:SetAttribute("PartCount", (model:GetAttribute("PartCount") :: number) - proxies)
	return model
end

-- One invisible collision box of a POI. `center` and `size` are in the asset's
-- local space (origin = footprint centre at floor level); `rotation` is an
-- optional local CFrame rotation. Keep them few (at most 8) and simple: they
-- are the greybox a designer would have drawn.
function ART.proxy(model: Model, origin: CFrame, center: Vector3, size: Vector3, rotation: CFrame?): BasePart
	local index = 1
	while model:FindFirstChild("Collide_" .. index) do
		index += 1
	end
	local part = Instance.new("Part")
	part.Name = "Collide_" .. index
	part.Anchored = true
	part.Size = size
	part.CFrame = origin * CFrame.new(center) * (rotation or CFrame.new())
	part.Transparency = 1
	part.CanCollide = true
	part.CanQuery = true
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = model
	return part
end

-- Where POIs stand on the island: the designer's measured placements of
-- 2026-11-19 (wiki boss-arena § Points of interest). `at` is the world centre
-- of the piece's GreyboxRef (its pivot), `yaw` degrees about +Y. Every one is
-- on or beyond the ridge ring, so none keeps its Collide_ proxies.
-- `replaces` names set-piece art the POI takes the place of: the set-pieces
-- pass leaves that spot empty.
ART.POI_SPOTS = {
	{ poi = "POI_BrokenArch", at = Vector3.new(848.6, 234.0, 642.5), yaw = 40, why = "marks the Stones exit" },
	{
		poi = "POI_GeodeBoulder",
		-- r 140, not the designer's 143: more of it on the ridge mass, less hanging
		-- over its outer face; 14.6 from Hold_Overhang (was 13.3 by the same measure).
		at = Vector3.new(839.6, 229.5, 417.9),
		yaw = 142,
		why = "marks the Overhang",
		replaces = "Crystals",
		-- Half buried in the ridge: on top of it the two halves read as two balls.
		sink = 4,
	},
	-- r 154, not the designer's 158: at 158 the whole piece stood past the floor's
	-- edge (r 152 on this bearing). Here its front is on the floor and its back
	-- overhangs the lip on footings (artist's review, 2026-11-19).
	{ poi = "POI_Colonnade", at = Vector3.new(904.0, 211.5, 496.2), yaw = 102, why = "home landmark by the arrival point" },
	{ poi = "POI_ColossusHead", at = Vector3.new(614.1, 208.6, 625.7), yaw = 41, why = "gazes along the Spit" },
	{
		poi = "POI_Beacon",
		at = Vector3.new(546.6, 222.4, 491.7),
		yaw = 260,
		why = "opposite the arrival, past the dais",
		floats = true, -- on its own islet: not seated on the ground
	},
}
-- A set piece within this many studs (flat) of a spot that `replaces` it is
-- not built.
ART.POI_REPLACE_RADIUS = 20

-- Clone showcase POI `name` to a world pivot, its Collide_ proxies dropped (a
-- POI out of reach needs no collision). The clone lives in `folder`.
function ART.placePoi(folder: Instance, name: string, at: Vector3, yaw: number, why: string?, kit: string?): Model
	local source = showcaseAsset(kit or "Kit_POI", name)
	local clone = source:Clone()
	for _, child in clone:GetChildren() do
		if child.Name:match("^Collide_%d+$") then
			child:Destroy()
		end
	end
	clone:PivotTo(CFrame.new(at) * CFrame.Angles(0, math.rad(yaw), 0))
	clone:SetAttribute(ATTR_FOR, "POI")
	clone:SetAttribute("PoiWhy", why)
	clone:SetAttribute("ProxyCount", nil)
	clone.Parent = folder
	return clone
end

----------------------------------------------------------------------
-- Seating a POI on uneven ground
----------------------------------------------------------------------
-- A POI is built on the flat stage; the ridge it lands on is not flat. Seating
-- sinks it to the ground under its base, then fills what is still open with
-- rock footings, so no part of it reads as floating.
ART.SEAT_GRID = 5 -- samples per axis on each base part's underside
ART.SEAT_BASE_BAND = 2.5 -- a part whose underside is this close to the lowest is a base part
ART.SEAT_MIN_AREA = 4 -- base parts smaller than this (chips, moss) get no footing
ART.SEAT_SINK_QUANTILE = 0.5 -- sink so this share of the base touches or enters the ground
ART.SEAT_MAX_SINK = 6
ART.SEAT_GAP = 0.6 -- a gap above this under a base part gets a footing
ART.SEAT_EMBED = 1 -- how far a footing reaches into the ground below it
ART.SEAT_VOID_DEPTH = 9 -- footing depth where there is no ground at all (past the cliff edge)
ART.SEAT_INSET = 0.92 -- footing size relative to the base part's footprint
ART.SEAT_SEARCH = 60
ART.SEAT_MAX_DROP = 10 -- a footing reaching further than this down ends in a taper instead
ART.SEAT_JITTER_YAW = 12 -- degrees a footing is turned off its base part
ART.SEAT_JITTER_LEAN = 3 -- degrees it leans
ART.SEAT_SKIRT_MIN = 4 -- footings shorter than this get no skirt
ART.SEAT_SKIRT_HEIGHT = 0.4 -- skirt height as a share of the footing's
ART.SEAT_SKIRT_WIDTH = 1.15 -- skirt footprint relative to the base part's

-- Parts that count as ground: the island's colliding greybox and every dress
-- pass's art except the POIs themselves. Working volumes do not collide.
local function groundParts(near: Vector3): { BasePart }
	local found = {}
	local function consider(part: BasePart)
		local d = Vector3.new(part.Position.X - near.X, 0, part.Position.Z - near.Z).Magnitude
		if d < ART.SEAT_SEARCH + part.Size.Magnitude / 2 then
			table.insert(found, part)
		end
	end
	for _, d in ART.island():GetDescendants() do
		if d:IsA("BasePart") and d.CanCollide and not d.Name:find("Collider") then
			consider(d)
		end
	end
	local root = workspace:FindFirstChild(ART.DRESS_ROOT_NAME)
	if root then
		for _, folder in root:GetChildren() do
			if folder.Name ~= "Dress_POI" then
				for _, d in folder:GetDescendants() do
					if d:IsA("BasePart") and d.Transparency < 1 then
						consider(d)
					end
				end
			end
		end
	end
	return found
end

-- Highest top of `parts` straight below (x, top, z); -inf where there is none.
local function groundBelow(parts: { BasePart }, x: number, top: number, z: number): number
	local best = -math.huge
	local from = Vector3.new(x, top, z)
	for _, part in parts do
		local o = part.CFrame:PointToObjectSpace(from)
		local dir = part.CFrame:VectorToObjectSpace(Vector3.new(0, -1, 0))
		local tmin, tmax, hit = 0, 1000, true
		for _, axis in { "X", "Y", "Z" } do
			local h = (part.Size :: any)[axis] / 2
			local oa, da = (o :: any)[axis], (dir :: any)[axis]
			if math.abs(da) < 1e-6 then
				if oa < -h or oa > h then
					hit = false
					break
				end
			else
				local t1, t2 = (-h - oa) / da, (h - oa) / da
				if t1 > t2 then
					t1, t2 = t2, t1
				end
				tmin, tmax = math.max(tmin, t1), math.min(tmax, t2)
				if tmin > tmax then
					hit = false
					break
				end
			end
		end
		if hit then
			best = math.max(best, top - tmin)
		end
	end
	return best
end

type BaseSample = { part: BasePart, point: Vector3, gap: number }

-- World Y of a part's lowest point.
local function underside(part: BasePart): number
	local cf, size = part.CFrame, part.Size
	return part.Position.Y
		- (math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z) / 2
end

local function baseSamples(model: Model, ground: { BasePart }): ({ BaseSample }, number)
	local lowest = math.huge
	local parts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 1 and d ~= model.PrimaryPart then
			table.insert(parts, d)
			lowest = math.min(lowest, underside(d))
		end
	end
	local samples = {}
	for _, part in parts do
		local bottom = underside(part)
		if bottom <= lowest + ART.SEAT_BASE_BAND then
			-- A ball touches down near its middle only.
			local reach = if part:IsA("Part") and part.Shape == Enum.PartType.Ball then 0.5 else 0.95
			for i = 0, ART.SEAT_GRID - 1 do
				for j = 0, ART.SEAT_GRID - 1 do
					local u = (i / (ART.SEAT_GRID - 1) - 0.5) * reach
					local v = (j / (ART.SEAT_GRID - 1) - 0.5) * reach
					local w = part.CFrame * Vector3.new(u * part.Size.X, 0, v * part.Size.Z)
					local p = Vector3.new(w.X, bottom, w.Z)
					local g = p.Y - groundBelow(ground, p.X, p.Y + ART.SEAT_MAX_SINK + 1, p.Z)
					table.insert(samples, { part = part, point = p, gap = g })
				end
			end
		end
	end
	return samples, lowest
end

-- Sink `model` onto the ground below it and add footings under the base parts
-- still left in the air. Footings go in the model as Footing_<n>. Returns a
-- one-line report.
function ART.seatPoi(model: Model, extraSink: number?): string
	local cf = model:GetPivot()
	-- Seeded by the model's name, so a re-run builds the same footings.
	local seed = 0
	for i = 1, #model.Name do
		seed += string.byte(model.Name, i) * i
	end
	local rng = Random.new(seed)
	local ground = groundParts(cf.Position)
	local samples = baseSamples(model, ground)
	local gaps = {}
	for _, s in samples do
		if s.gap < math.huge then
			table.insert(gaps, s.gap)
		end
	end
	table.sort(gaps)
	local sink = 0
	if #gaps > 0 then
		sink = math.clamp(gaps[math.max(1, math.ceil(#gaps * ART.SEAT_SINK_QUANTILE))], 0, ART.SEAT_MAX_SINK)
	end
	sink += extraSink or 0
	model:PivotTo(cf - Vector3.new(0, sink, 0))

	-- Footings, one per base part that still has air under it.
	samples = baseSamples(model, ground)
	local byPart: { [BasePart]: { BaseSample } } = {}
	for _, s in samples do
		byPart[s.part] = byPart[s.part] or {}
		table.insert(byPart[s.part], s)
	end
	local footings, open = 0, 0
	local overhang: { { part: BasePart, top: number } } = {}
	-- A fixed order, so the seeded jitter lands on the same parts every run.
	local order = {}
	for part in byPart do
		table.insert(order, part)
	end
	table.sort(order, function(a, b)
		if a.Position.X ~= b.Position.X then
			return a.Position.X < b.Position.X
		end
		return a.Position.Z < b.Position.Z
	end)
	for _, part in order do
		local list = byPart[part]
		local worst, lowestGround, void = 0, math.huge, false
		for _, s in list do
			if s.gap > ART.SEAT_GAP then
				open += 1
			end
			worst = math.max(worst, s.gap)
			if s.gap == math.huge then
				void = true
			else
				lowestGround = math.min(lowestGround, s.point.Y - s.gap)
			end
		end
		local area = part.Size.X * part.Size.Z
		if worst > ART.SEAT_GAP and area >= ART.SEAT_MIN_AREA then
			local top = list[1].point.Y + 0.2 -- tuck under the base part
			-- Ground far below (the floor past a ridge's outer face) gets the same
			-- hanging taper as the void, not a pillar all the way down.
			if lowestGround < top - ART.SEAT_MAX_DROP then
				void = true
			end
			if void then
				-- Over open air: one ledge under all such parts, built after the loop.
				-- Per-part posts under a head or a step hang like legs.
				table.insert(overhang, { part = part, top = top })
				continue
			end
			local bottom = lowestGround - ART.SEAT_EMBED
			local height = top - bottom
			local look = part.CFrame.LookVector
			local yaw = math.atan2(-look.X, -look.Z)
			footings += 1
			-- Rough rock, not a clean pillar: the block is turned and leaned a
			-- little, and a wider, shorter skirt of the other cliff tone sits at its foot.
			local jitterYaw = math.rad(rng:NextNumber(-ART.SEAT_JITTER_YAW, ART.SEAT_JITTER_YAW))
			local lean = math.rad(rng:NextNumber(-ART.SEAT_JITTER_LEAN, ART.SEAT_JITTER_LEAN))
			local fcf = CFrame.new(part.Position.X, bottom + height / 2, part.Position.Z)
				* CFrame.Angles(0, yaw + jitterYaw, 0)
				* CFrame.Angles(lean, 0, -lean / 2)
			local role = if footings % 2 == 0 then "Cliff" else "CliffDark"
			local skirtRole = if footings % 2 == 0 then "CliffDark" else "Cliff"
			ART.prim(model, {
				role = role,
				name = "Footing_" .. footings,
				size = Vector3.new(part.Size.X * ART.SEAT_INSET, height, part.Size.Z * ART.SEAT_INSET),
				cf = fcf,
			})
			if height > ART.SEAT_SKIRT_MIN then
				local skirtH = height * ART.SEAT_SKIRT_HEIGHT
				ART.prim(model, {
					role = skirtRole,
					name = "Footing_" .. footings .. "_Skirt",
					size = Vector3.new(part.Size.X * ART.SEAT_SKIRT_WIDTH, skirtH, part.Size.Z * ART.SEAT_SKIRT_WIDTH),
					cf = CFrame.new(part.Position.X, bottom + skirtH / 2, part.Position.Z)
						* CFrame.Angles(0, yaw - jitterYaw * 2, 0),
				})
			end
		end
	end

	-- The ledge: when any base part is over open air, one rock outcrop under the
	-- whole piece (the box round every visible part, in the model's own frame),
	-- with a smaller taper beneath. Under only the overhanging parts it reads as
	-- a neck or a post.
	local ledge = 0
	if #overhang > 0 then
		local frame = model:GetPivot()
		local flat = CFrame.new(frame.Position) * CFrame.Angles(0, select(2, frame:ToOrientation()), 0)
		local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
		local top = -math.huge
		for _, o in overhang do
			top = math.max(top, o.top)
		end
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") and p.Transparency < 1 and not p.Name:match("^Footing") then
				local s = p.Size
				for _, cx in { -1, 1 } do
					for _, cz in { -1, 1 } do
						local w = flat:PointToObjectSpace(p.CFrame * Vector3.new(cx * s.X / 2, 0, cz * s.Z / 2))
						minX, maxX = math.min(minX, w.X), math.max(maxX, w.X)
						minZ, maxZ = math.min(minZ, w.Z), math.max(maxZ, w.Z)
					end
				end
			end
		end
		local width, depth = (maxX - minX) * ART.SEAT_INSET, (maxZ - minZ) * ART.SEAT_INSET
		local mid = flat * Vector3.new((minX + maxX) / 2, 0, (minZ + maxZ) / 2)
		local body = CFrame.new(mid.X, top - ART.SEAT_VOID_DEPTH / 2, mid.Z) * flat.Rotation
		ART.prim(model, {
			role = "CliffDark",
			name = "Footing_Ledge",
			size = Vector3.new(width, ART.SEAT_VOID_DEPTH, depth),
			cf = body * CFrame.Angles(0, math.rad(rng:NextNumber(-4, 4)), 0),
		})
		ART.prim(model, {
			role = "Cliff",
			name = "Footing_Ledge_Taper",
			size = Vector3.new(width * 0.6, ART.SEAT_VOID_DEPTH * 0.6, depth * 0.6),
			cf = body * CFrame.new(0, -ART.SEAT_VOID_DEPTH * 0.75, 0) * CFrame.Angles(0, math.rad(rng:NextNumber(-10, 10)), 0),
		})
		ART.prim(model, {
			role = "CliffDark",
			name = "Footing_Ledge_Point",
			size = Vector3.new(width * 0.25, ART.SEAT_VOID_DEPTH * 0.5, depth * 0.25),
			cf = body * CFrame.new(0, -ART.SEAT_VOID_DEPTH * 1.2, 0) * CFrame.Angles(0, math.rad(rng:NextNumber(-20, 20)), 0),
		})
		ledge = 1
	end
	return string.format(
		"%s: sank %.1f, %d of %d base samples over a %.1f gap, %d footings, %d ledge (%d parts over air)",
		model.Name,
		sink,
		open,
		#samples,
		ART.SEAT_GAP,
		footings,
		ledge,
		#overhang
	)
end

----------------------------------------------------------------------
-- The lobby (lobby/README.md)
----------------------------------------------------------------------
-- The hub's gameplay parts are Workspace.Lobby, arranged by lobby/layout.luau.
-- Its art is built by the lobby passes into Workspace.LobbyArt.<pass>, outside
-- Workspace.Lobby so no arena scan walks it. A pass may do three things:
--   build art with ART.prim into the folder ART.lobbyPass hands it
--   hide a Workspace.Lobby part with ART.lobbyHide (Transparency only; the
--     part keeps colliding, and layout.luau makes it visible again)
--   add invisible colliding boxes with ART.lobbyCollide, for furniture a
--     player should not walk through
ART.LOBBY_NAME = "Lobby"
ART.LOBBY_ART_NAME = "LobbyArt"
ART.LOBBY_FLOOR_Y = 203
ART.LOBBY_COLLIDE_PREFIX = "Collide_"

function ART.lobby(): Folder
	local lobby = workspace:FindFirstChild(ART.LOBBY_NAME)
	assert(lobby, "Workspace." .. ART.LOBBY_NAME .. " is missing")
	return lobby :: Folder
end

function ART.lobbyHide(part: BasePart)
	assert(part:IsDescendantOf(ART.lobby()), part:GetFullName() .. " is not a lobby part")
	part.Transparency = 1
end

-- An invisible box a player collides with. `cf` and `size` in world space.
function ART.lobbyCollide(parent: Instance, name: string, cf: CFrame, size: Vector3): BasePart
	local part = Instance.new("Part")
	part.Name = ART.LOBBY_COLLIDE_PREFIX .. name
	part.Anchored = true
	part.Size = size
	part.CFrame = cf
	part.Transparency = 1
	part.CanCollide = true
	part.CanQuery = true
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

-- What the pass built, and what is wrong with it. "problems: 0" is the done
-- condition.
function ART.lobbyAudit(pass: string): string
	local CollectionService = game:GetService("CollectionService")
	local root = workspace:FindFirstChild(ART.LOBBY_ART_NAME)
	local folder = root and root:FindFirstChild(pass)
	if not folder then
		return pass .. ": no folder\nproblems: 1"
	end
	local parts, proxies, lights = 0, 0, 0
	local problems: { string } = {}
	local function problem(text: string)
		if #problems < 20 then
			table.insert(problems, text)
		end
	end
	for _, d in folder:GetDescendants() do
		if d:IsA("Light") then
			lights += 1
			if d.Shadows then
				problem(d:GetFullName() .. " casts shadows")
			end
		elseif d:IsA("BasePart") then
			local isProxy = d.Name:sub(1, #ART.LOBBY_COLLIDE_PREFIX) == ART.LOBBY_COLLIDE_PREFIX
			if isProxy then
				proxies += 1
				if d.Transparency < 1 then
					problem(d:GetFullName() .. " is a visible collider")
				end
			else
				parts += 1
				if d.CanCollide or d.CanQuery or d.CanTouch then
					problem(d:GetFullName() .. " collides, answers queries or touches")
				end
			end
			if not d.Anchored then
				problem(d:GetFullName() .. " is not anchored")
			end
			if #CollectionService:GetTags(d) > 0 or next(d:GetAttributes()) ~= nil then
				problem(d:GetFullName() .. " carries a tag or an attribute")
			end
			if (d:IsA("MeshPart") and not ART.isMeshProp(d)) or d:IsA("UnionOperation") then
				problem(d:GetFullName() .. " is not a primitive or a mesh prop")
			end
		elseif not (d:IsA("Model") or d:IsA("Folder") or d:IsA("SurfaceAppearance")) then
			problem(d:GetFullName() .. " is a " .. d.ClassName)
		end
	end
	local lines = {
		string.format("%s: %d art parts, %d colliders, %d lights", pass, parts, proxies, lights),
		"problems: " .. #problems,
	}
	for _, text in problems do
		table.insert(lines, "  " .. text)
	end
	return table.concat(lines, "\n")
end

-- Run a lobby pass: its folder is emptied first, `fn` builds into it inside
-- one undo waypoint, and the audit comes back.
function ART.lobbyPass(pass: string, fn: (folder: Folder) -> ()): string
	local root = workspace:FindFirstChild(ART.LOBBY_ART_NAME)
	if not root then
		root = Instance.new("Folder")
		root.Name = ART.LOBBY_ART_NAME
		root.Parent = workspace
	end
	ART.run(pass, function()
		local old = root:FindFirstChild(pass)
		if old then
			old:Destroy()
		end
		local folder = Instance.new("Folder")
		folder.Name = pass
		folder.Parent = root
		fn(folder)
	end)
	return ART.lobbyAudit(pass)
end

return ART
