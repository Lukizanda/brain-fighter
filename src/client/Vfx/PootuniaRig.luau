--!strict

----------------------------------------------------------------------
-- PootuniaRig
----------------------------------------------------------------------
-- Builds a Pootunia's parts, its seed and the baby onion it lobs, from PootuniaBody and
-- puts them where a Pose says. It knows shapes, not time: PootuniaVfx and
-- PootuniaBombVfx work out the pose each frame. Every part is anchored and
-- inert, so nothing here can block a ray, a player or a tap.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VfxMesh = require(ReplicatedStorage.Shared.Vfx.VfxMesh)
local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)

local Body = require(script.Parent.PootuniaBody)

-- A part cannot be smaller than this on any side.
local MIN_SIZE = Vector3.one * 0.05
-- Resizing is what costs; a change nobody could see is skipped.
local RESIZE_STUDS = 0.02
local TURN = math.pi * 2
-- How small the tip's pieces start, before it opens.
local SHUT_SCALE = 0.35

export type Pose = {
	-- The floor point, facing the target; also where a let-go plant has flown.
	base: CFrame,
	-- Of everything, 0 to 1.
	scale: number,
	-- The bulb's width, 1 at rest.
	wide: number,
	-- The bulb's height, 1 at rest.
	high: number,
	-- How far the tip leans to the right and to the front, in studs.
	lean: Vector2,
	-- How far the roots are out, 0 to 1.
	roots: number,
	-- The tip: 0 shut, 1 open; over 1 flares.
	open: number,
	-- For each layer, 1 with its skin and 0 without.
	skins: { number },
	-- 0 its own colours, 1 `fadeTo`.
	fade: number,
	fadeTo: Color3,
}

export type Rig = {
	model: Model,
	pose: (pose: Pose) -> (),
	-- The Pose.high that puts the tip `studs` up, with these skins.
	highFor: (studs: number, skins: { number }) -> number,
	-- The bulb's tip as last posed.
	tip: () -> CFrame,
	-- Bares one layer and gives back its skin as a loose part, which the
	-- caller owns. A bare layer gives a pale one.
	peel: (layer: number) -> BasePart,
	-- 0 solid, 1 invisible: on this client, for a plant in the way.
	setSeeThrough: (amount: number) -> (),
	destroy: () -> (),
}

export type Baby = {
	model: Model,
	-- `at` is its middle, its tip along +Y.
	pose: (at: CFrame, scale: number) -> (),
	destroy: () -> (),
}

type Tinted = { part: BasePart, color: Color3 }

local PootuniaRig = {}

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- The bulb's share of its height: it sinks as layers are bared.
local function heightShare(skins: { number }): number
	local whole = 0
	for _, skin in skins do
		whole += skin / Body.LAYER_COUNT
	end
	return lerp(Body.FLESH_HIGH, 1, whole)
end

local function resize(part: BasePart, size: Vector3)
	local wanted = size:Max(MIN_SIZE)
	local change = part.Size - wanted
	if math.max(math.abs(change.X), math.abs(change.Y), math.abs(change.Z)) > RESIZE_STUDS then
		part.Size = wanted
	end
end

local function newPart(name: string, shape: Body.Shape, color: Color3, parent: Instance?): BasePart
	local template = if shape.mesh then VfxMesh.get(shape.mesh) else nil
	local part: BasePart
	if template then
		part = template:Clone()
	else
		part = Instance.new("Part")
		-- A Ball part ignores uneven sides; the sphere mesh does not.
		local ball = Instance.new("SpecialMesh")
		ball.MeshType = Enum.MeshType.Sphere
		ball.Parent = part
	end
	part.Name = name
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Size = MIN_SIZE
	makeInert(part, true)
	part.Parent = parent
	return part
end

local function isRivalPalette(isRival: boolean): Body.Palette
	return if isRival then Body.RIVAL else Body.FRIEND
end

