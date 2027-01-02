--!strict

----------------------------------------------------------------------
-- MeteorRock
----------------------------------------------------------------------
-- The body of a sudden-death meteor: a lump of stone with fire in its cracks
-- and a classroom stuck in it (two books, a pencil), and the flames behind it.
-- Blocks and the modelled flames effects already use (Vfx/VfxMesh); nothing
-- else to load. `place` is the only thing that moves it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VfxMesh = require(ReplicatedStorage.Shared.Vfx.VfxMesh)
local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)

local C = require(script.Parent.MeteorConstants)

export type Rock = {
	-- What a sound or a trail hangs on.
	core: BasePart,
	-- `away`: the unit vector back the way it came.
	place: (at: Vector3, tumble: CFrame, away: Vector3) -> (),
	destroy: () -> (),
}

-- One block of the body: size and place in modelled studs, from the middle.
type Piece = {
	size: Vector3,
	at: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
}

local STONE, EMBER = C.STONE_COLORS, C.EMBER_COLOR

local function turned(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local function book(at: CFrame, color: Color3): { Piece }
	return {
		{ size = Vector3.new(1.9, 0.6, 2.4), at = at, color = color },
		{ size = Vector3.new(1.8, 0.4, 2.46), at = at * CFrame.new(0.12, 0, 0), color = C.PAGE_COLOR },
	}
end

local PENCIL_AT = CFrame.new(-1.2, 1.5, -0.9) * turned(20, 30, 42)

local PIECES: { Piece } = {
	-- Three blocks turned through each other make the lump; the glowing one is
	-- a little smaller and shows between them.
	{ size = Vector3.new(3.1, 2.9, 3.0), at = turned(0, 0, 0), color = STONE[1] },
	{ size = Vector3.new(2.9, 3.0, 2.8), at = turned(45, 20, 0), color = STONE[2] },
	{ size = Vector3.new(2.8, 2.7, 3.1), at = turned(10, 45, 45), color = STONE[3] },
	{ size = Vector3.new(3.0, 3.0, 3.0), at = turned(30, 60, 20), color = EMBER, material = Enum.Material.Neon },
	-- The pencil: wood, then its bare tip.
	{ size = Vector3.new(2.6, 0.55, 0.55), at = PENCIL_AT * turned(0, 0, 90), color = C.PENCIL_COLOR, shape = Enum.PartType.Cylinder },
	{ size = Vector3.new(0.5, 0.4, 0.4), at = PENCIL_AT * CFrame.new(0, 1.5, 0) * turned(0, 0, 90), color = C.PENCIL_TIP_COLOR, shape = Enum.PartType.Cylinder },
}
for _, piece in book(CFrame.new(1.5, 0.6, 0.5) * turned(25, 15, -50), C.BOOK_COLORS[1]) do
	table.insert(PIECES, piece)
end
for _, piece in book(CFrame.new(-0.9, -1.2, 1.3) * turned(-40, 70, 20), C.BOOK_COLORS[2]) do
	table.insert(PIECES, piece)
end

local MeteorRock = {}

local function build(scale: number, model: Model): BasePart
	local core: BasePart? = nil
	for _, piece in PIECES do
		local part = Instance.new("Part")
		-- The first is the one that is moved; the rest are welded to it.
		makeInert(part, core == nil)
		if piece.shape then
			part.Shape = piece.shape
		end
		part.Size = piece.size * scale
		part.Color = piece.color
		part.Material = piece.material or Enum.Material.SmoothPlastic
		part.CFrame = piece.at.Rotation + piece.at.Position * scale
		if core then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = core
			weld.Part1 = part
			weld.Parent = part
		else
			core = part
		end
		part.Parent = model
	end
	return core :: BasePart
end

-- `size`: across, in studs. Without `withTail` there is one flame and no trail.
function MeteorRock.new(size: number, withTail: boolean, parent: Instance): Rock
	local model = Instance.new("Model")
	model.Name = C.ROCK_NAME
	local core = build(size / C.MODEL_STUDS, model)
	core.Name = "Core"

	local flames: { MeshPart } = {}
	for index, spec in C.FLAMES do
		local mesh = VfxMesh.get(spec.mesh :: VfxMesh.Name)
		if mesh and (withTail or index == 1) then
			local flame = mesh:Clone()
			flame.Name = "Flame"
			makeInert(flame, true)
			flame.Color = spec.color
			flame.Material = Enum.Material.SmoothPlastic
			local shape = mesh.Size
			local across = spec.width * size / math.max(shape.X, shape.Z)
			flame.Size = Vector3.new(shape.X * across, spec.length * size, shape.Z * across)
			flame.Parent = model
			table.insert(flames, flame)
		end
	end

	if withTail then
		local half = Vector3.xAxis * size * C.TRAIL_WIDTH_SHARE / 2
		local trail = Instance.new("Trail")
		local attachments: { Attachment } = {}
		for index, side in { half, -half } do
			local attachment = Instance.new("Attachment")
			attachment.Position = side
			attachment.Parent = core
			attachments[index] = attachment
		end
		trail.Attachment0, trail.Attachment1 = attachments[1], attachments[2]
		trail.FaceCamera = true
		trail.LightInfluence = 0
		trail.Lifetime = C.TRAIL_SEC
		trail.Color = C.TRAIL_COLOR
		trail.Transparency = C.TRAIL_TRANSPARENCY
		trail.Parent = core
	end

	return {
		core = core,
		place = function(at: Vector3, tumble: CFrame, away: Vector3)
			core.CFrame = tumble + at
			-- The flame's long side is its Y, foot down.
			local upright = CFrame.lookAlong(at, away) * turned(-90, 0, 0)
			for _, flame in flames do
				flame.CFrame = upright * CFrame.new(0, flame.Size.Y / 2, 0)
			end
			if not model.Parent then
				model.Parent = parent
			end
		end,
		destroy = function()
			model:Destroy()
		end,
	}
end

return MeteorRock
