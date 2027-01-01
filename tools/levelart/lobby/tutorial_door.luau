-- The fourth hub door: the tutorial's, on the south wall (wiki/design/tutorial.md).
--
-- Two jobs in one file, so the door can be applied without re-running
-- layout.luau (which shows every hidden lobby part again):
--   * the gameplay parts, Workspace.Lobby.Portal_Tutorial (layout.luau runs
--     this file, so a full rebuild makes them too);
--   * the art, pass Lobby_Tutorial.
-- Told apart from the other three by a single classroom door in a timber
-- surround, blank chalkboards beside it and a graduation cap over it.
--
-- Run: return require(game.ServerStorage.LevelArtRun:Clone())("lobby/tutorial_door.luau")
local CollectionService = game:GetService("CollectionService")

local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local PASS = "Lobby_Tutorial"
local V3 = Vector3.new
local FLOOR = ART.LOBBY_FLOOR_Y

local DOOR_X = -680
local WALL_FACE = -40 -- the south wall's room face; `d` below is measured from it
local PAD_D = 13 -- the pad's centre, as far from the wall as the other doors'
local SIGN_HEIGHT = 20
local SIGN_MOUNT = Vector3.new(0, 0, 3.8) -- north, just in front of the jambs
local PART_NAMES = { "Pad", "Pillar", "Lintel", "Glow" }

-- The bay: `d` from the wall, `u` along it, y over the floor.
local BACK_D = 0.1
local CORE_D, LEAF_D, JAMB_D = 12.2, 12.8, 15.3
local HALF, OPEN_HALF, LEAF_HALF = 11.5, 5.5, 4.6
local DOOR_TOP, HEAD_TOP = 22, 24
local SEAM_U, SEAM_Y, SEAM_W = 5.05, 21.4, 0.4
local CROWN_D = 13.6
local CAP_TILT = math.rad(34) -- toward the hall, so the board reads from below

----------------------------------------------------------------------
-- Gameplay parts
----------------------------------------------------------------------
-- Built from the Bot Duel portal the first time, so the parts are the same
-- kind; every later run only puts them back.
local function buildPortal(): Model
	local lobby = ART.lobby()
	local source = assert(lobby:FindFirstChild("Portal_BotDuel"), "Portal_BotDuel is missing") :: Model
	local portal = lobby:FindFirstChild("Portal_Tutorial") :: Model?
	if not portal then
		local clone = source:Clone()
		clone.Name = "Portal_Tutorial"
		clone.Parent = lobby
		portal = clone
	end
	local model = portal :: Model
	for _, name in PART_NAMES do
		assert(model:FindFirstChild(name), "Portal_Tutorial has no " .. name)
	end
	local pad = (model :: any).Pad :: BasePart

	-- The others face west; a quarter turn makes this one face north.
	local sourcePad = (source :: any).Pad :: BasePart
	local wanted = CFrame.new(DOOR_X, sourcePad.Position.Y, WALL_FACE + PAD_D)
		* CFrame.Angles(0, math.pi / 2, 0) * sourcePad.CFrame.Rotation
	model:PivotTo(wanted * pad.CFrame:Inverse() * model:GetPivot())

	CollectionService:AddTag(pad, "ModePortal")
	pad:SetAttribute("ArenaId", "Lobby")
	pad:SetAttribute("TargetArenaId", "")
	pad:SetAttribute("TargetMode", "Tutorial")
	pad:SetAttribute("ModeLabel", "door.tutorial")
	pad:SetAttribute("SignHeight", SIGN_HEIGHT)
	pad:SetAttribute("SignMount", SIGN_MOUNT)
	pad:SetAttribute("Occupancy", 0)
	pad:SetAttribute("Waiting", 0)
	pad:SetAttribute("Capacity", 0)
	return model
end

----------------------------------------------------------------------
-- Art
----------------------------------------------------------------------
local function at(u: number, y: number, d: number): Vector3
	return V3(DOOR_X + u, FLOOR + y, WALL_FACE + d)
end

