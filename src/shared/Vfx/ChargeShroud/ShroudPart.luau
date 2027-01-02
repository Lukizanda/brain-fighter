--!strict

----------------------------------------------------------------------
-- ShroudPart — one solid piece of a charge: a flame, blade, stone or leaf.
----------------------------------------------------------------------
-- Shared by the shroud round the body (ShroudPieces) and the ornaments
-- round the spell's name (SpellNameTag). They say where a piece is; this
-- says what it is made of, and counts every piece alive on this client.
--
-- CLIENT ONLY. Parts are anchored, inert and live in one workspace folder:
-- FreezeVfx ices every BasePart under a character, so they cannot go there.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FlameMesh = require(ReplicatedStorage.Shared.Vfx.FlameMesh)
local ShroudConfig = require(ReplicatedStorage.Shared.Vfx.ChargeShroud.ShroudConfig)
local VfxTypes = require(ReplicatedStorage.Shared.Vfx.VfxTypes)
local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)

local FOLDER_NAME = "ChargeShroud"
-- Parts alive at once over every charging player this client draws. A charge
-- is held, not a burst, so a crowded fight could otherwise grow without end.
-- Past the cap a shroud is thinner.
local PART_CAP = 220

-- A flame stretches: taller and thinner, then back.
local FLICKER_HZ = NumberRange.new(3.5, 6)
local FLICKER_HEIGHT_SHARE = 0.16
local FLICKER_GIRTH_SHARE = 0.08

-- Pieces fade out between these distances from the camera, so the caster's
-- own shroud never fills the screen.
local CAMERA_HIDE_STUDS = 3
local CAMERA_CLEAR_STUDS = 8

-- Below this share of full size a piece is hidden instead of drawn.
local MIN_SCALE = 0.02

type Layer = {
	part: BasePart,
	proportions: Vector3,
	color: Color3,
	turn: CFrame,
}

export type Piece = {
	layers: { Layer },
	flickers: boolean,
	flickerOmega: number,
	flickerPhase: number,
}

-- What a frame moves, gathered so the engine is told once.
export type Batch = {
	parts: { BasePart },
	cframes: { CFrame },
}

local ShroudPart = {}

local random = Random.new()
local liveParts = 0
local folder: Folder? = nil

local function getFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local created = Instance.new("Folder")
	created.Name = FOLDER_NAME
	created.Parent = workspace
	folder = created
	return created
end

local function newPart(shape: string): BasePart
	if shape == "shard" then
		return Instance.new("WedgePart")
	end
	local part = Instance.new("Part")
	if shape ~= "chunk" then
		-- The engine's own sphere, squashed to the Part's size.
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	end
	return part
end

-- nil when the client already draws as many as it may.
function ShroudPart.new(look: ShroudConfig.Look): Piece?
	local color = look.colors[random:NextInteger(1, #look.colors)]
	local specs: { VfxTypes.FlameLayer } = look.layers or { { color = color, width = 1, height = 1, turnDeg = 0 } }
	if liveParts + #specs > PART_CAP then
		return nil
	end

	local flames = look.flames
	local template = if flames then FlameMesh.get(flames[random:NextInteger(1, #flames)]) else nil
	local proportions = if template then template.Size / template.Size.Y else look.proportions

	local layers: { Layer } = {}
	for _, spec in specs do
		local part: BasePart = if template then template:Clone() else newPart(look.shape)
		part.Name = "ShroudPiece"
		makeInert(part, true)
		part.Material = look.material
		part.Color = spec.color
		part.Transparency = 1
		part.Parent = getFolder()
		table.insert(layers, {
			part = part,
			proportions = proportions * Vector3.new(spec.width, spec.height, spec.width),
			color = spec.color,
			turn = CFrame.Angles(0, math.rad(spec.turnDeg), 0),
		})
	end
	liveParts += #layers

	return {
		layers = layers,
		flickers = look.shape == "flame",
		flickerOmega = math.pi * 2 * random:NextNumber(FLICKER_HZ.Min, FLICKER_HZ.Max),
		flickerPhase = random:NextNumber(0, math.pi * 2),
	}
end

local function cameraShare(at: Vector3): number
	local camera = workspace.CurrentCamera
	if not camera then
		return 1
	end
	local distance = (camera.CFrame.Position - at).Magnitude
	return math.clamp((distance - CAMERA_HIDE_STUDS) / (CAMERA_CLEAR_STUDS - CAMERA_HIDE_STUDS), 0, 1)
end

-- Put the piece at `cframe`, `length` studs tall. `standing` means `cframe` is
-- its foot, not its middle.
function ShroudPart.pose(
	piece: Piece,
	batch: Batch,
	cframe: CFrame,
	length: number,
	standing: boolean,
	transparency: number,
	clock: number
)
	local hidden = length < MIN_SCALE
	local visible = if hidden then 0 else (1 - transparency) * cameraShare(cframe.Position)
	local height, girth = length, length
	if piece.flickers then
		local wave = math.sin(piece.flickerOmega * clock + piece.flickerPhase)
		height *= 1 + FLICKER_HEIGHT_SHARE * wave
		girth *= 1 - FLICKER_GIRTH_SHARE * wave
	end
	for _, layer in piece.layers do
		layer.part.Transparency = 1 - visible
		if hidden then
			continue
		end
		local size = layer.proportions * Vector3.new(girth, height, girth)
		layer.part.Size = size
		table.insert(batch.parts, layer.part)
		table.insert(
			batch.cframes,
			cframe * layer.turn * CFrame.new(0, if standing then size.Y / 2 else 0, 0)
		)
	end
end

function ShroudPart.newBatch(): Batch
	return { parts = {}, cframes = {} }
end

function ShroudPart.flush(batch: Batch)
	if #batch.parts > 0 then
		workspace:BulkMoveTo(batch.parts, batch.cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Paint the piece `color`, or back in its own colours with nil.
function ShroudPart.tint(piece: Piece, color: Color3?)
	for _, layer in piece.layers do
		layer.part.Color = color or layer.color
	end
end

function ShroudPart.destroy(piece: Piece)
	for _, layer in piece.layers do
		layer.part:Destroy()
	end
	liveParts -= #piece.layers
	table.clear(piece.layers)
end

-- For leak checks.
function ShroudPart.liveCount(): number
	return liveParts
end

return ShroudPart
