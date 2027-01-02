--!strict

----------------------------------------------------------------------
-- ShroudConfig — how each school's charge looks, on the body and round
-- the spell's name.
----------------------------------------------------------------------
-- A `NumberRange` here is a ramp over the charge, not a random band: Min is
-- the look at tier 1 and Max the look at the roster's top tier.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local VfxTypes = require(ReplicatedStorage.Shared.Vfx.VfxTypes)

-- One kind of solid piece. Two `layers` are two nested parts on one foot.
export type Look = {
	shape: "flame" | "shard" | "chunk" | "leaf",
	-- Width, height and depth for a height of 1. A flame mesh brings its own.
	proportions: Vector3,
	flames: { VfxTypes.FlameName }?,
	layers: { VfxTypes.FlameLayer }?,
	colors: { Color3 },
	material: Enum.Material,
}

-- A band of pieces circling the body.
export type Ring = {
	look: Look,
	count: NumberRange,
	length: NumberRange,
	radius: NumberRange,
	-- Above the floor: a standing piece's foot, any other piece's middle.
	heightStuds: number,
	orbitDegPerSec: number,
	-- Away from the body at the top; negative leans in over the head.
	leanDeg: number,
	standing: boolean,
	bobStuds: number,
	tumbleDegPerSec: number,
	-- Set for pieces that spiral from the floor up to this height and start
	-- again, at `climbPerSec` trips a second.
	climbStuds: NumberRange?,
	climbPerSec: number?,
}

export type Emitter = {
	spec: VfxTypes.EmitterSpec,
	rate: NumberRange,
	lightEmission: number,
}

export type Element = {
	rings: { Ring },
	emitters: { Emitter },
	moteColor: Color3,
	lightColor: Color3,
	-- The name's fill, top to bottom, and its outline.
	textTop: Color3,
	textBottom: Color3,
	textStroke: Color3,
	-- What circles the name.
	ornament: Look,
	ornamentLength: NumberRange,
	ornamentTumbleDegPerSec: number,
}

local function keys(first: number, middle: number, last: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, first),
		NumberSequenceKeypoint.new(0.4, middle),
		NumberSequenceKeypoint.new(1, last),
	})
end

----------------------------------------------------------------------
-- Red: flames standing round the feet, small ones torn off upward
----------------------------------------------------------------------

local FLAME_LAYERS: { VfxTypes.FlameLayer } = {
	{ color = Color3.fromRGB(232, 62, 10), width = 1, height = 1, turnDeg = 0 },
	{ color = Color3.fromRGB(255, 176, 36), width = 1.2, height = 0.58, turnDeg = 50 },
}

local FLAME: Look = {
	shape = "flame",
	proportions = Vector3.new(0.3, 1, 0.3),
	flames = { "lick", "fork" } :: { VfxTypes.FlameName },
	layers = FLAME_LAYERS,
	colors = { FLAME_LAYERS[1].color },
	material = Enum.Material.SmoothPlastic,
}

local FLAME_SCRAP: Look = {
	shape = "flame",
	proportions = Vector3.new(0.3, 1, 0.3),
	flames = { "lick" } :: { VfxTypes.FlameName },
	colors = { Color3.fromRGB(255, 120, 14), Color3.fromRGB(255, 176, 36) },
	material = Enum.Material.SmoothPlastic,
}

