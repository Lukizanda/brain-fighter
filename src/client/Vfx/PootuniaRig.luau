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
	-- Widths of the bulb's lower half, upper half and neck, 1 at rest.
	low: number,
	mid: number,
	top: number,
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

-- A leaning ellipsoid squeezed to `wide` and `high`: its new size, and how far
-- it now leans, in radians. Its lean has to change with it, or the pieces of a
-- squashed bulb no longer meet and it falls apart into lumps.
local function squeezed(piece: Body.Piece, wide: number, high: number): (Vector3, number)
	local tilt = math.rad(piece.tiltDeg)
	local cos, sin = math.cos(tilt), math.sin(tilt)
	local long, thick = piece.size.Y ^ 2, piece.size.Z ^ 2
	-- The squeezed outline, seen from the side, as a quadratic form.
	local upward = high * high * (long * cos * cos + thick * sin * sin)
	local outward = wide * wide * (long * sin * sin + thick * cos * cos)
	local mixed = high * wide * cos * sin * (long - thick)
	local middle = (upward + outward) / 2
	local spread = math.sqrt(((upward - outward) / 2) ^ 2 + mixed * mixed)
	local size = Vector3.new(
		piece.size.X * wide,
		math.sqrt(middle + spread),
		math.sqrt(math.max(middle - spread, 0))
	)
	return size, math.atan2(2 * mixed, upward - outward) / 2
end

-- The neck's height, which carries the tip: it sinks as layers are bared.
local function neckShare(skins: { number }): number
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