-- Which of a palette's two shades a layer has.
local function shade(colors: { Color3 }, layer: number): Color3
	return colors[(layer - 1) % #colors + 1]
end

local function turnOf(index: number, count: number): CFrame
	return CFrame.Angles(0, TURN * (index - 1) / count, 0)
end

function PootuniaRig.new(isRival: boolean, name: string): Rig
	local palette = isRivalPalette(isRival)
	local model = Instance.new("Model")
	model.Name = name

	local tinted: { Tinted } = {}
	local function make(partName: string, shape: Body.Shape, color: Color3): BasePart
		local part = newPart(partName, shape, color, model)
		table.insert(tinted, { part = part, color = color })
		return part
	end
	local function tint(part: BasePart, color: Color3)
		for _, entry in tinted do
			if entry.part == part then
				entry.color = color
				part.Color = color
			end
		end
	end

	local layers: { BasePart } = {}
	local bare: { boolean } = {}
	-- Each layer's frame in the world and its stretch, as last posed.
	local layerAt: { CFrame } = {}
	local layerStretch: { Vector3 } = {}
	for layer = 1, Body.LAYER_COUNT do
		layers[layer] = make("Layer", Body.LAYER, shade(palette.skin, layer))
		bare[layer] = false
		layerAt[layer] = CFrame.identity
		layerStretch[layer] = Vector3.one
	end
	local roots: { BasePart } = {}
	for index = 1, Body.ROOT_COUNT do
		roots[index] = make("Root", Body.ROOT, palette.root)
	end
	local leaves: { BasePart } = {}
	local petals: { BasePart } = {}
	local spikes: { BasePart } = {}
	local heart: BasePart? = nil
	if isRival then
		for index = 1, Body.SPIKE_COUNT do
			spikes[index] = make("Spike", Body.SPIKE, if index % 2 == 0 then palette.leaf else palette.bloom)
		end
	else
		for index = 1, #Body.LEAF_TURN_DEG do
			leaves[index] = make("Leaf", Body.LEAF, palette.leaf)
		end
		for index = 1, Body.PETAL_COUNT do
			petals[index] = make("Petal", Body.PETAL, palette.bloom)
		end
		heart = make("Heart", Body.HEART, palette.heart)
	end

	local tipAt = CFrame.identity
	local faded = 0
	local seeThrough = 0

	local function pose(at: Pose)
		local parts: { BasePart } = {}
		local cframes: { CFrame } = {}
		local scale = at.scale
		local height = heightShare(at.skins) * at.high

		-- `frame`: where the piece's own origin goes, from the plant's foot.
		local function put(part: BasePart, shape: Body.Shape, frame: CFrame, stretch: Vector3)
			resize(part, shape.size * stretch * scale)
			local placed = frame * CFrame.new(shape.middle * stretch)
			table.insert(parts, part)
			table.insert(cframes, at.base * (CFrame.new(placed.Position * scale) * placed.Rotation))
		end

		-- All layers lean as one about the foot, or gaps would open between them.
		local tall = Body.TIP_HEIGHT * height
		local bent = CFrame.Angles(-math.atan2(at.lean.Y, tall), 0, -math.atan2(at.lean.X, tall))
		for layer, part in layers do
			local wide = lerp(Body.FLESH_WIDE, 1, at.skins[layer]) * at.wide
			local frame = bent * turnOf(layer, Body.LAYER_COUNT)
			local stretch = Vector3.new(wide, height, wide)
			put(part, Body.LAYER, frame, stretch)
			layerAt[layer] = at.base * frame
			layerStretch[layer] = stretch * scale
		end
		for index, root in roots do
			-- The half turn keeps a root from lying straight ahead.
			put(root, Body.ROOT, turnOf(index + 0.5, Body.ROOT_COUNT), Vector3.new(1, 1, at.roots))
		end

		local tip = bent * CFrame.new(0, tall, 0)
		local open = at.open
		local shown = Vector3.one * lerp(SHUT_SCALE, 1, open)
		for index, spike in spikes do
			local tilts = Body.SPIKE_TILT_DEG
			local tilt = CFrame.Angles(math.rad(tilts[index % #tilts + 1] * open), 0, 0)
			put(
				spike,
				Body.SPIKE,
				tip * turnOf(index, Body.SPIKE_COUNT) * tilt * CFrame.new(0, 0, Body.SPIKE_OUT),
				shown
			)
		end
		for index, leaf in leaves do
			local turn = CFrame.Angles(0, math.rad(Body.LEAF_TURN_DEG[index]), 0)
			local tilt = CFrame.Angles(math.rad(Body.LEAF_TILT_DEG * open), 0, 0)
			put(leaf, Body.LEAF, tip * CFrame.new(Body.LEAF_AT) * turn * tilt, shown)
		end
		if heart then
			local bloom = tip * CFrame.new(Body.BLOOM_AT) * CFrame.Angles(math.rad(Body.BLOOM_NOD_DEG), 0, 0)
			put(heart, Body.HEART, bloom, shown)
			local fold = math.rad(lerp(Body.PETAL_SHUT_DEG, Body.PETAL_OPEN_DEG, open))
			for index, petal in petals do
				put(
					petal,
					Body.PETAL,
					bloom * turnOf(index + 0.5, Body.PETAL_COUNT) * CFrame.Angles(-fold, 0, 0),
					shown
				)
			end
		end

		if at.fade ~= faded then
			faded = at.fade
			for _, entry in tinted do
				entry.part.Color = entry.color:Lerp(at.fadeTo, faded)
			end
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		tipAt = at.base * (CFrame.new(tip.Position * scale) * tip.Rotation)
	end

	return {
		model = model,
		pose = pose,
		highFor = function(studs: number, skins: { number }): number
			return studs / (Body.TIP_HEIGHT * heightShare(skins))
		end,
		tip = function()
			return tipAt
		end,
		peel = function(layer: number): BasePart
			local part = layers[layer]
			local skin = newPart("Skin", Body.HUSK, part.Color, model)
			local stretch = layerStretch[layer]
			skin.Size = (Body.HUSK.size * stretch):Max(MIN_SIZE)
			skin.CFrame = layerAt[layer] * CFrame.new(Body.HUSK.middle * stretch)
			if not bare[layer] then
				bare[layer] = true
				tint(part, shade(palette.flesh, layer))
			end
			return skin
		end,
		setSeeThrough = function(amount: number)
			if amount == seeThrough then
				return
			end
			seeThrough = amount
			for _, entry in tinted do
				entry.part.LocalTransparencyModifier = amount
			end
		end,
		destroy = function()
			model:Destroy()
		end,
	}
end

-- Something small in the air, out of pieces posed as one.
local function thrown(model: Model, parts: { BasePart }, shapes: { Body.Shape }): Baby
	local cframes: { CFrame } = {}
	return {
		model = model,
		pose = function(at: CFrame, scale: number)
			for index, shape in shapes do
				resize(parts[index], shape.size * scale)
				cframes[index] = at * CFrame.new(shape.middle * scale)
			end
			workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		end,
		destroy = function()
			model:Destroy()
		end,
	}
end

function PootuniaRig.newBaby(isRival: boolean, name: string): Baby
	local palette = isRivalPalette(isRival)
	local model = Instance.new("Model")
	model.Name = name
	return thrown(model, {
		newPart("Baby", Body.BABY_LIGHT, palette.skin[1], model),
		newPart("Baby", Body.BABY_DARK, palette.skin[2], model),
		newPart("BabyTip", Body.BABY_TIP, palette.bloom, model),
	}, { Body.BABY_LIGHT, Body.BABY_DARK, Body.BABY_TIP })
end

-- The seed a plant grows from.
function PootuniaRig.newSeed(isRival: boolean, name: string): Baby
	local palette = isRivalPalette(isRival)
	local model = Instance.new("Model")
	model.Name = name
	return thrown(model, {
		newPart("Seed", Body.SEED, palette.root, model),
		newPart("SeedShoot", Body.SEED_SHOOT, palette.leaf, model),
	}, { Body.SEED, Body.SEED_SHOOT })
end

return PootuniaRig
