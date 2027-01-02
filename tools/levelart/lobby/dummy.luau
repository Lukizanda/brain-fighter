-- The training dummies' padding: what makes the plain rig read as a stitched canvas
-- sparring dummy. Returns a function that dresses one rig; lobby/layout.luau calls it
-- for the lobby's two, and the tutorial room clones a dressed one. Run on its own:
--   return require(game.ServerStorage.LevelArtRun:Clone())("lobby/dummy.luau")(rig)
--
-- Every piece is welded to the limb it sits on, massless, and cannot be touched,
-- queried or stood on, so the rig's hitbox and physics stay its own. The folder is
-- inside the rig, so the respawn template carries it.
local ART = require(game.ServerStorage.LevelArtPrelude:Clone())

local FOLDER = "Padding"
local V3 = Vector3.new

-- Discs on the chest, largest first: { role, diameter, how far out of the chest }.
local CHEST_Y = 0.12 -- over the middle of the upper torso
local TARGET = {
	{ "GymLine", 1.3, 0.05 },
	{ "GymWainscot", 1.06, 0.08 },
	{ "GymLine", 0.66, 0.11 },
	{ "GymPaint", 0.3, 0.14 },
}

return function(rig: Model)
	local old = rig:FindFirstChild(FOLDER)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER

	-- A piece in a limb's own space; front = local -Z.
	local function on(limbName: string, role: string, name: string, size: Vector3, offset: CFrame, shape: string?)
		local limb = rig:FindFirstChild(limbName) :: BasePart
		assert(limb, rig.Name .. " has no " .. limbName)
		local part = ART.prim(folder, {
			role = role,
			name = name,
			shape = shape,
			size = size,
			cf = limb.CFrame * offset,
			shadow = false,
		})
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = limb, part
		weld.Parent = part
		part.Anchored = false
	end

	-- A round face toward the front, from inside the limb to `proud` past `faceZ`.
	local DISC_DEPTH = 0.2
	local function disc(limbName, role, name, x, y, faceZ, dia, proud)
		local cf = CFrame.new(x, y, faceZ - proud + DISC_DEPTH / 2) * CFrame.Angles(0, math.pi / 2, 0)
		on(limbName, role, name, V3(DISC_DEPTH, dia, dia), cf, "Cylinder")
	end

	for _, ring in TARGET do
		disc("UpperTorso", ring[1], "Target", 0, CHEST_Y, -0.5, ring[2], ring[3])
	end
	-- shoulder seams, a belt with a buckle
	for _, x in { -0.84, 0.84 } do
		on("UpperTorso", "GymLine", "Seam", V3(0.07, 1.62, 1.06), CFrame.new(x, 0, 0))
	end
	on("LowerTorso", "GymWainscot", "Belt", V3(2.1, 0.26, 1.1), CFrame.new(0, 0.1, 0))
	on("LowerTorso", "GymSteelLight", "Buckle", V3(0.42, 0.34, 0.1), CFrame.new(0, 0.1, -0.56))
	-- straps round the forearms and shins
	for _, side in { "Left", "Right" } do
		on(side .. "LowerArm", "GymWainscot", "Strap", V3(1.07, 0.2, 1.07), CFrame.new(0, -0.12, 0))
		on(side .. "LowerLeg", "GymWainscot", "Strap", V3(1.07, 0.2, 1.07), CFrame.new(0, 0.1, 0))
	end
	-- two button eyes and a plain mouth, in place of the stock face (stitches across
	-- the mouth looked like a skull)
	local head = rig:FindFirstChild("Head") :: MeshPart
	head.TextureID = ""
	for _, x in { -0.24, 0.24 } do
		disc("Head", "GymPaint", "Eye", x, 0.1, -0.6, 0.17, 0.05)
	end
	on("Head", "GymPaint", "Mouth", V3(0.4, 0.06, 0.1), CFrame.new(0, -0.22, -0.58))

	folder.Parent = rig
	return #folder:GetChildren()
end