local function round(name: string, color: Color3, parent: Instance?): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Size = MIN_SIZE
	-- A Ball part ignores uneven sides; the sphere mesh does not.
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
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
	local function make(partName: string, color: Color3): BasePart
		local part = round(partName, color, model)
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

	local lowers: { BasePart } = {}
	local uppers: { BasePart } = {}
	local bare: { boolean } = {}
	for layer = 1, Body.LAYER_COUNT do
		lowers[layer] = make("Lower", shade(palette.skin, layer))
		uppers[layer] = make("Upper", shade(palette.skin, layer))
		bare[layer] = false
	end
	local neck = make("Neck", palette.skin[1])
	local roots: { BasePart } = {}
	for index = 1, Body.ROOT_COUNT do
		roots[index] = make("Root", palette.root)
	end
	local leaves: { BasePart } = {}
	local petals: { BasePart } = {}
	local spikes: { BasePart } = {}
	local heart: BasePart? = nil
	if isRival then
		for index = 1, Body.SPIKE_COUNT do
			spikes[index] = make("Spike", if index % 2 == 0 then palette.leaf else palette.bloom)
		end
	else
		leaves = { make("Leaf", palette.leaf), make("Leaf", palette.leaf) }
		for index = 1, Body.PETAL_COUNT do
			petals[index] = make("Petal", palette.bloom)
		end
		heart = make("Heart", palette.heart)
	end

	local tipAt = CFrame.identity
	local faded = 0
	local seeThrough = 0

	local function pose(at: Pose)
		local parts: { BasePart } = {}
		local cframes: { CFrame } = {}
		local scale = at.scale
		local height = Body.TIP_HEIGHT * at.high

		-- The higher, the further over it leans.
		local function leant(up: number): Vector3
			local share = math.max(up / height, 0)
			return Vector3.new(at.lean.X, 0, -at.lean.Y) * (share * share)
		end
		-- Standing `up` studs on the bent middle line, turned along it.
		local function onBend(up: number): CFrame
			local slope = leant(up) * (2 / math.max(up, MIN_SIZE.Y))
			return CFrame.new(leant(up) + Vector3.yAxis * up) * CFrame.Angles(slope.Z, 0, -slope.X)
		end
		local function put(part: BasePart, size: Vector3, cframe: CFrame)
			resize(part, size * scale)
			table.insert(parts, part)
			table.insert(cframes, at.base * (CFrame.new(cframe.Position * scale) * cframe.Rotation))
		end
		local function putPiece(part: BasePart, piece: Body.Piece, turn: CFrame, wide: number, high: number)
			local size, tilt = squeezed(piece, wide, high)
			put(
				part,
				size,
				onBend(piece.up * high) * turn * CFrame.new(0, 0, piece.out * wide) * CFrame.Angles(tilt, 0, 0)
			)
		end

		local whole = 0
		for layer = 1, Body.LAYER_COUNT do
			local turn = turnOf(layer, Body.LAYER_COUNT)
			local skin = at.skins[layer]
			local wide = lerp(Body.FLESH_WIDE, 1, skin)
			local high = lerp(Body.FLESH_HIGH, 1, skin) * at.high
			putPiece(lowers[layer], Body.LOWER, turn, wide * at.low, high)
			putPiece(uppers[layer], Body.UPPER, turn, wide * at.mid, high)
			whole += skin / Body.LAYER_COUNT
		end
		local neckHigh = neckShare(at.skins) * at.high
		putPiece(neck, Body.NECK, CFrame.identity, lerp(Body.FLESH_WIDE, 1, whole) * at.top, neckHigh)

		for index, root in roots do
			local piece = Body.ROOT
			local out = at.roots
			-- The half turn keeps a root from lying straight ahead.
			local turn = turnOf(index + 0.5, Body.ROOT_COUNT)
			put(
				root,
				piece.size * Vector3.new(1, out, 1),
				turn * CFrame.new(0, piece.up, piece.out * out) * CFrame.Angles(math.rad(piece.tiltDeg), 0, 0)
			)
		end

		local tip = onBend(Body.TIP_HEIGHT * neckHigh)
		local open = at.open
		local shown = lerp(SHUT_SCALE, 1, open)
		for index, spike in spikes do
			local tilts = Body.SPIKE_TILT_DEG
			local tilt = math.rad(tilts[index % #tilts + 1] * open)
			local size = Body.SPIKE_SIZE * shown
			put(
				spike,
				size,
				tip * turnOf(index, Body.SPIKE_COUNT) * CFrame.Angles(tilt, 0, 0) * CFrame.new(0, size.Y * 0.42, 0)
			)
		end
		for index, leaf in leaves do
			local size = Body.LEAF_SIZE * shown
			local turn = CFrame.Angles(0, math.rad(Body.LEAF_TURN_DEG) + TURN * (index - 1) / #leaves, 0)
			put(
				leaf,
				size,
				tip * turn * CFrame.Angles(math.rad(Body.LEAF_TILT_DEG * open), 0, 0) * CFrame.new(0, size.Y / 2, 0)
			)
		end
		if heart then
			local bloom = tip * CFrame.new(Body.BLOOM_AT) * CFrame.Angles(math.rad(Body.BLOOM_NOD_DEG), 0, 0)
			put(heart, Body.HEART_SIZE * shown, bloom * CFrame.new(0, 0.1, 0))
			local fold = math.rad(lerp(Body.PETAL_SHUT_DEG, Body.PETAL_OPEN_DEG, open))
			for index, petal in petals do
				put(
					petal,
					Body.PETAL_SIZE * shown,
					bloom
						* turnOf(index + 0.5, Body.PETAL_COUNT)
						* CFrame.Angles(-fold, 0, 0)
						* CFrame.new(0, 0, Body.PETAL_OUT * shown)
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
			return studs / (Body.TIP_HEIGHT * neckShare(skins))
		end,
		tip = function()
			return tipAt
		end,
		peel = function(layer: number): BasePart
			local upper = uppers[layer]
			local skin = round("Skin", upper.Color, model)
			-- Off the layer's outside, as big as the plant now is.
			local scale = upper.Size.Y / Body.UPPER.size.Y
			skin.Size = Body.SKIN_SIZE * scale
			local up = Body.SKIN_UP - Body.UPPER.up
			skin.CFrame = upper.CFrame
				* CFrame.Angles(math.rad(Body.SKIN_TILT_DEG - Body.UPPER.tiltDeg), 0, 0)
				* CFrame.new(0, up * scale, (Body.SKIN_OUT - Body.UPPER.out) * scale)
			if not bare[layer] then
				bare[layer] = true
				tint(lowers[layer], shade(palette.flesh, layer))
				tint(upper, shade(palette.flesh, layer))
				if not table.find(bare, false) then
					tint(neck, palette.flesh[1])
				end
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

-- Something small in the air, out of pieces each turned about its middle.
local function thrown(model: Model, parts: { BasePart }, pieces: { Body.Piece }, turns: { CFrame }): Baby
	local cframes: { CFrame } = {}
	return {
		model = model,
		pose = function(at: CFrame, scale: number)
			for index, piece in pieces do
				resize(parts[index], piece.size * scale)
				cframes[index] = at
					* turns[index]
					* CFrame.new(0, piece.up * scale, piece.out * scale)
					* CFrame.Angles(math.rad(piece.tiltDeg), 0, 0)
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

	local parts: { BasePart } = {}
	local pieces: { Body.Piece } = {}
	local turns: { CFrame } = {}
	for index = 1, Body.BABY_LAYER_COUNT do
		table.insert(parts, round("Baby", shade(palette.skin, index), model))
		table.insert(pieces, Body.BABY_LAYER)
		table.insert(turns, turnOf(index, Body.BABY_LAYER_COUNT))
	end
	table.insert(parts, round("BabyTip", palette.bloom, model))
	table.insert(pieces, Body.BABY_TIP)
	table.insert(turns, CFrame.identity)
	return thrown(model, parts, pieces, turns)
end

-- The seed a plant grows from.
function PootuniaRig.newSeed(isRival: boolean, name: string): Baby
	local palette = isRivalPalette(isRival)
	local model = Instance.new("Model")
	model.Name = name
	return thrown(
		model,
		{ round("Seed", palette.root, model), round("SeedShoot", palette.leaf, model) },
		{ Body.SEED, Body.SEED_SHOOT },
		{ CFrame.identity, CFrame.identity }
	)
end

return PootuniaRig