local function box(parent, role, name, u0, u1, y0, y1, d0, d1, color: Color3?, shadow: boolean?): BasePart
	return ART.prim(parent, {
		role = role,
		name = name,
		size = V3(u1 - u0, y1 - y0, d1 - d0),
		cf = CFrame.new(at((u0 + u1) / 2, (y0 + y1) / 2, (d0 + d1) / 2)),
		color = color,
		shadow = shadow,
	})
end

-- A box mirrored to the side `s`, by distances from the middle.
local function side(parent, s, role, name, a, b, y0, y1, d0, d1, color: Color3?): BasePart
	return box(parent, role, name, math.min(s * a, s * b), math.max(s * a, s * b), y0, y1, d0, d1, color)
end

-- A disc facing the hall.
local function disc(parent, role, name, dia: number, u, y, d0, d1): BasePart
	return ART.prim(parent, {
		role = role,
		name = name,
		shape = "Cylinder",
		size = V3(d1 - d0, dia, dia),
		cf = CFrame.new(at(u, y, (d0 + d1) / 2)) * CFrame.Angles(0, math.pi / 2, 0),
	})
end

local function buildDoor(model: Instance)
	box(model, "GymPaint", "Backing", -OPEN_HALF - 0.05, OPEN_HALF + 0.05, -0.05, DOOR_TOP + 0.05, BACK_D, CORE_D)

	for _, s in { -1, 1 } do
		side(model, s, "GymTimber", "Jamb", OPEN_HALF, HALF, 0.5, DOOR_TOP + 0.1, BACK_D - 0.05, JAMB_D)
		side(model, s, "GymTimberDark", "Plinth", OPEN_HALF - 0.1, HALF + 0.25, -0.15, 1.4, BACK_D - 0.15, JAMB_D + 0.55)
		side(model, s, "GymTimberDark", "Corner", HALF - 0.55, HALF + 0.15, 1.35, DOOR_TOP - 0.05, JAMB_D - 0.5, JAMB_D + 0.3)
		-- a blank chalkboard with its tray
		side(model, s, "GymTimberDark", "BoardFrame", 6.4, 10.4, 7.6, 16.4, JAMB_D - 0.05, JAMB_D + 0.25)
		side(model, s, "GymWainscot", "Board", 6.8, 10, 8, 16, JAMB_D + 0.2, JAMB_D + 0.35, ART.shade("GymWainscot", -0.18))
		side(model, s, "GymTimberDark", "Tray", 6.5, 10.3, 7.2, 7.65, JAMB_D - 0.05, JAMB_D + 0.8)
		side(model, s, "GymLine", "Chalk", 7.4, 8.5, 7.6, 7.9, JAMB_D + 0.35, JAMB_D + 0.65)

		side(model, s, "GateSeam", "Seam_Side", SEAM_U - SEAM_W / 2, SEAM_U + SEAM_W / 2, 0.3, SEAM_Y - SEAM_W / 2, CORE_D - 0.1, CORE_D + 0.3)
	end
	box(model, "GateSeam", "Seam_Top", -SEAM_U - SEAM_W / 2, SEAM_U + SEAM_W / 2, SEAM_Y - SEAM_W / 2, SEAM_Y + SEAM_W / 2, CORE_D - 0.1, CORE_D + 0.3)

	-- one pale door with a round window
	box(model, "GymDoor", "Leaf", -LEAF_HALF, LEAF_HALF, 0.25, 20.9, CORE_D - 0.05, LEAF_D)
	disc(model, "GymTimberDark", "Porthole_Rim", 5, 0, 14.5, LEAF_D - 0.05, LEAF_D + 0.15)
	disc(model, "GymPaint", "Porthole", 4, 0, 14.5, LEAF_D + 0.1, LEAF_D + 0.22)
	box(model, "GymSteel", "PushBar", -3.4, 3.4, 7.6, 8.4, LEAF_D - 0.05, LEAF_D + 0.45)
	box(model, "GymDoorDark", "KickPlate", -3.9, 3.9, 0.65, 3.2, LEAF_D - 0.05, LEAF_D + 0.1)

	box(model, "GymTimber", "Head", -HALF - 0.3, HALF + 0.3, DOOR_TOP, HEAD_TOP, BACK_D - 0.1, JAMB_D + 0.5)
	box(model, "GymPaint", "HeadCap", -HALF - 0.7, HALF + 0.7, HEAD_TOP - 0.05, HEAD_TOP + 0.6, BACK_D - 0.2, JAMB_D + 0.9)
