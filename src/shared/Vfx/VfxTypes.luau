--!strict
----------------------------------------------------------------------
-- VfxTypes
----------------------------------------------------------------------
-- Types only, shared by VfxConfig, the per-school effect files and the
-- modules that draw effects. VfxConfig re-exports the ones other code
-- already reads from it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Colors = require(ReplicatedStorage.Shared.Core.Colors)

export type ColorPalette = {
	primary: Color3,
	glow: Color3,
	accent: Color3,
}

export type EmitterSpec = {
	template: string,
	-- One still picture in place of the template's own, flipbook and all.
	texture: string?,
	color: ColorPalette?,
	-- Wins over `color` when both are set.
	--
	-- `color` collapses a palette to `ColorSequence.new(primary)` — one flat
	-- tint for the particle's whole life, which is all a solid-blob sprite
	-- needs. A flipbook flame needs the opposite: white-hot at birth,
	-- orange through the middle, deep red as it dies. That gradient is what
	-- makes the greyscale sheet read as fire rather than as an orange
	-- smudge, and it cannot be expressed as a palette.
	colorSequence: ColorSequence?,
	rate: number?,
	-- 0 draws the particle at full colour whatever the scene's lighting; 1
	-- (most templates) lets a dim arena darken it. Unset keeps the template's.
	lightInfluence: number?,
	lifetime: NumberRange?,
	size: NumberSequence?,
	speed: NumberRange?,
	spreadAngle: Vector2?,
	-- Thrown up in a cone of `spreadAngle`. The fire templates emit off a
	-- sphere, in every direction whatever the spread. Needs `upward` on the
	-- effect.
	jet: boolean?,
	rotation: NumberRange?,
	transparency: NumberSequence?,
	emitCount: number?,
	durationSec: number?,
}

export type BeamSpec = {
	template: string,
	color: ColorPalette?,
	lifetimeSec: number,
	width0: number?,
	width1: number?,
	segments: number?,
}

export type SoundSpec = {
	soundId: string,
	volume: number?,
	pitchRange: NumberRange?,
	-- 3D attenuation. Roblox defaults (EmitterSize 10, Inverse rolloff)
	-- are tuned for effects that happen on top of you: at the boss's
	-- 100-stud attack range they scale a sound to roughly a tenth of its
	-- volume, which is what made boss fire inaudible from cover. Set both
	-- on anything that must carry across the arena.
	emitterSize: number?,
	rollOffMaxDistance: number?,
}

----------------------------------------------------------------------
-- Solid pieces
----------------------------------------------------------------------
-- Pure data for Vfx/SolidBurst: low-poly Parts thrown by an effect entry.
-- Lengths are studs, times are seconds, angles are degrees. "Anchor" is
-- the Part or Attachment the effect plays on; its position and orientation
-- are read once, when the effect starts.

-- shard: a wedge blade, pointed along its long side. chunk: a block with
-- slightly uneven sides. ball: a sphere. leaf: a flat oval.
-- flame: a modelled flame (Vfx/VfxMesh) that flickers, tip along its long side.
-- crystal: a modelled cluster of ice. snowflake: a modelled six-pointed flake.
-- frostShard: a modelled single blade of ice.
export type SolidShape = "shard" | "chunk" | "ball" | "leaf" | "flame" | "crystal" | "snowflake" | "frostShard"
export type FlameName = "lick" | "fork" | "blaze"

-- One tinted copy of a flame, stacked on the others at the same foot.
export type FlameLayer = {
	color: Color3,
	-- Against the piece's own width and height.
	width: number,
	height: number,
	-- About the long side, so the layers' tongues do not line up.
	turnDeg: number,
}

export type SolidPieceSpec = {
	-- burst: fly out in a cone, fall, spin, shrink away.
	-- crown: pop into a ring round the point, hold, shrink away.
	-- rise: drift up from a disc, swaying.
	motion: "burst" | "crown" | "rise",
	shape: SolidShape,
	count: number,
	-- Longest side of a piece.
	size: NumberRange,
	-- One is picked per piece. Not read when `layers` is set.
	colors: { Color3 },
	lifetime: NumberRange,

	-- flame: which ones to pick from, and its colours from tip to foot. Each
	-- layer is a piece of its own against the piece cap.
	flames: { FlameName }?,
	layers: { FlameLayer }?,
	-- flame: an image that colours it from foot to tip. It covers the tints,
	-- which then show only while the modelled flame has not loaded.
	texture: string?,

	material: Enum.Material?,
	-- Sides as fractions of `size`, replacing the shape's own. Y is the
	-- long side that points along the flight or out of the ring.
	proportions: Vector3?,
	-- Over each piece's own life.
	transparency: NumberSequence?,
	-- Fades a piece that is close to the viewer's camera. For pieces big
	-- enough to fill the screen of someone casting at arm's length.
	clearsCamera: boolean?,
	-- Moves the point, in the anchor's space. Applied after `onGround`.
	offset: Vector3?,
	-- Drop the point to the floor below the anchor first.
	onGround: boolean?,
	-- Before the pieces appear; `staggerSec` adds a random extra per piece.
	delaySec: number?,
	staggerSec: number?,
	popSec: number?,
	-- How long the closing shrink takes. Not read by a flame, which fades
	-- see-through over its life instead.
	shrinkSec: number?,

	-- crown: ring radius. rise: disc radius. burst: start scatter.
	radius: number?,
	-- burst: launch speed. rise: climb speed.
	speed: NumberRange?,
	-- burst: half-angle of the cone round the anchor's up; 180 is a sphere.
	spreadDeg: number?,
	-- burst: studs per second squared, downward.
	gravity: number?,
	-- burst and rise.
	spinDegPerSec: number?,
	-- crown: lean away from the centre; 0 stands up, 90 lies flat.
	tiltDeg: number?,
	-- crown: random turn of each piece about its long side.
	twistDeg: number?,
	-- crown: 0 (the default) is an even ring, 1 a wild one: gaps and clumps,
	-- mixed girths and leans, and one side taller than the other.
	disorder: number?,
	-- rise.
	swayStuds: number?,
	swayHz: number?,
}