local red: Element = {
	rings = {
		{
			look = FLAME,
			count = NumberRange.new(5, 10),
			length = NumberRange.new(2.2, 5.6),
			radius = NumberRange.new(2.1, 2.9),
			heightStuds = 0,
			orbitDegPerSec = 45,
			leanDeg = 8,
			standing = true,
			bobStuds = 0,
			tumbleDegPerSec = 0,
		},
		{
			look = FLAME_SCRAP,
			count = NumberRange.new(0, 7),
			length = NumberRange.new(0.8, 1.5),
			radius = NumberRange.new(1.8, 2.5),
			heightStuds = 1,
			orbitDegPerSec = 110,
			leanDeg = 0,
			standing = true,
			bobStuds = 0,
			tumbleDegPerSec = 0,
			climbStuds = NumberRange.new(4, 7),
			climbPerSec = 0.8,
		},
	},
	emitters = {
		{
			-- The flame flipbook on the template that is not additive, so it
			-- stays orange against a bright wall (see Effects/Red).
			spec = {
				template = "FireSmoke",
				colorSequence = VfxConfig.FIRE.flame,
				lifetime = NumberRange.new(0.45, 0.8),
				size = keys(1.2, 2.2, 0.6),
				speed = NumberRange.new(4, 8),
				spreadAngle = Vector2.new(12, 12),
				transparency = keys(0.75, 0.5, 1),
			},
			rate = NumberRange.new(8, 34),
			lightEmission = 0.3,
		},
		{
			spec = {
				template = "FireEmber",
				colorSequence = VfxConfig.FIRE.ember,
				lifetime = NumberRange.new(0.5, 1),
				size = keys(0.3, 0.25, 0),
				speed = NumberRange.new(5, 11),
				spreadAngle = Vector2.new(30, 30),
			},
			rate = NumberRange.new(6, 36),
			lightEmission = 0.6,
		},
	},
	moteColor = Color3.fromRGB(255, 128, 48),
	lightColor = VfxConfig.FIRE.light,
	textTop = Color3.fromRGB(255, 190, 40),
	textBottom = Color3.fromRGB(255, 44, 0),
	textStroke = Color3.fromRGB(54, 8, 4),
	ornament = FLAME,
	ornamentLength = NumberRange.new(0.8, 1.3),
	ornamentTumbleDegPerSec = 0,
}

----------------------------------------------------------------------
-- Blue: two cages of ice blades turning against each other, cold mist
----------------------------------------------------------------------

local ICE: Look = {
	shape = "shard",
	proportions = Vector3.new(0.18, 1, 0.34),
	colors = { Color3.fromRGB(36, 124, 255), Color3.fromRGB(140, 214, 255), Color3.fromRGB(18, 78, 210) },
	material = Enum.Material.SmoothPlastic,
}

local ICE_CHIP: Look = {
	shape = "shard",
	proportions = Vector3.new(0.3, 1, 0.5),
	colors = { Color3.fromRGB(140, 214, 255), Color3.fromRGB(232, 248, 255) },
	material = Enum.Material.SmoothPlastic,
}

local blue: Element = {
	rings = {
		{
			look = ICE,
			count = NumberRange.new(5, 10),
			length = NumberRange.new(1.8, 4.6),
			radius = NumberRange.new(2.4, 3.1),
			heightStuds = 2.4,
			orbitDegPerSec = 70,
			leanDeg = 10,
			standing = false,
			bobStuds = 0.25,
			tumbleDegPerSec = 0,
		},
		{
			look = ICE_CHIP,
			count = NumberRange.new(0, 9),
			length = NumberRange.new(0.6, 1.2),
			radius = NumberRange.new(2, 2.5),
			heightStuds = 4.2,
			orbitDegPerSec = -130,
			leanDeg = -25,
			standing = false,
			bobStuds = 0.5,
			tumbleDegPerSec = 0,
		},
	},
	emitters = {
		{
			spec = {
				template = "FireSmoke",
				colorSequence = ColorSequence.new(Color3.fromRGB(196, 232, 255), Color3.fromRGB(96, 170, 255)),
				lifetime = NumberRange.new(0.8, 1.3),
				size = keys(1.4, 2.4, 3),
				speed = NumberRange.new(0.5, 1.5),
				spreadAngle = Vector2.new(60, 60),
				transparency = keys(0.9, 0.72, 1),
			},
			rate = NumberRange.new(5, 20),
			lightEmission = 0.1,
		},
		{
			spec = {
				template = "ImpactBurst",
				colorSequence = ColorSequence.new(Color3.fromRGB(226, 246, 255), Color3.fromRGB(110, 190, 255)),
				lifetime = NumberRange.new(0.4, 0.8),
				size = keys(0.1, 0.5, 0),
				speed = NumberRange.new(0.5, 2),
				spreadAngle = Vector2.new(180, 180),
			},
			rate = NumberRange.new(6, 30),
			lightEmission = 0.5,
		},
	},
	moteColor = Color3.fromRGB(110, 190, 255),
	lightColor = Color3.fromRGB(70, 150, 255),
	textTop = Color3.fromRGB(190, 240, 255),
	textBottom = Color3.fromRGB(0, 120, 255),
	textStroke = Color3.fromRGB(6, 20, 62),
	ornament = ICE_CHIP,
	ornamentLength = NumberRange.new(0.6, 0.95),
	ornamentTumbleDegPerSec = 120,
}

