--!strict

----------------------------------------------------------------------
-- ShroudConfig — how each school's charge looks, on the body and round
-- the spell's name.
----------------------------------------------------------------------
-- A `NumberRange` here is a ramp over the charge, not a random band: Min is
-- the look at tier 1 and Max the look at the roster's top tier.
--
-- Keep every piece small, and flat where it can be. Tall flames and ice
-- blades standing round the feet were tried, and the user found them
-- distracting; the leaves were the part that worked.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local VfxMesh = require(ReplicatedStorage.Shared.Vfx.VfxMesh)
local VfxTypes = require(ReplicatedStorage.Shared.Vfx.VfxTypes)

-- One kind of solid piece.
export type Look = {
	shape: "flame" | "snowflake" | "chunk" | "leaf",
	-- Width, height and depth for a height of 1. With a `mesh` it is only the
	-- stand-in until that shape has loaded.
	proportions: Vector3,
	mesh: VfxMesh.Name?,
	-- Squashes the mesh, so a round shape can be worn as a flat one.
	flatten: Vector3?,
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
}

local function keys(first: number, middle: number, last: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, first),
		NumberSequenceKeypoint.new(0.4, middle),
		NumberSequenceKeypoint.new(1, last),
	})
end

----------------------------------------------------------------------
-- Red: small flat flames winding up the body
----------------------------------------------------------------------

local FLAME_COLORS = {
	Color3.fromRGB(236, 70, 12),
	Color3.fromRGB(255, 120, 14),
	Color3.fromRGB(255, 184, 40),
}

-- Thin toward the body, so its face is turned outward.
local FLAME_FLAKE: Look = {
	shape = "flame",
	proportions = Vector3.new(0.12, 1, 0.45),
	mesh = "lick",
	flatten = Vector3.new(0.3, 1, 1),
	colors = FLAME_COLORS,
	material = Enum.Material.SmoothPlastic,
}

local red: Element = {
	rings = {
		{
			look = FLAME_FLAKE,
			count = NumberRange.new(9, 26),
			length = NumberRange.new(0.9, 1.7),
			radius = NumberRange.new(1.9, 2.6),
			heightStuds = 0.5,
			orbitDegPerSec = 120,
			leanDeg = 10,
			standing = true,
			bobStuds = 0,
			tumbleDegPerSec = 0,
			climbStuds = NumberRange.new(4.5, 7),
			climbPerSec = 0.6,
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
			rate = NumberRange.new(12, 55),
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
			rate = NumberRange.new(8, 45),
			lightEmission = 0.6,
		},
	},
	moteColor = Color3.fromRGB(255, 128, 48),
	lightColor = VfxConfig.FIRE.light,
	textTop = Color3.fromRGB(255, 190, 40),
	textBottom = Color3.fromRGB(255, 44, 0),
	textStroke = Color3.fromRGB(54, 8, 4),
}

----------------------------------------------------------------------
-- Blue: snowflakes winding up the body, cold mist
----------------------------------------------------------------------

local SNOWFLAKE: Look = {
	shape = "snowflake",
	proportions = Vector3.new(1, 1, 0.12),
	mesh = "snowflake",
	colors = { Color3.fromRGB(84, 170, 255), Color3.fromRGB(150, 216, 255), Color3.fromRGB(232, 248, 255) },
	material = Enum.Material.SmoothPlastic,
}

local blue: Element = {
	rings = {
		{
			look = SNOWFLAKE,
			count = NumberRange.new(8, 24),
			length = NumberRange.new(0.8, 1.5),
			radius = NumberRange.new(2, 2.8),
			heightStuds = 0.5,
			orbitDegPerSec = 90,
			leanDeg = 15,
			standing = false,
			bobStuds = 0.2,
			tumbleDegPerSec = 110,
			climbStuds = NumberRange.new(4.5, 7),
			climbPerSec = 0.35,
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
			rate = NumberRange.new(8, 34),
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
			rate = NumberRange.new(9, 45),
			lightEmission = 0.5,
		},
	},
	moteColor = Color3.fromRGB(110, 190, 255),
	lightColor = Color3.fromRGB(70, 150, 255),
	textTop = Color3.fromRGB(190, 240, 255),
	textBottom = Color3.fromRGB(0, 120, 255),
	textStroke = Color3.fromRGB(6, 20, 62),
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