-- A flat ring that opens on the floor below the anchor, then fades.
export type SolidRingSpec = {
	motion: "ring",
	radius: number,
	-- The first colour is the outline; the second, if any, the fill.
	colors: { Color3 },
	lifetime: NumberRange,
	-- Radius it starts at, as a fraction of `radius`.
	startFraction: number?,
	growSec: number?,
	fadeSec: number?,
	strokeStuds: number?,
	-- Leave nil for an outline only.
	fillTransparency: number?,
	offset: Vector3?,
	delaySec: number?,
}

export type SolidSpec = SolidPieceSpec | SolidRingSpec

export type EffectSpec = {
	emitters: { EmitterSpec }?,
	beam: BeamSpec?,
	light: { color: Color3, brightness: number, durationSec: number }?,
	sound: SoundSpec?,
	-- Low-poly Parts, drawn by Vfx/SolidBurst. They time themselves, so
	-- `totalDurationSec` does not have to cover them.
	solids: { SolidSpec }?,
	totalDurationSec: number,
	-- Descriptive metadata: nothing reads this. `spawnEffect` takes its
	-- anchor from the caller, so this documents where an effect is *meant*
	-- to hang rather than deciding it. Kept honest anyway — it named
	-- `casterStaffTip` for a while after Phase 5.7 deleted the staff, and
	-- because no code path consumed it the stale name cost nothing and so
	-- went unnoticed. A field that cannot fail loudly has to be corrected
	-- deliberately.
	anchor: "caster" | "targetRoot" | "targetHumanoidRootPart" | "targetHead" | "worldPosition",
	durationFromSpec: boolean?,
	upward: boolean?,
}

----------------------------------------------------------------------
-- Projectile bodies
----------------------------------------------------------------------
-- The *solid* of a drawn shot — the Part CosmeticProjectile builds and
-- flies — as opposed to the particles spawnEffect hangs off it.
--
-- Kept in its own table (VfxConfig.PROJECTILE_BODIES, below its EFFECTS list) and
-- keyed by the same `cosmeticEffectId`, rather than as a field on
-- EffectSpec. spawnEffect deals in emitters, sound and light and has no
-- business knowing a shot has a shape; a projectile-only field on the spec
-- every cast burst also uses would be dead weight on all of them. One id
-- still describes one complete look — the two tables are read with one key.
--
-- A shot with no entry here renders the way every shot did before
-- 2026-08-10: an axis-aligned neon cube. That fallback is what keeps this
-- optional for any future non-fire projectile.
export type ProjectileTrailSpec = {
	-- Distance between the two trail attachments — the ribbon's width where
	-- it leaves the shot. Deliberately independent of the part's size, so a
	-- thin bolt can still drag a streak wide enough to read at range.
	widthStuds: number,
	lifetimeSec: number,
	color: ColorSequence,
	transparency: NumberSequence,
}

export type ProjectileBodySpec = {
	-- "orb" is a plain sphere. "bolt" stretches that sphere along the
	-- direction of travel into a comet head.
	shape: "orb" | "bolt",
	-- Multiplier on the body's length along travel. Ignored for "orb".
	stretch: number?,
	-- Multiplier on the cross-section. Cosmetic only, and it has to stay
	-- that way: CosmeticProjectile measures shield contact against the
	-- *gameplay* size it was launched with, never the rendered one. A
	-- slimmed bolt that shrank the shell padding would start slipping
	-- through bubbles the server blocks it on.
	girth: number?,
	-- Replaces the shot's own colour on the solid core. Fire wants a
	-- white-hot centre with the spell's orange living in the flame and the
	-- trail around it; without this the core is one flat orange ball and the
	-- particles have nothing to be hotter than.
	coreColor: Color3?,
	trail: ProjectileTrailSpec?,
	-- Honours PERF.allowLights like every other light in this file. Worth
	-- setting only on shots that arrive one at a time — one light per shot
	-- means a 20-round boss volley puts 20 dynamic lights in the arena.
	light: { color: Color3, brightness: number, rangeStuds: number }?,
}

export type PerfConfig = {
	maxBlockPops: number,
	maxSolidPieces: number,
	allowLights: boolean,
}

----------------------------------------------------------------------
-- What the per-school effect files (Vfx/Effects/*) are handed
----------------------------------------------------------------------
-- They cannot require VfxConfig (it requires them), so everything they
-- share with it arrives here.
export type EffectContext = {
	colors: { [Colors.SpellColor]: ColorPalette },
	sfx: { [string]: any },
	fire: {
		flame: ColorSequence,
		ember: ColorSequence,
		smoke: ColorSequence,
		light: Color3,
	},
	sfxJitter: NumberRange,
	quietCastVolumeScale: number,
	stoneDust: ColorPalette,
	castEntry: (palette: ColorPalette, tier: number, soundId: string?, volumeScale: number?) -> EffectSpec,
	stoneRiseEmitters: () -> { EmitterSpec },
}

export type SchoolEffects = (context: EffectContext) -> { [string]: EffectSpec }

return {}