end

-- A graduation cap: skull, tilted square board, button and tassel.
local function buildCap(model: Instance)
	local base = HEAD_TOP + 0.55
	local function upright(role, name, dia, y0, y1, u, d): BasePart
		return ART.prim(model, {
			role = role,
			name = name,
			shape = "Cylinder",
			size = V3(y1 - y0, dia, dia),
			cf = CFrame.new(at(u, (y0 + y1) / 2, d)) * CFrame.Angles(0, 0, math.pi / 2),
		})
	end
	upright("GymPaint", "Cap_Band", 8.2, base, base + 1.2, 0, CROWN_D)
	upright("GymPaint", "Cap_Skull", 7.6, base + 1.15, base + 3.6, 0, CROWN_D)

	local board = CFrame.new(at(0, base + 4.4, CROWN_D)) * CFrame.Angles(CAP_TILT, 0, 0)
	local function onBoard(role, name, size: Vector3, offset: CFrame, color: Color3?): BasePart
		return ART.prim(model, { role = role, name = name, size = size, cf = board * offset, color = color })
	end
	local turned = CFrame.Angles(0, math.pi / 4, 0)
	onBoard("GymPaint", "Cap_Board", V3(12.4, 0.9, 12.4), turned, ART.shade("GymPaint", 0.05))
	onBoard("GymLine", "Cap_Button", V3(1.8, 0.6, 1.8), CFrame.new(0, 0.7, 0) * turned)
	-- the cord runs out to the right-hand corner and hangs from it
	local corner = 8.5
	onBoard("GymLine", "Cap_Cord", V3(corner, 0.3, 0.45), CFrame.new(corner / 2, 0.55, 0))
	local tip = (board * CFrame.new(corner, 0.55, 0)).Position
	ART.prim(model, { role = "GymLine", name = "Cap_Hang", size = V3(0.45, 3.2, 0.45), cf = CFrame.new(tip - V3(0, 1.5, 0)) })
	ART.prim(model, { role = "GymLine", name = "Cap_Tassel", size = V3(1.5, 2.2, 1.5), cf = CFrame.new(tip - V3(0, 4, 0)) })
end

-- Painted "stand here" panel, from the bay to the pad's north edge.
local function buildThreshold(model: Instance)
	local front, back, halfU, border = PAD_D + 9, JAMB_D + 0.4, 11, 0.8
	box(model, "GymPaint", "Panel", -halfU + border, halfU - border, -0.05, 0.25, back, front - border, nil, false)
	box(model, "GymLine", "Border_Front", -halfU, halfU, -0.05, 0.3, front - border, front, nil, false)
	for _, s in { -1, 1 } do
		side(model, s, "GymLine", "Border_Side", halfU - border, halfU, -0.05, 0.3, back, front - border)
	end
end

ART.run("Tutorial door: portal", function()
	buildPortal()
end)

return ART.lobbyPass(PASS, function(folder)
	local portal = ART.lobby():FindFirstChild("Portal_Tutorial") :: Model
	for _, part in portal:GetChildren() do
		if part:IsA("BasePart") then
			ART.lobbyHide(part)
		end
	end
	local model = Instance.new("Model")
	model.Name = "Door_Tutorial"
	model.Parent = folder
	buildDoor(model)
	buildCap(model)
	buildThreshold(model)

	-- solid: the doorway face and the fronts of the jambs
	ART.lobbyCollide(model, "Door_Tutorial_Bay", CFrame.new(at(0, 11.5, PAD_D / 2)), V3(HALF * 2, 23, PAD_D))
	for i, s in { -1, 1 } do
		ART.lobbyCollide(model, "Door_Tutorial_Jamb" .. i,
			CFrame.new(at(s * (OPEN_HALF + HALF) / 2, 11.5, (PAD_D + JAMB_D) / 2)),
			V3(HALF - OPEN_HALF, 23, JAMB_D - PAD_D))
	end
end)