----------------------------------------------------------------------
-- Green: leaves winding up the body, stones lifted off the floor
----------------------------------------------------------------------

local LEAF: Look = {
	shape = "leaf",
	proportions = Vector3.new(0.55, 1, 0.14),
	colors = { Color3.fromRGB(36, 140, 50), Color3.fromRGB(88, 190, 46), Color3.fromRGB(150, 220, 84) },
	material = Enum.Material.SmoothPlastic,
}

local STONE: Look = {
	shape = "chunk",
	proportions = Vector3.new(0.9, 0.8, 1),
	colors = { Color3.fromRGB(126, 132, 112), Color3.fromRGB(96, 104, 88), Color3.fromRGB(84, 132, 62) },
	material = Enum.Material.Slate,
}

local green: Element = {
	rings = {
		{
			look = LEAF,
			count = NumberRange.new(10, 30),
			length = NumberRange.new(1, 2),
			radius = NumberRange.new(2, 2.8),
			heightStuds = 0.3,
			orbitDegPerSec = 130,
			leanDeg = 35,
			standing = false,
			bobStuds = 0,
			tumbleDegPerSec = 160,
			climbStuds = NumberRange.new(4.5, 7),
			climbPerSec = 0.45,
		},
		{
			look = STONE,
			count = NumberRange.new(3, 8),
			length = NumberRange.new(0.6, 1.4),
			radius = NumberRange.new(2.6, 3.4),
			heightStuds = 1,
			orbitDegPerSec = -40,
			leanDeg = 0,
			standing = false,
			bobStuds = 0.35,
			tumbleDegPerSec = 45,
		},
	},
	emitters = {
		{
			spec = {
				template = "ImpactBurst",
				colorSequence = ColorSequence.new(Color3.fromRGB(206, 255, 150), Color3.fromRGB(70, 210, 80)),
				lifetime = NumberRange.new(0.7, 1.2),
				size = keys(0.15, 0.5, 0),
				speed = NumberRange.new(2, 5),
				spreadAngle = Vector2.new(20, 20),
			},
			rate = NumberRange.new(8, 36),
			lightEmission = 0.5,
		},
	},
	moteColor = Color3.fromRGB(120, 226, 96),
	lightColor = Color3.fromRGB(110, 230, 100),
	textTop = Color3.fromRGB(214, 255, 110),
	textBottom = Color3.fromRGB(20, 180, 40),
	textStroke = Color3.fromRGB(8, 40, 14),
	ornament = LEAF,
	ornamentLength = NumberRange.new(0.6, 0.95),
	ornamentTumbleDegPerSec = 140,
}

local ShroudConfig = {}

ShroudConfig.ELEMENTS = { red = red, green = green, blue = blue } :: { [string]: Element }

-- A charge that would not go out on release, and the shards of a refused one.
ShroudConfig.DIMMED_COLOR = Color3.fromRGB(110, 110, 120)

-- The colour may come off a replicated attribute, so an unknown one draws
-- red: a charge nobody can see would be the worse mistake.
function ShroudConfig.elementFor(color: string): Element
	return ShroudConfig.ELEMENTS[color] or red
end

-- The value of a ramp at `intensity` (0 = tier 1, 1 = the top tier).
function ShroudConfig.ramp(range: NumberRange, intensity: number): number
	return range.Min + (range.Max - range.Min) * intensity
end

return ShroudConfig
