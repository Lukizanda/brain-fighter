--!strict
----------------------------------------------------------------------
-- VfxConfig
----------------------------------------------------------------------
-- Shared VFX configuration: per-color palettes, effect specs, and
-- performance guardrails. Populated across multiple phases:
--   Phase A — COLORS + PERF table (this file)
--   Phase C — EFFECTS entries (cast/impact per tier and kind)
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Colors = require(ReplicatedStorage.Shared.Core.Colors)
local VfxTypes = require(ReplicatedStorage.Shared.Vfx.VfxTypes)

export type ColorPalette = VfxTypes.ColorPalette
export type EmitterSpec = VfxTypes.EmitterSpec
export type BeamSpec = VfxTypes.BeamSpec
export type SoundSpec = VfxTypes.SoundSpec
export type SolidShape = VfxTypes.SolidShape
export type SolidPieceSpec = VfxTypes.SolidPieceSpec
export type SolidRingSpec = VfxTypes.SolidRingSpec
export type SolidSpec = VfxTypes.SolidSpec
export type EffectSpec = VfxTypes.EffectSpec
export type ProjectileTrailSpec = VfxTypes.ProjectileTrailSpec
export type ProjectileBodySpec = VfxTypes.ProjectileBodySpec
export type PerfConfig = VfxTypes.PerfConfig

local VfxConfig = {}

-- Set (true) on a rig's part that is worn rather than body, such as the
-- Brain's cap: FreezeVfx and InfernoVfx leave it alone, as they do an
-- Accessory.
VfxConfig.COSTUME_ATTRIBUTE = "Costume"

VfxConfig.COLORS = {
	red   = { primary = Color3.fromHex("#FF3030"), glow = Color3.fromHex("#FF8080"), accent = Color3.fromHex("#FFB060") },
	green = { primary = Color3.fromHex("#30FF60"), glow = Color3.fromHex("#80FFB0"), accent = Color3.fromHex("#FFFFFF") },
	blue  = { primary = Color3.fromHex("#3080FF"), glow = Color3.fromHex("#80C0FF"), accent = Color3.fromHex("#80FFFF") },
} :: { [Colors.SpellColor]: ColorPalette }

local C = VfxConfig.COLORS

----------------------------------------------------------------------
-- Fire
----------------------------------------------------------------------
-- Shared by the two lanes that draw Inferno's fire, so they can't drift
-- into looking like two different spells: the one-shot eruption
-- (`impact_damage_t3` below, via spawnEffect) and the lingering burn
-- (`StatusVisuals/InfernoVfx`, driven by the `_burning` attribute).
--
-- Deliberately NOT an entry in COLORS. That table is the *spell* palette
-- keyed by the three castable colours, and a fourth key would imply a
-- fourth castable colour — the same reasoning that keeps STONE_DUST out of
-- it further down.
--
-- These are ColorSequences rather than flat tints because the flipbook
-- sheet they drive (`FireFlame` / `FireSmoke` in ReplicatedStorage.
-- VfxTemplates) is greyscale. A flat orange over greyscale flame frames
-- reads as an orange smudge; a gradient that cools from white-hot through
-- orange to a dying red over the particle's life is what actually reads as
-- combustion. Graded for the bright gym (2026-12-25): the white-hot birth is
-- short and yellow, because anything near white washes out on cream walls.
-- The impacts draw the flame body alpha-blended (see Effects/Red); shots and
-- the burn still draw it additively.
VfxConfig.FIRE = {
	-- The body of the flame.
	flame = ColorSequence.new({
		ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 188, 40)),
		ColorSequenceKeypoint.new(0.14, Color3.fromRGB(255, 118, 0)),
		ColorSequenceKeypoint.new(0.55, Color3.fromRGB(232, 58, 0)),
		ColorSequenceKeypoint.new(1.00, Color3.fromRGB(110, 18, 6)),
	}),

	-- Sparks thrown clear of the body. Stays hot longer than the flame —
	-- an ember that cooled on the same curve would vanish into the smoke
	-- instead of arcing away from it.
	ember = ColorSequence.new({
		ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 208, 80)),
		ColorSequenceKeypoint.new(0.60, Color3.fromRGB(255, 118, 10)),
		ColorSequenceKeypoint.new(1.00, Color3.fromRGB(190, 46, 10)),
	}),

	-- Charcoal, not black: pure black smoke disappears against the arena's
	-- dark geometry and silhouettes badly against the skybox.
	smoke = ColorSequence.new({
		ColorSequenceKeypoint.new(0.00, Color3.fromRGB(70, 48, 40)),
		ColorSequenceKeypoint.new(1.00, Color3.fromRGB(34, 30, 30)),
	}),

	-- The glow Inferno casts on its surroundings, shared by the eruption's
	-- one-shot light and the flicker that rides the burn.
	light = Color3.fromRGB(255, 138, 46),

	-- What the blast does to the viewer's screen (ScreenImpact.Profile).
	--
	-- Restrained on purpose, and the numbers are small for a reason: this
	-- fires for every player who can see the hit, several times a fight,
	-- and a screen effect that is merely strong the first time is nausea by
	-- the tenth. Brightness 0.09 and a 0.4-stud shake are at the threshold
	-- where you feel the hit without being able to point at an effect.
	--
	-- `releaseSec` is short next to the 3 s burn on purpose. This is the
	-- detonation's punch, not the fire's mood — the lingering warmth comes
	-- from the burning rig's own PointLight, which is in the world and
	-- therefore falls off with distance and hides behind cover the way a
	-- fire should. A screen tint held for three seconds would do neither.
	screen = {
		tintColor  = Color3.fromRGB(255, 214, 176),
		brightness = 0.09,
		contrast   = 0.12,
		blurSize   = 8,
		shakeStuds = 0.4,
		shakeHz    = 11,
		releaseSec = 0.55,
	},

	-- Beyond this the blast gets no screen layer at all: the falloff is
	-- linear from the camera to here. Roughly the width of the arena, so an
	-- Inferno across the map still registers faintly and one across the
	-- room lands at nearly full strength.
	screenFalloffStuds = 140,
}

----------------------------------------------------------------------
-- Projectile look constants
----------------------------------------------------------------------
-- Shared by a delivery cosmetic's particle entry (EFFECTS) and its solid
-- body (PROJECTILE_BODIES), which are two tables read with one key and so
-- must not drift apart on colour.

-- A projectile core is a Neon sphere, so this is light being emitted rather
-- than surface colour — and that is exactly the trap. The first version of
-- this was FIRE.flame's white-hot birth colour (255, 238, 196), on the
-- reasoning that the orange belongs to the sheath and the core should be
-- what the sheath is hotter than. On screen every shot rendered as a flat
-- white disc: Neon clips a near-white tint to pure white, there is no
-- gradient across a single Part to recover it, and the stretched bolt
-- silhouette vanished inside the blowout.
--
-- So the core carries the orange and the *particles* carry the white — the
-- opposite of the original split, and the one that actually reads as
-- molten. Verified by screenshot, not reasoning; a value this close to
-- clipping cannot be judged from the hex.
local FIRE_CORE_COLOR = Color3.fromRGB(255, 152, 48)

-- The Wizard boss's bolt. Deliberately neither in COLORS nor in FIRE: it is
-- not a castable spell colour and it is not fire (the shot freezes). The
-- only two things that draw it are its own EFFECTS entry and its trail, so
-- it stays a local rather than becoming a fourth public palette.
--
-- Core pulled off near-white for the same clipping reason as the fire one
-- above; the pale end of the gradient survives on the particles, which are
-- small and sparse enough not to saturate.
local ARCANE_CORE_COLOR = Color3.fromRGB(166, 110, 255)
local ARCANE_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0.00, Color3.fromRGB(226, 208, 255)),
	ColorSequenceKeypoint.new(0.45, Color3.fromRGB(150, 96, 255)),
	ColorSequenceKeypoint.new(1.00, Color3.fromRGB(72, 30, 150)),
})

-- What a fire trail fades through, and pointedly NOT FIRE.flame.
--
-- That sequence is built for a particle that is born white-hot and cools
-- over its own lifetime, which is right for a sprite and wrong for a
-- ribbon: a Trail's gradient runs along its *length*, so FIRE.flame put the
-- white end at the shot and left a wide pale band trailing behind every
-- projectile. This one starts at the core's own orange — so the ribbon
-- looks like it is leaving the shot rather than being a separate white
-- object attached to it — and cools into the same deep red the flame dies at.
local FIRE_TRAIL_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 170, 60)),
	ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 92, 20)),
	ColorSequenceKeypoint.new(1.00, Color3.fromRGB(140, 26, 8)),
})

-- Every projectile trail fades over its own length rather than ending on a
-- hard edge — a ribbon that stops dead reads as a bug, not as a streak.
--
-- The midpoint is what keeps it from reading as a solid bar. A straight
-- 0→1 ramp holds most of its opacity across most of its length, which at
-- these widths is a painted stripe; dropping it to 0.7 by the halfway mark
-- puts the visible mass right behind the shot where a wake belongs.
local TRAIL_FADE = NumberSequence.new({
	NumberSequenceKeypoint.new(0.0, 0.35),
	NumberSequenceKeypoint.new(0.5, 0.70),
	NumberSequenceKeypoint.new(1.0, 1.00),
})

----------------------------------------------------------------------
-- SFX
----------------------------------------------------------------------
-- Every sound here was synthesized for this game (tools/sfx; the theme is
-- wiki/design/AudioDirection.md) and uploaded 2026-11-28 (the nine casts and
-- three hits that carry their spell's colour: 2026-12-17). One entry per
-- uploaded file, named after it: `castFirebolt` is BF_Firebolt_Cast.
-- tools/sfx/chosen.json maps each id back to the render it came from.
--
-- Roblox cannot replace an audio asset in place, so shipping a re-render
-- means a new upload and a new id on its line here.
--
-- The files are already balanced against each other and pitched as
-- chosen. A SoundSpec's `volume` now says only how prominent the event
-- should be, and `pitchRange` is either absent or SFX_JITTER.

-- Public so code that plays a sound outside the EFFECTS table (FizzleSound,
-- the status loops) reads its id from here.
VfxConfig.SFX = {
	-- Casts, one per spell.
	castFirebolt  = "rbxassetid://115330269043537",
	castFireball  = "rbxassetid://101888215726738",
	castInferno   = "rbxassetid://113880956097334",
	castFrostNip  = "rbxassetid://95000335486037",
	castShield    = "rbxassetid://71030331348752",
	castBlizzard  = "rbxassetid://70522587992700",
	castMend      = "rbxassetid://102922601567507",
	castStoneWall = "rbxassetid://124081534546014",

	-- Shots in flight (one-shot at launch; the sound rides the shot).
	flightFirebolt = "rbxassetid://115859273363493",
	flightFireball = "rbxassetid://86347100139772",
	flightFrostNip = "rbxassetid://136733784897336",

	-- Impacts.
	damageHit         = "rbxassetid://86183258921142",
	fireballExplosion = "rbxassetid://119657114308765",
	infernoEruption   = "rbxassetid://86995873917114",
	healHit           = "rbxassetid://85635063969308",
	freezeHit         = "rbxassetid://140529085208725",
	knockup           = "rbxassetid://91088698801249",
	projectileDeath   = "rbxassetid://96481499721792",
	iceCasing         = "rbxassetid://89960361792242",

	-- Ice: melting off a rig, and a freeze or chill ending.
	iceMelt    = "rbxassetid://127518345919481",
	iceShatter = "rbxassetid://114700906882378",

	-- Blizzard's storm: the warning's build-up is timed to its 0.6 s ring.
	stormLand = "rbxassetid://113605102290372",
	stormArm  = "rbxassetid://93794232038640",
	stormLoop = "rbxassetid://114287286136985",
	stormEnd  = "rbxassetid://140285800397248",

	-- Pootunia. The sprout says its name.
	plantSprout = "rbxassetid://113540869992195",
	seedShot  = "rbxassetid://101346288943193",
	seedHit   = "rbxassetid://78123342554499",
	plantHeal = "rbxassetid://102173088604061",
	plantHurt = "rbxassetid://120281393027354",
	plantDie  = "rbxassetid://77575116315346",
	plantWilt = "rbxassetid://108028439029499",

	-- A tap picking a target.
	targetMark = "rbxassetid://105058289056587",

	-- Shield.
	shieldForm    = "rbxassetid://126949143318318",
	shieldBlock   = "rbxassetid://131971891766020",
	shieldBreak   = "rbxassetid://121646135352719",
	shieldHumLoop = "rbxassetid://71008617796891",
	shieldShockwave = "rbxassetid://117755482929251",

	-- Stone Wall and breakable walls.
	stoneWallRise   = "rbxassetid://104161989791265",
	stoneWallSettle = "rbxassetid://92655546106611",
	wallCrack       = "rbxassetid://134464835585870",
	wallBreak       = "rbxassetid://116693152353200",

	-- Burning status (loops while a rig is alight).
	burningLoop = "rbxassetid://85840446001408",

	-- Letter blocks: one crack per block colour, and the mana stream
	-- reaching the collector. The stream's landing is baked into the file
	-- at 0.4 s, which is collectStream's FLIGHT_SEC; change one and the
	-- other needs a re-render.
	collectCrackRed   = "rbxassetid://135293838277497",
	collectCrackGreen = "rbxassetid://95753410288051",
	collectCrackBlue  = "rbxassetid://93924423436990",
	collectCrackGold  = "rbxassetid://118427458345031",
	collectStream     = "rbxassetid://85899561060457",

	-- A refused cast or tap (not enough mana, no target, wrong letter).
	fizzle = "rbxassetid://117629874881051",

	-- Movement.
	dash = "rbxassetid://115473951508544",
	roll = "rbxassetid://132633008944877",

	-- Arena teleporter.
	teleportDepart = "rbxassetid://123125336822302",
	teleportArrive = "rbxassetid://132685040057320",

	-- Boss.
	bossVolleyShot    = "rbxassetid://102514507441726",
	bossSlamRise      = "rbxassetid://85211191488518",
	bossGroundSlam    = "rbxassetid://133471793656361",
	bossWardUp        = "rbxassetid://131833607210599",
	bossWardBreak     = "rbxassetid://117899208805743",
	bossEntranceStart = "rbxassetid://117794862594407",
	bossEntranceLand  = "rbxassetid://74287162499968",
	bossEat           = "rbxassetid://92068123708895",
	-- The eye laser (beam and electric; Burn is a cutting torch).
	bossLaserCharge   = "rbxassetid://126921729524267",
	bossLaserFire     = "rbxassetid://131254885488634",
	bossLaserLoop     = "rbxassetid://79219635870837",
	bossLaserBurn     = "rbxassetid://136074496746535", -- where the beam lands
	bossLaserEnd      = "rbxassetid://74407109911207",
	-- The warning as an attack is coming (HUD, BossWarningConfig).
	bossWarnLaser        = "rbxassetid://124264060282939",
	bossWarnBomb         = "rbxassetid://76421656581265",
	bossWarnSlam         = "rbxassetid://132851784078180",
	-- Its death. The sting is the victory card's.
	bossDeathGroan       = "rbxassetid://102229103840865",
	bossDeathStrain      = "rbxassetid://110482895836128",
	bossDeathBurst       = "rbxassetid://91420721110893",
	bossDeathCap         = "rbxassetid://91026394502482",
	bossDeathSting       = "rbxassetid://132785230512992",
	-- Its mumble as a speech bubble opens, by mood (BossDialogueConfig).
	bossTalkSmug1        = "rbxassetid://92796445500320",
	bossTalkSmug2        = "rbxassetid://136609189441902",
	bossTalkSmug3        = "rbxassetid://74119988383130",
	bossTalkAngry1       = "rbxassetid://125457463340335",
	bossTalkAngry2       = "rbxassetid://75551752604993",
	bossTalkAngry3       = "rbxassetid://110804288434143",
	bossTalkSurprised1   = "rbxassetid://130340980751652",
	bossTalkSurprised2   = "rbxassetid://113576234696372",
	bossTalkHurt1        = "rbxassetid://103890387075443",
	bossTalkHurt2        = "rbxassetid://120272602133387",
	bossTalkHurt3        = "rbxassetid://136685255059668",

	-- Scramble puzzle.
	scrambleLand   = "rbxassetid://140483683990822",
	scrambleHatch  = "rbxassetid://89847094308621",
	scrambleTap    = "rbxassetid://80135051451559",
	scrambleDefuse = "rbxassetid://84460573857198",
}

-- How the client's FizzleSound plays the fizzle file: as chosen, at its own
-- pitch and full volume.
VfxConfig.SFX.FIZZLE_PLAYBACK_SPEED = 1
VfxConfig.SFX.FIZZLE_VOLUME = 1

-- Volumes for the two status loops, read by InfernoVfx and ShieldVfx.
-- Both sit under the one-shots: a loop that plays for seconds at a hit's
-- level buries everything that happens during it.
VfxConfig.SFX.BURNING_LOOP_VOLUME = 0.5
VfxConfig.SFX.SHIELD_HUM_LOOP_VOLUME = 0.3

local SFX = VfxConfig.SFX

-- A slight per-play pitch spread for sounds that repeat many times a
-- minute (hits, shots, cracks in stone), so a volley is not one sample
-- twenty times. Narrow on purpose: these files are pitched by design, and
-- the old placeholder ranges (down to 0.28) existed only to bend one stock
-- sample into several roles.
local SFX_JITTER = NumberRange.new(0.97, 1.03)

-- Reach for sounds that happen at the boss and must carry across the
-- arena. See SoundSpec for why the engine defaults do not.
local ARENA_EMITTER_SIZE = 120
local ARENA_ROLLOFF_MAX_DISTANCE = 400

-- The Shield and Blizzard cast files average about 5 dB under the other
-- casts: the sharp glass tick that opens them sets their peak, and files
-- are levelled by peak. This makes up the difference at play time.
local QUIET_CAST_VOLUME_SCALE = 1.7

-- Tier-keyed emitter knobs. Pattern: T1 small/narrow → T3 wide/dense.
-- One shared profile per tier so red/green/blue cast bursts feel uniform
-- in *intensity* (the spell tier) and only differ in *hue* (the color).
local function castEmitter(template: string, palette: ColorPalette, profile: {
	emitCount: number,
	lifetime: NumberRange,
	sizePeak: number,
	speed: NumberRange,
	spreadDeg: number,
}): EmitterSpec
	return {
		template     = template,
		color        = palette,
		emitCount    = profile.emitCount,
		lifetime     = profile.lifetime,
		size         = NumberSequence.new({
			NumberSequenceKeypoint.new(0.0, profile.sizePeak * 0.65),
			NumberSequenceKeypoint.new(0.4, profile.sizePeak),
			NumberSequenceKeypoint.new(1.0, 0.0),
		}),
		speed        = profile.speed,
		spreadAngle  = Vector2.new(profile.spreadDeg, profile.spreadDeg),
		rotation     = NumberRange.new(-180, 180),
		transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0.0, 0.0),
			NumberSequenceKeypoint.new(1.0, 1.0),
		}),
	}
end

local TIER_PROFILES = {
	[1] = { template = "BurstSmall",  emitCount = 14, lifetime = NumberRange.new(0.20, 0.32), sizePeak = 0.55, speed = NumberRange.new(6, 10),   spreadDeg = 35, totalSec = 0.45, soundVol = 0.8 },
	[2] = { template = "BurstMedium", emitCount = 30, lifetime = NumberRange.new(0.30, 0.55), sizePeak = 0.80, speed = NumberRange.new(10, 18),  spreadDeg = 50, totalSec = 0.60, soundVol = 1.0 },
	[3] = { template = "BurstMedium", emitCount = 50, lifetime = NumberRange.new(0.40, 0.75), sizePeak = 1.10, speed = NumberRange.new(15, 25),  spreadDeg = 60, totalSec = 0.75, soundVol = 1.0 },
	[4] = { template = "BurstMedium", emitCount = 36, lifetime = NumberRange.new(0.35, 0.60), sizePeak = 0.90, speed = NumberRange.new(12, 20),  spreadDeg = 45, totalSec = 0.65, soundVol = 1.0 },
}

-- Without a `soundId` the burst is silent.
local function castEntry(palette: ColorPalette, tier: number, soundId: string?, volumeScale: number?): EffectSpec
	local p = TIER_PROFILES[tier]
	return {
		emitters = {
			castEmitter(p.template, palette, {
				emitCount = p.emitCount,
				lifetime  = p.lifetime,
				sizePeak  = p.sizePeak,
				speed     = p.speed,
				spreadDeg = p.spreadDeg,
			}),
		},
		sound            = if soundId then { soundId = soundId, volume = p.soundVol * (volumeScale or 1) } else nil,
		totalDurationSec = p.totalSec,
		-- Was "casterStaffTip" until Phase 5.7 deleted the staff.
		anchor           = "caster",
	}
end

----------------------------------------------------------------------
-- Block pop (Phase 5.7)
----------------------------------------------------------------------
-- The burst when a letter block is tapped. One entry per block colour so
-- the pop reads as "you took a red" at a glance, which is tactical
-- information once PvP lands — see design/tap-to-pop.md.
--
-- Wildcard gold is a fourth palette here but deliberately NOT a fourth
-- key in COLORS: that table is the *spell* palette keyed by the three
-- castable colours, and a gold entry would imply a gold spell. Same
-- reasoning as STONE_DUST below. The tint matches
-- LetterBlocks.COLOR_TINTS' gold so the burst matches the block it came
-- from; the two are duplicated rather than shared because VfxConfig has
-- no business requiring a gameplay module.
local WILDCARD_GOLD: ColorPalette = {
	primary = Color3.fromHex("#EAB308"),
	glow    = Color3.fromHex("#FDE68A"),
	accent  = Color3.fromHex("#FFFFFF"),
}

-- Smaller and faster than a cast burst on purpose. A pop happens several
-- times per word — at cast-burst weight it would dominate the screen and
-- bury the spell it is feeding.
local function blockPopEntry(palette: ColorPalette, soundId: string): EffectSpec
	return {
		emitters = {
			castEmitter("BurstSmall", palette, {
				emitCount = 18,
				lifetime  = NumberRange.new(0.18, 0.34),
				sizePeak  = 0.5,
				speed     = NumberRange.new(8, 16),
				spreadDeg = 180, -- a block bursts outward in every direction
			}),
		},
		-- No pitch spread: the four cracks are pitched apart by colour, and
		-- the user chose them by ear in a fast-speller run of identical hits.
		sound            = { soundId = soundId, volume = 0.55 },
		totalDurationSec = 0.45,
		-- "worldPosition", not a "blockPosition" of its own: the block is
		-- already being destroyed when this plays, so the burst is handed a
		-- Vector3 read before the teardown. There is no block left to anchor
		-- to, which is the same reason BlockShootService uses playAt rather
		-- than playOn.
		anchor           = "worldPosition",
	}
end

----------------------------------------------------------------------
-- Stone Wall rise
----------------------------------------------------------------------
-- Grit and dust, not a spell colour. The wall shoulders its way up out
-- of the floor, so what comes off the base is earth — tinting it green
-- like the rest of the green tier would read as sparks.
--
-- Deliberately not a fourth entry in COLORS: that table is the *spell*
-- palette, keyed by the three spell colours, and adding to it would
-- imply a fourth castable colour.
local STONE_DUST: ColorPalette = {
	primary = Color3.fromRGB(122, 108, 92),
	glow    = Color3.fromRGB(160, 146, 128),
	accent  = Color3.fromRGB(96, 86, 74),
}

-- How long the emitters keep throwing dust. Must outlast the wall's whole
-- arrival — SkillVisuals BARRIER_TELL_SEC + BARRIER_RISE_SEC, 0.18 + 0.55
-- — so the plume is still going when the slab lands and doesn't cut out
-- mid-climb. Can't read those constants directly: SkillVisuals requires
-- this module, so the dependency only runs one way. Hence the duplicated
-- number and this note.
local WALL_RISE_EMIT_SEC = 0.85

-- Longest a dust particle lives. The anchor has to outlive the last
-- particle spawned on the last frame of the emit window, so both entries
-- below set totalDurationSec to the sum of the two.
local WALL_RISE_DUST_MAX_LIFETIME_SEC = 1.1

-- How long the crack snap needs its anchor to survive. The sample is
-- 0.39 s, and `wall_crack` plays it as slow as 0.55 speed, which stretches
-- it to ~0.71 s; a shorter anchor would cut the tail off the fracture that
-- fires closest to the wall's collapse.
local WALL_CRACK_SOUND_SEC = 0.75

-- Two layers, shared by the sounded centre entry and the silent flank
-- one so they can never drift apart:
--   dust — slow, wide, long-lived; the body of the plume
--   grit — fast chips thrown clear of the base; the detail that sells it
--          as rock rather than smoke
local function stoneRiseEmitters(): { EmitterSpec }
	return {
		{
			template    = "BurstMedium",
			color       = STONE_DUST,
			rate        = 80,
			durationSec = WALL_RISE_EMIT_SEC,
			lifetime    = NumberRange.new(0.50, WALL_RISE_DUST_MAX_LIFETIME_SEC),
			size        = NumberSequence.new({
				NumberSequenceKeypoint.new(0.0, 0.6),
				NumberSequenceKeypoint.new(0.5, 1.5),
				NumberSequenceKeypoint.new(1.0, 2.2),
			}),
			-- Slow and wide: dust boiling up around the base, not a jet.
			speed        = NumberRange.new(2, 7),
			spreadAngle  = Vector2.new(80, 80),
			rotation     = NumberRange.new(-180, 180),
			transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0.0, 0.45),
				NumberSequenceKeypoint.new(0.3, 0.55),
				NumberSequenceKeypoint.new(1.0, 1.00),
			}),
		},
		{
			template    = "ImpactBurst",
			color       = STONE_DUST,
			rate        = 35,
			durationSec = WALL_RISE_EMIT_SEC,
			lifetime    = NumberRange.new(0.35, 0.70),
			size        = NumberSequence.new({
				NumberSequenceKeypoint.new(0.0, 0.35),
				NumberSequenceKeypoint.new(1.0, 0.0),
			}),
			speed       = NumberRange.new(9, 20),
			-- Narrower than the dust so the chips arc up along the slab's
			-- face instead of spraying flat across the floor.
			spreadAngle = Vector2.new(45, 45),
			rotation    = NumberRange.new(-180, 180),
		},
	}
end

----------------------------------------------------------------------
-- Charge motes
----------------------------------------------------------------------
-- The halo that swirls around a charging orb. Rate is the base for T1;
-- ChargeOrbVfx multiplies it by tier and again at the ceiling, so this
-- number sets the floor of the ramp rather than its whole range.
--
-- Small, fast, short-lived particles: this layer has to read as loose
-- mana being pulled in, and anything slower or bigger reads as smoke
-- coming off the player instead.
local CHARGE_MOTE_BASE_RATE = 14

local function chargeMotesEntry(palette: ColorPalette): EffectSpec
	return {
		emitters = {
			{
				template     = "ImpactBurst",
				color        = palette,
				rate         = CHARGE_MOTE_BASE_RATE,
				lifetime     = NumberRange.new(0.30, 0.60),
				size         = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.55),
					NumberSequenceKeypoint.new(1.0, 0.05),
				}),
				-- Slow, because these are already *at* the orb — the inward
				-- travel is the Part motes ChargeOrbVfx flies in from the
				-- ring, not this layer.
				speed        = NumberRange.new(1, 4),
				spreadAngle  = Vector2.new(180, 180),
				transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.25),
					NumberSequenceKeypoint.new(1.0, 1.00),
				}),
			},
		},
		-- Sustained, so there is no natural end to declare. ChargeOrbVfx owns
		-- the lifetime and never hands this entry to spawnEffect; the value is
		-- here only because EffectSpec requires it.
		totalDurationSec = 0,
		anchor           = "caster",
	}
end

-- Chunks, sparks and a puff knocked off a BreakableWall that is still
-- standing, scaled by `strength` (1 = a hit). The chunks are padding and hot
-- scraps, so they show against pale and dark cover alike.
local WALL_CHUNK_COLORS = { Color3.fromRGB(240, 226, 196), Color3.fromRGB(226, 62, 30), Color3.fromRGB(74, 78, 86) }
local WALL_SPARK: ColorPalette = {
	primary = Color3.fromRGB(255, 150, 40),
	glow    = Color3.fromRGB(255, 200, 110),
	accent  = Color3.fromRGB(230, 60, 20),
}

local function wallChipEntry(strength: number, sound: SoundSpec): EffectSpec
	local emitters: { EmitterSpec } = {
		{
			template     = "BurstMedium",
			color        = STONE_DUST,
			emitCount    = math.ceil(7 * strength),
			lifetime     = NumberRange.new(0.35, 0.70),
			size         = NumberSequence.new({
				NumberSequenceKeypoint.new(0.0, 0.5),
				NumberSequenceKeypoint.new(1.0, 1.8),
			}),
			speed        = NumberRange.new(2, 6),
			spreadAngle  = Vector2.new(180, 180),
			rotation     = NumberRange.new(-180, 180),
			transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0.0, 0.45),
				NumberSequenceKeypoint.new(1.0, 1.00),
			}),
		},
		{
			template    = "ImpactBurst",
			color       = WALL_SPARK,
			emitCount   = math.ceil(14 * strength),
			lifetime    = NumberRange.new(0.30, 0.55),
			size        = NumberSequence.new({
				NumberSequenceKeypoint.new(0.0, 0.6),
				NumberSequenceKeypoint.new(1.0, 0.0),
			}),
			speed       = NumberRange.new(7, 15),
			spreadAngle = Vector2.new(180, 180),
			rotation    = NumberRange.new(-180, 180),
		},
	}
	local solids: { SolidSpec } = {
		{
			motion        = "burst",
			shape         = "chunk",
			count         = math.ceil(7 * strength),
			size          = NumberRange.new(0.3, 0.75),
			colors        = WALL_CHUNK_COLORS,
			speed         = NumberRange.new(9, 20),
			spreadDeg     = 75,
			gravity       = 55,
			lifetime      = NumberRange.new(0.5, 0.9),
			spinDegPerSec = 400,
			shrinkSec     = 0.2,
		},
	}
	return {
		emitters         = emitters,
		solids           = solids,
		sound            = sound,
		totalDurationSec = WALL_CRACK_SOUND_SEC,
		anchor           = "worldPosition",
	}
end

VfxConfig.EFFECTS = {
	-- ── Cast bursts ────────────────────────────────────────────────────
	cast_red_t1   = castEntry(C.red,   1, SFX.castFirebolt),
	cast_red_t2   = castEntry(C.red,   2, SFX.castFireball),
	cast_red_t3   = castEntry(C.red,   3, SFX.castInferno),
	-- Volley (T4) is parked and has no sound of its own; it is a burst of
	-- firebolts, so it borrows Firebolt's.
	cast_red_t4   = castEntry(C.red,   4, SFX.castFirebolt),
	cast_blue_t1  = castEntry(C.blue,  1, SFX.castShield, QUIET_CAST_VOLUME_SCALE),
	cast_blue_t2  = castEntry(C.blue,  2, SFX.castFrostNip),
	cast_blue_t3  = castEntry(C.blue,  3, SFX.castBlizzard, QUIET_CAST_VOLUME_SCALE),
	-- Green was missing entirely until 2026-08-03: resolveCastId built
	-- "cast_green_tN", found no entry, and VfxController silently skipped
	-- the burst — so its spells cast with no muzzle effect and no sound
	-- at all. Green has only three tiers (no T4).
	cast_green_t1 = castEntry(C.green, 1, SFX.castMend),
	cast_green_t2 = castEntry(C.green, 2, SFX.castStoneWall),
	-- Silent: Pootunia is heard as it sprouts, at the same moment.
	cast_green_t3 = castEntry(C.green, 3),

	-- ── Charge motes ───────────────────────────────────────────────────
	-- The sparkle halo around a hold-to-charge orb. Unlike every other
	-- entry in this table these are *sustained*: the emitter runs for as
	-- long as the player holds the panel, and its Rate is scaled by the
	-- tier reached (frantic at the affordability ceiling).
	--
	-- That is why `rate` is set and `emitCount` / `durationSec` are not,
	-- and why ChargeOrbVfx instantiates these itself rather than going
	-- through spawnEffect: spawnEffect hands everything to Debris on a
	-- duration decided at author time, and a charge has no author-time
	-- duration. The spec is still authored here so the look lives with
	-- every other look in the game rather than as literals in a module.
	--
	-- Budget: one sustained emitter per charging player. ChargeOrbVfx enforces
	-- its own ceiling, so a crowded arena degrades to orb-without-halo — see
	-- MOTE_EMITTER_CAP there.
	charge_motes_red   = chargeMotesEntry(C.red),
	charge_motes_green = chargeMotesEntry(C.green),
	charge_motes_blue  = chargeMotesEntry(C.blue),

	-- ── Impact bursts ──────────────────────────────────────────────────
	-- The red impacts (impact_damage, _t2, _t3) are in Vfx/Effects/Red.

	-- Ice melting off a rig that cast red: chips thrown clear and a puff of
	-- steam. The shells dripping off the limbs are FreezeVfx's; this plays
	-- with them, from FreezeVfxController.
	status_melt = {
		emitters = {
			{
				template    = "ImpactBurst",
				color       = C.blue,
				emitCount   = 20,
				lifetime    = NumberRange.new(0.30, 0.55),
				size        = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.40),
					NumberSequenceKeypoint.new(1.0, 0.0),
				}),
				speed       = NumberRange.new(8, 16),
				spreadAngle = Vector2.new(180, 180),
				rotation    = NumberRange.new(-180, 180),
			},
			{
				template      = "FireSmoke",
				colorSequence = ColorSequence.new(Color3.fromRGB(235, 245, 255)),
				emitCount     = 12,
				lifetime      = NumberRange.new(0.6, 1.1),
				size          = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 1.5),
					NumberSequenceKeypoint.new(1.0, 4.5),
				}),
				speed         = NumberRange.new(3, 7),
				spreadAngle   = Vector2.new(35, 35),
				transparency  = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.35),
					NumberSequenceKeypoint.new(0.5, 0.60),
					NumberSequenceKeypoint.new(1.0, 1.00),
				}),
			},
		},
		sound            = { soundId = SFX.iceMelt, volume = 0.7 },
		totalDurationSec = 1.2,
		upward           = true,
		anchor           = "targetHumanoidRootPart",
	},

	-- knockup's gameplay handler is real (SkillEffects.knockup — an upward
	-- AssemblyLinearVelocity shove), used today by boss GroundSlam.
	impact_knockup = {
		emitters = {
			{
				template    = "ImpactBurst",
				color       = C.red,
				emitCount   = 12,
				lifetime    = NumberRange.new(0.25, 0.40),
				size        = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.4),
					NumberSequenceKeypoint.new(1.0, 0.0),
				}),
				speed       = NumberRange.new(12, 22),
				spreadAngle = Vector2.new(60, 60),
			},
		},
		sound            = { soundId = SFX.knockup, volume = 0.85 },
		totalDurationSec = 0.50,
		anchor           = "targetHumanoidRootPart",
	},

	impact_wall = {
		emitters = {
			{
				template    = "ImpactBurst",
				color       = C.green,
				emitCount   = 14,
				lifetime    = NumberRange.new(0.30, 0.55),
				size        = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.5),
					NumberSequenceKeypoint.new(1.0, 0.0),
				}),
				speed       = NumberRange.new(6, 12),
				spreadAngle = Vector2.new(180, 180),
			},
		},
		sound            = { soundId = SFX.stoneWallSettle, volume = 0.9 },
		totalDurationSec = 0.65,
		anchor           = "worldPosition",
	},

	-- Ground rumble under a Stone Wall while it climbs out of the floor.
	--
	-- Rate-based rather than a one-shot burst because it has to run for
	-- the whole rise: a single puff at t=0 reads as the wall having
	-- already arrived, which is the pop this effect exists to replace.
	--
	-- Played at the centre of the wall's base. The flanks get the silent
	-- `wall_rise_dust` instead — see SkillVisuals BARRIER_RISE_DUST_SPAN
	-- for why the plume is three points wide and why only one of them
	-- carries the audio.
	wall_rise_rumble = {
		emitters         = stoneRiseEmitters(),
		sound            = { soundId = SFX.stoneWallRise, volume = 0.8 },
		-- Emit window plus the slowest dust particle's full lifetime, so
		-- the anchor is never destroyed out from under a plume still in
		-- the air.
		totalDurationSec = WALL_RISE_EMIT_SEC + WALL_RISE_DUST_MAX_LIFETIME_SEC,
		anchor           = "worldPosition",
	},

	-- The same plume without the sound, for the points either side of the
	-- wall's centre. Identical emitters by construction, not by copy.
	wall_rise_dust = {
		emitters         = stoneRiseEmitters(),
		totalDurationSec = WALL_RISE_EMIT_SEC + WALL_RISE_DUST_MAX_LIFETIME_SEC,
		anchor           = "worldPosition",
	},

	-- One fracture snapping open across a Stone Wall, played by
	-- `client/Vfx/BarrierCrumbleController` as each crack appears.
	--
	-- Sound-only: the crack itself is SurfaceGui geometry on the slab, and
	-- this effect exists purely to give that geometry a voice. Nothing to
	-- emit, so no emitters — see spawnEffect, which plays audio outside the
	-- emitters guard precisely so a spec like this one works.
	--
	-- Pitched to 0.55–0.70, well under the 0.90–1.05 the freeze impact
	-- takes from the same asset and under `shieldBreak`'s 0.80–0.92. Ice
	-- cracks bright and stone cracks dull, and the three uses have to stay
	-- distinguishable while they share a sample. The range is also wide
	-- enough that six fractures on one wall don't read as one sound looped.
	--
	-- Quiet, and deliberately left on Roblox's default attenuation rather
	-- than the wide settings the boss cues use: this is the one case those
	-- defaults are tuned for. A crack matters to whoever is sheltering
	-- behind the wall, and it should fade for everyone else.
	wall_crack = {
		sound            = { soundId = SFX.wallCrack, volume = 0.6, pitchRange = SFX_JITTER },
		totalDurationSec = WALL_CRACK_SOUND_SEC,
		anchor           = "worldPosition",
	},

	-- A BreakableWall taking a hit, one hit from breaking, and creaking while
	-- the viewer shelters beside it (`client/Arena/BreakableWallVisuals`).
	wall_hit     = wallChipEntry(1, { soundId = SFX.wallCrack, volume = 0.45, pitchRange = SFX_JITTER }),
	wall_failing = wallChipEntry(2, { soundId = SFX.wallCrack, volume = 1, pitchRange = SFX_JITTER }),
	wall_creak   = wallChipEntry(0.5, { soundId = SFX.wallCrack, volume = 0.25, pitchRange = SFX_JITTER }),

	-- A BreakableWall giving way, played by
	-- `client/Arena/BreakableWallVisuals` at the wall's centre when the
	-- server publishes `WallState = "broken"`. A one-shot burst of the same
	-- stone dust and chips the Stone Wall's rise uses, with a collapse
	-- sound of its own.
	wall_break = {
		emitters = {
			{
				template    = "BurstMedium",
				color       = STONE_DUST,
				emitCount   = 26,
				lifetime    = NumberRange.new(0.60, WALL_RISE_DUST_MAX_LIFETIME_SEC),
				size        = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 1.2),
					NumberSequenceKeypoint.new(0.5, 3.0),
					NumberSequenceKeypoint.new(1.0, 4.5),
				}),
				speed        = NumberRange.new(4, 14),
				spreadAngle  = Vector2.new(180, 180),
				rotation     = NumberRange.new(-180, 180),
				transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.40),
					NumberSequenceKeypoint.new(0.4, 0.60),
					NumberSequenceKeypoint.new(1.0, 1.00),
				}),
			},
			{
				template    = "ImpactBurst",
				color       = STONE_DUST,
				emitCount   = 22,
				lifetime    = NumberRange.new(0.40, 0.80),
				size        = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.5),
					NumberSequenceKeypoint.new(1.0, 0.0),
				}),
				speed       = NumberRange.new(14, 30),
				spreadAngle = Vector2.new(180, 180),
				rotation    = NumberRange.new(-180, 180),
			},
		},
		sound            = { soundId = SFX.wallBreak, volume = 0.9 },
		totalDurationSec = WALL_RISE_DUST_MAX_LIFETIME_SEC + 0.1,
		anchor           = "worldPosition",
	},

	impact_buff = {
		emitters = {
			{
				template    = "HealBurst",
				color       = C.green,
				emitCount   = 14,
				lifetime    = NumberRange.new(0.4, 0.8),
				size        = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.3),
					NumberSequenceKeypoint.new(0.4, 0.5),
					NumberSequenceKeypoint.new(1.0, 0.0),
				}),
				speed       = NumberRange.new(3, 8),
				spreadAngle = Vector2.new(160, 160),
			},
		},
		-- No sound: the user wants none for now (2026-11-28).
		totalDurationSec = 0.85,
		anchor           = "targetHumanoidRootPart",
	},

	-- ── Delivery cosmetics ─────────────────────────────────────────────
	-- Attached to the moving projectile Part by SkillDelivery.projectile
	-- when deliveryParams.cosmeticEffectId is set. `durationSec` matches
	-- each spell's lifetimeSec so the trail emits for the whole flight.

	-- ⚠ Every entry below sets `rate` explicitly, and must.
	--
	-- Rebuilt 2026-08-10, and this is the first version of the three that
	-- has ever drawn a particle. They were authored on `BurstSmall` with a
	-- `durationSec` and no `rate` — and every template in
	-- ReplicatedStorage.VfxTemplates ships `Rate = 0`, which is correct for
	-- the burst effects that are the overwhelming majority of this file and
	-- reach spawnEffect through `emitCount`. So spawnEffect dutifully set
	-- `Enabled = true` on an emitter with a rate of zero, three times, and
	-- every fire projectile in the game has been a bare neon cube with no
	-- trail at all since the day these landed. A rate-based entry here is
	-- the exception, not the norm — state the rate.
	--
	-- The second change is the vocabulary. These were the last things in the
	-- red school still built on `BurstSmall`'s round blob texture, months
	-- after the impacts moved to the `FireFlame`/`FireEmber`/`FireSmoke`
	-- flipbook sheets (2026-08-08, -09) for exactly the reason those entries
	-- give: a hundred round dots is a hundred round dots. A fire spell
	-- should look like fire from the muzzle to the blast, not only where it
	-- lands.
	--
	-- Each entry pairs with a PROJECTILE_BODIES entry under the same key,
	-- which owns the shape, the trail ribbon and the light. Read them
	-- together — the sizes here are chosen against the body sizes there.

	-- Firebolt (T1) — a streaking bolt: thin stretched core, a flame sheath
	-- that is gone about a body-length behind it, sparks shedding wide.
	--
	-- The short sheath lifetime is the whole character of this one. Let the
	-- flame live as long as Fireball's and a Firebolt stops reading as fast
	-- and starts reading as a small fireball, which is the T2 slot's job.
	--
	-- `sound` plays once at launch (spawnEffect has no looping path, so it
	-- can't cover the whole 1.5 s flight — the wiki still lists a proper
	-- in-flight whoosh as a gap). It deliberately layers under the
	-- cast_red_t1 staff-tip whoosh that fires the same instant, so it's
	-- kept quiet rather than a second full-volume copy of the same asset.
	projectile_red_t1 = {
		emitters = {
			{
				template      = "FireFlame",
				colorSequence = VfxConfig.FIRE.flame,
				durationSec   = 1.5,           -- matches FIREBOLT_LIFETIME_SEC
				rate          = 55,
				lifetime      = NumberRange.new(0.14, 0.26),
				size          = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 1.10),
					NumberSequenceKeypoint.new(1.0, 0.15),
				}),
				-- Near zero, and that is deliberate for every sheath layer in
				-- this block: the shot's own travel is what spaces the
				-- particles into a trail. Give them real speed and the sheath
				-- blooms outward into a cloud the bolt sits inside instead of
				-- staying wrapped around it.
				speed         = NumberRange.new(0, 1),
				spreadAngle   = Vector2.new(10, 10),
			},
			-- Sparks. The one layer thrown wide, and what gives the bolt a
			-- silhouette once the sheath behind it has burned out.
			{
				template      = "FireEmber",
				colorSequence = VfxConfig.FIRE.ember,
				durationSec   = 1.5,
				rate          = 26,
				lifetime      = NumberRange.new(0.25, 0.50),
				size          = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.28),
					NumberSequenceKeypoint.new(1.0, 0.00),
				}),
				speed         = NumberRange.new(1, 4),
				spreadAngle   = Vector2.new(35, 35),
			},
		},
		sound            = { soundId = SFX.flightFirebolt, volume = 0.5, pitchRange = SFX_JITTER },
		totalDurationSec = 1.7,
		anchor           = "worldPosition",
	},

	-- Fireball (T2) — the orb. The only projectile in the roster that is
	-- meant to read as a burning *ball* rather than as a streak, which is
	-- what separates it from the T1 and T4 bolts either side of it: three
	-- layers instead of two, the flame growing after birth instead of
	-- shrinking, and a smoke tail no bolt gets.
	--
	-- Slightly louder/lower than T1 so it reads as the bigger shot.
	projectile_red_t2 = {
		emitters = {
			-- The body. Grows for the first half of its life so the orb looks
			-- like it is boiling outward rather than shedding, then collapses
			-- — the same birth-and-dissipate arc impact_damage_t2 uses.
			-- Rate is the tuning dial here, and it is far lower than it looks
			-- like it should be. Fireball travels at 55 studs/s, so rate 95
			-- drops a particle every 0.58 studs while each one is ~3 studs
			-- across: five-plus additive layers stacked at every point of the
			-- path, which blows out to flat white cotton rather than fire.
			-- Roughly one particle-width of spacing is what reads as flame —
			-- past that, more particles buy saturation, not density.
			{
				template      = "FireFlame",
				colorSequence = VfxConfig.FIRE.flame,
				durationSec   = 2.0,           -- matches FIREBALL_LIFETIME_SEC
				rate          = 40,
				lifetime      = NumberRange.new(0.30, 0.55),
				size          = NumberSequence.new({
					NumberSequenceKeypoint.new(0.00, 2.20),
					NumberSequenceKeypoint.new(0.45, 2.70),
					NumberSequenceKeypoint.new(1.00, 0.60),
				}),
				speed         = NumberRange.new(0, 2),
				spreadAngle   = Vector2.new(24, 24),
			},
			{
				template      = "FireEmber",
				colorSequence = VfxConfig.FIRE.ember,
				durationSec   = 2.0,
				rate          = 30,
				lifetime      = NumberRange.new(0.45, 0.90),
				size          = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.42),
					NumberSequenceKeypoint.new(1.0, 0.00),
				}),
				speed         = NumberRange.new(2, 7),
				spreadAngle   = Vector2.new(60, 60),
			},
			-- The tail. Kept thin and short-lived on purpose — Fireball is the
			-- workhorse of the red school and a generous smoke trail per cast
			-- would leave the arena permanently hazed, the same argument that
			-- caps the smoke on its impact burst.
			{
				template      = "FireSmoke",
				colorSequence = VfxConfig.FIRE.smoke,
				durationSec   = 2.0,
				rate          = 12,
				lifetime      = NumberRange.new(0.55, 0.95),
				size          = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 1.4),
					NumberSequenceKeypoint.new(1.0, 4.2),
				}),
				speed         = NumberRange.new(0, 2),
				spreadAngle   = Vector2.new(30, 30),
			},
		},
		sound            = { soundId = SFX.flightFireball, volume = 0.6 },
		-- Covers the smoke layer (up to 0.95 s) emitted on the last frame of
		-- a full 2.0 s flight. Cutting it to the flight time destroys the
		-- attachment mid-plume and the tail pops out of existence.
		totalDurationSec = 3.0,
		anchor           = "worldPosition",
	},

	-- Volley (T4) — three staggered bolts. Same two-layer bolt build as T1,
	-- a touch wider and longer-lived so a stream of them still resolves into
	-- three separate shots at spread.
	--
	-- Loudest/lowest of the three so a T4 volley reads as heavier per-shot.
	projectile_red_t4 = {
		emitters = {
			{
				template      = "FireFlame",
				colorSequence = VfxConfig.FIRE.flame,
				durationSec   = 3.0,
				rate          = 40,
				lifetime      = NumberRange.new(0.16, 0.30),
				size          = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 1.35),
					NumberSequenceKeypoint.new(1.0, 0.20),
				}),
				speed         = NumberRange.new(0, 1),
				spreadAngle   = Vector2.new(12, 12),
			},
			{
				template      = "FireEmber",
				colorSequence = VfxConfig.FIRE.ember,
				durationSec   = 3.0,
				rate          = 20,
				lifetime      = NumberRange.new(0.30, 0.60),
				size          = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.32),
					NumberSequenceKeypoint.new(1.0, 0.00),
				}),
				speed         = NumberRange.new(1, 5),
				spreadAngle   = Vector2.new(40, 40),
			},
		},
		sound            = { soundId = SFX.flightFirebolt, volume = 0.5, pitchRange = SFX_JITTER },
		totalDurationSec = 3.2,
		anchor           = "worldPosition",
	},

	-- Brain boss FireballVolley — the in-flight trail these shots never had.
	-- Until now the boss's only projectile cosmetic was the launch *sound*
	-- (projectile_boss_fireball, below), so a Brain volley was 20 orange
	-- cubes crossing the arena in silence.
	--
	-- Rates are roughly a third of the player Firebolt's for a shot four
	-- times its size, and that is the whole tuning constraint: this entry
	-- runs 20 times concurrently, ~0.15 s apart, against a player spell that
	-- runs once. Scale the sizes when it needs to read bigger, never the
	-- rates.
	projectile_boss_bolt = {
		emitters = {
			{
				template      = "FireFlame",
				colorSequence = VfxConfig.FIRE.flame,
				durationSec   = 3.0,
				rate          = 30,
				lifetime      = NumberRange.new(0.18, 0.32),
				size          = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 3.20),
					NumberSequenceKeypoint.new(1.0, 0.60),
				}),
				speed         = NumberRange.new(0, 2),
				spreadAngle   = Vector2.new(14, 14),
			},
			{
				template      = "FireEmber",
				colorSequence = VfxConfig.FIRE.ember,
				durationSec   = 3.0,
				rate          = 14,
				lifetime      = NumberRange.new(0.30, 0.55),
				size          = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.50),
					NumberSequenceKeypoint.new(1.0, 0.00),
				}),
				speed         = NumberRange.new(2, 6),
				spreadAngle   = Vector2.new(45, 45),
			},
		},
		-- Deliberately silent. `projectile_boss_fireball` already fires once
		-- per shot at the muzzle and its own comment explains why it is held
		-- so quiet — a second per-shot sound riding the trail would make one
		-- Brain attack 40 overlapping plays.
		totalDurationSec = 3.2,
		anchor           = "worldPosition",
	},

	-- Wizard boss FireballVolley — same bolt build, violet, and no flame
	-- layer at all. The shot freezes rather than burns, so dressing it in
	-- the fire flipbook would promise the wrong status; `FireEmber` is a
	-- plain round spark and takes a tint cleanly, which is exactly what this
	-- needs. Named for the boss, not the school, because it is neither red
	-- nor blue in the castable sense.
	projectile_boss_arcane_bolt = {
		emitters = {
			{
				template      = "FireEmber",
				colorSequence = ARCANE_GRADIENT,
				durationSec   = 4.0,
				rate          = 40,
				lifetime      = NumberRange.new(0.22, 0.45),
				size          = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.75),
					NumberSequenceKeypoint.new(1.0, 0.00),
				}),
				speed         = NumberRange.new(0, 3),
				spreadAngle   = Vector2.new(25, 25),
			},
		},
		totalDurationSec = 4.2,
		anchor           = "worldPosition",
	},

	-- Boss FireballVolley launch (Brain + Wizard), fired at the muzzle via
	-- deliveryParams.launchEffectId. Sound-only: the boss projectile has no
	-- trail authored yet.
	--
	-- The rolloff is the point of this entry, not the asset. Brain engages
	-- from up to 100 studs and the whole reason a launch cue exists is to be
	-- heard by someone in cover who cannot see the boss — at Roblox's
	-- default EmitterSize of 10 that sound arrives at roughly a tenth
	-- volume, i.e. inaudible, which is exactly what it did. EmitterSize is
	-- set past the engagement range so attenuation stays flat across the
	-- arena instead of falling off before it reaches the listener.
	--
	-- Volume is held down because a Brain volley is 30 shots: this plays 30
	-- times, ~0.15 s apart, and at full volume with a flat rolloff that is a
	-- wall of noise rather than a readable cue.
	projectile_boss_fireball = {
		sound = {
			soundId            = SFX.bossVolleyShot,
			volume             = 0.55,
			pitchRange         = SFX_JITTER,
			emitterSize        = ARENA_EMITTER_SIZE,
			rollOffMaxDistance = ARENA_ROLLOFF_MAX_DISTANCE,
		},
		totalDurationSec = 0.1,
		anchor           = "worldPosition",
	},

	-- A projectile dying with nothing else to announce it — stopped by a
	-- wall, or spent on expiry in mid-air.
	--
	-- This is an audio-readability requirement, not decoration: a player
	-- in cover with no line of sight to the boss needs to hear the volley
	-- stop landing to know when it is safe to break out. The impact burst
	-- only fires on a direct hit, so precisely the case where the listener
	-- cannot see the shot — it struck the wall they are hiding behind —
	-- was the silent one.
	--
	-- Deliberately quiet and short: it reads
	-- as a dull thud against cover rather than a hit on a body, and a
	-- 30-shot Brain volley plays it up to 30 times ~0.15 s apart.
	projectile_destroy = {
		sound = {
			soundId    = SFX.projectileDeath,
			volume     = 0.40,
			pitchRange = SFX_JITTER,
			-- Modest, unlike the launch cue: the wall a player is hiding
			-- behind is right next to them, so this mostly plays at close
			-- range anyway. The bump is for shots landing further off, so
			-- "the volley is still coming down over there" still registers.
			emitterSize        = 40,
			rollOffMaxDistance = 300,
		},
		totalDurationSec = 0.1,
		anchor           = "worldPosition",
	},

	-- Boss GroundSlam landing (Brain). Sound only; the ring is drawn by
	-- SkillVisuals.spawnShockwave, which plays this at the slam's centre on
	-- an anchor of its own, because the sound outlasts the ring.
	aoe_boss_groundslam = {
		sound = {
			soundId    = SFX.bossGroundSlam,
			volume     = 1.0,
			-- Same reasoning as the launch cue: it happens at the boss, and
			-- a slam you can't hear from across the arena tells you nothing.
			-- Only one plays per attack, so it can afford to be loud.
			emitterSize        = ARENA_EMITTER_SIZE,
			rollOffMaxDistance = ARENA_ROLLOFF_MAX_DISTANCE,
		},
		totalDurationSec = 0.1,
		anchor           = "worldPosition",
	},

	----------------------------------------------------------------------
	-- Block pops (Phase 5.7) — one per block colour, resolved by
	-- VfxConfig.resolveBlockPopId.
	----------------------------------------------------------------------
	block_pop_red   = blockPopEntry(C.red, SFX.collectCrackRed),
	block_pop_green = blockPopEntry(C.green, SFX.collectCrackGreen),
	block_pop_blue  = blockPopEntry(C.blue, SFX.collectCrackBlue),
	block_pop_wild  = blockPopEntry(WILDCARD_GOLD, SFX.collectCrackGold),
}

----------------------------------------------------------------------
-- Events with their own sound
----------------------------------------------------------------------
-- Until 2026-11-28 these events borrowed another effect whole (the boss
-- ward going up played the Stone Wall's rise, sound included). Each now
-- has its own entry: the borrowed look, kept, with the event's own sound.
-- Added after the literal because each one copies an entry out of it.
local EFFECTS = VfxConfig.EFFECTS :: { [string]: EffectSpec }

----------------------------------------------------------------------
-- Per-school entries (Vfx/Effects/*)
----------------------------------------------------------------------
-- An id defined in a school file replaces the inline one above. Applied
-- before the aliases and copies below, so those take the new look, and
-- again after them, so a school file can replace one of those ids too.
local effectContext: VfxTypes.EffectContext = {
	colors               = VfxConfig.COLORS,
	sfx                  = VfxConfig.SFX,
	fire                 = VfxConfig.FIRE,
	sfxJitter            = SFX_JITTER,
	quietCastVolumeScale = QUIET_CAST_VOLUME_SCALE,
	stoneDust            = STONE_DUST,
	castEntry            = castEntry,
	chargeMotesEntry     = chargeMotesEntry,
	stoneRiseEmitters    = stoneRiseEmitters,
}

local Effects = ReplicatedStorage.Shared.Vfx.Effects
local schoolEffects = {
	(require(Effects.Red) :: VfxTypes.SchoolEffects)(effectContext),
	(require(Effects.Green) :: VfxTypes.SchoolEffects)(effectContext),
	(require(Effects.Blue) :: VfxTypes.SchoolEffects)(effectContext),
}
-- Worked examples for the capture stage; not part of the live game.
if RunService:IsStudio() then
	table.insert(schoolEffects, (require(Effects.Probe) :: VfxTypes.SchoolEffects)(effectContext))
end

local function applySchoolEffects()
	for _, entries in schoolEffects do
		for id, spec in entries do
			EFFECTS[id] = spec
		end
	end
end

applySchoolEffects()

-- `totalDurationSec` is only passed where the new sound outlasts the
-- anchor a point effect gets by default (SkillVisuals keeps it 4 s).
local function withSound(base: EffectSpec, sound: SoundSpec, totalDurationSec: number?): EffectSpec
	local copy = table.clone(base)
	copy.sound = sound
	if totalDurationSec then
		copy.totalDurationSec = totalDurationSec
	end
	return copy
end

local function withoutSound(base: EffectSpec): EffectSpec
	local copy = table.clone(base)
	copy.sound = nil
	return copy
end

local function soundOnly(sound: SoundSpec, anchor: any): EffectSpec
	return { sound = sound, totalDurationSec = 0.1, anchor = anchor }
end

-- A boss sound: one per event, at the boss, heard across the arena.
local function arenaSound(soundId: string, volume: number): SoundSpec
	return {
		soundId            = soundId,
		volume             = volume,
		emitterSize        = ARENA_EMITTER_SIZE,
		rollOffMaxDistance = ARENA_ROLLOFF_MAX_DISTANCE,
	}
end

-- The scramble puzzle lands among the players, so it needs less reach
-- than the boss but more than a spell on your own body.
local SCRAMBLE_EMITTER_SIZE = 40
local SCRAMBLE_ROLLOFF_MAX_DISTANCE = 300

local function scrambleSound(soundId: string, volume: number, pitchRange: NumberRange?): SoundSpec
	return {
		soundId            = soundId,
		volume             = volume,
		pitchRange         = pitchRange,
		emitterSize        = SCRAMBLE_EMITTER_SIZE,
		rollOffMaxDistance = SCRAMBLE_ROLLOFF_MAX_DISTANCE,
	}
end

-- Boss.
EFFECTS.boss_ward_up        = withSound(EFFECTS.wall_rise_rumble, arenaSound(SFX.bossWardUp, 1.0))
EFFECTS.boss_ward_break     = withSound(EFFECTS.impact_wall, arenaSound(SFX.bossWardBreak, 1.0))
-- The rumble is 4 s long, the same as the default anchor; 4.5 lets it end.
EFFECTS.boss_entrance_start = withSound(EFFECTS.wall_rise_rumble, arenaSound(SFX.bossEntranceStart, 1.0), 4.5)
EFFECTS.boss_entrance_land  = soundOnly(arenaSound(SFX.bossEntranceLand, 1.0), "worldPosition")
EFFECTS.boss_eat            = withSound(EFFECTS.plain_heal, arenaSound(SFX.bossEat, 0.9))
-- The warning before a Ground Slam: the boss rising, hanging and dropping.
-- Played by the client's Telegraph pose layer, timed to end on the landing.
EFFECTS.boss_slam_rise      = soundOnly(arenaSound(SFX.bossSlamRise, 0.9), "caster")

-- The eye laser's one-shots, played by the client's EyeLaser pose layer.
EFFECTS.boss_laser_charge   = soundOnly(arenaSound(SFX.bossLaserCharge, 0.9), "caster")
EFFECTS.boss_laser_fire     = soundOnly(arenaSound(SFX.bossLaserFire, 1.0), "caster")
EFFECTS.boss_laser_end      = soundOnly(arenaSound(SFX.bossLaserEnd, 0.8), "caster")

-- Its death, in the client's Ceremony pose layer. The levels are those of the
-- mix the user chose by ear (2027-01-01): the burst on top, the rest under it.
EFFECTS.boss_death_groan    = soundOnly(arenaSound(SFX.bossDeathGroan, 0.35), "worldPosition")
EFFECTS.boss_death_strain   = soundOnly(arenaSound(SFX.bossDeathStrain, 0.45), "worldPosition")
EFFECTS.boss_death_burst    = soundOnly(arenaSound(SFX.bossDeathBurst, 1.0), "worldPosition")
EFFECTS.boss_death_cap      = soundOnly(arenaSound(SFX.bossDeathCap, 0.45), "worldPosition")
-- What is seen with them: borrowed looks, silent, so nothing muddies that mix.
EFFECTS.boss_death_hit        = withoutSound(EFFECTS.impact_wall)
EFFECTS.boss_death_leak_red   = withoutSound(EFFECTS.block_pop_red)
EFFECTS.boss_death_leak_green = withoutSound(EFFECTS.block_pop_green)
EFFECTS.boss_death_leak_blue  = withoutSound(EFFECTS.block_pop_blue)
EFFECTS.boss_death_debris     = withoutSound(EFFECTS.wall_break)
EFFECTS.boss_death_glow       = withoutSound(EFFECTS.plain_heal)

-- Scramble puzzle.
EFFECTS.scramble_land   = withSound(EFFECTS.impact_wall, scrambleSound(SFX.scrambleLand, 0.9))
EFFECTS.scramble_hatch  = withSound(EFFECTS.impact_wall, scrambleSound(SFX.scrambleHatch, 0.8, SFX_JITTER))
EFFECTS.scramble_tap    = withSound(EFFECTS.impact_buff, scrambleSound(SFX.scrambleTap, 0.7))
EFFECTS.scramble_defuse = withSound(EFFECTS.plain_heal, scrambleSound(SFX.scrambleDefuse, 0.9))

-- Arena teleporter.
EFFECTS.teleport_depart = withSound(EFFECTS.impact_shield, { soundId = SFX.teleportDepart, volume = 0.8 })
EFFECTS.teleport_arrive = withSound(EFFECTS.impact_buff, { soundId = SFX.teleportArrive, volume = 0.8 })

-- Sound-only cues played on a character by client code.
EFFECTS.dash = soundOnly({ soundId = SFX.dash, volume = 0.6 }, "caster")
EFFECTS.roll = soundOnly({ soundId = SFX.roll, volume = 0.6 }, "caster")
-- Once per popped letter, on the collector. Quiet: a fast speller has two
-- in the air at once.
EFFECTS.collect_stream = soundOnly({ soundId = SFX.collectStream, volume = 0.5 }, "caster")

applySchoolEffects()

----------------------------------------------------------------------
-- PROJECTILE_BODIES
----------------------------------------------------------------------
-- The solid of a drawn shot, keyed by the same `cosmeticEffectId` as its
-- EFFECTS entry above. CosmeticProjectile reads it; nothing else does. See
-- the ProjectileBodySpec type in VfxTypes for what each field
-- means and why this isn't a field on EffectSpec.
--
-- A cosmeticEffectId with no entry here still flies — it just flies as the
-- untouched axis-aligned neon cube every projectile in this game was until
-- 2026-08-10. That fallback is what keeps this optional for a future
-- non-fire projectile that wants particles and nothing else.
--
-- Two shapes across five entries, and the split is per the design call of
-- 2026-08-10: Fireball is the one shot that reads as a burning *ball*;
-- everything else — Firebolt, Volley and both bosses — is a comet head with
-- a streak behind it. `stretch` is what makes that difference, and it is
-- large (≈3×) on purpose. A bolt only reads as travelling if it is visibly
-- longer than it is wide at the speeds these move.
--
-- Declared as an annotated local and then assigned, rather than built
-- inline with a trailing `::` cast. The annotation gives Luau an expected
-- type while it reads the literal, which is what lets `shape = "bolt"`
-- narrow to the "orb" | "bolt" union; a cast applied afterwards is checking
-- an already-inferred plain `string` against that union and rejects it.
local PROJECTILE_BODIES: { [string]: ProjectileBodySpec } = {
	-- Firebolt. 0.5-stud gameplay size × 1.6 girth × 3.4 stretch ≈ a
	-- 0.8 × 2.7 stud sliver.
	projectile_red_t1 = {
		shape     = "bolt",
		stretch   = 3.4,
		girth     = 1.6,
		coreColor = FIRE_CORE_COLOR,
		trail = {
			widthStuds   = 0.85,
			lifetimeSec  = 0.22,
			color        = FIRE_TRAIL_GRADIENT,
			transparency = TRAIL_FADE,
		},
	},

	-- Fireball. The only body with a light, and it can afford one precisely
	-- because it is the only projectile spell that arrives one at a time —
	-- see the note on ProjectileBodySpec.light.
	projectile_red_t2 = {
		shape     = "orb",
		girth     = 1.35,
		coreColor = FIRE_CORE_COLOR,
		trail = {
			widthStuds   = 1.90,
			lifetimeSec  = 0.34,
			color        = FIRE_TRAIL_GRADIENT,
			transparency = TRAIL_FADE,
		},
		light = { color = VfxConfig.FIRE.light, brightness = 3.0, rangeStuds = 16 },
	},

	-- The duel Frost Nip shot: an ice needle with a short, solid dart of a
	-- wake that narrows to a point. The dart is its hard edge (the head can
	-- only be a sphere). No flame, no light.
	projectile_blue_t2 = {
		shape     = "bolt",
		stretch   = 7.5,
		girth     = 1.5,
		-- Deep, because Neon lifts it to a bright mid-blue.
		coreColor = Color3.fromRGB(10, 70, 210),
		trail = {
			widthStuds   = 1.9,
			lifetimeSec  = 0.07,
			color        = ColorSequence.new({
				ColorSequenceKeypoint.new(0.0, Color3.fromRGB(30, 112, 255)),
				ColorSequenceKeypoint.new(0.6, Color3.fromRGB(30, 112, 255)),
				ColorSequenceKeypoint.new(1.0, Color3.fromRGB(190, 232, 255)),
			}),
			transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0.0, 0.0),
				NumberSequenceKeypoint.new(0.8, 0.0),
				NumberSequenceKeypoint.new(1.0, 1.0),
			}),
		},
	},

	-- Volley. A hair fatter and longer-lived than Firebolt so three of them
	-- at 12° spread still resolve as three shots rather than one smear.
	projectile_red_t4 = {
		shape     = "bolt",
		stretch   = 3.0,
		girth     = 1.50,
		coreColor = FIRE_CORE_COLOR,
		trail = {
			widthStuds   = 0.95,
			lifetimeSec  = 0.26,
			color        = FIRE_TRAIL_GRADIENT,
			transparency = TRAIL_FADE,
		},
	},

	-- Brain boss. Girth barely above 1 because the gameplay size is already
	-- 2 studs — the multipliers the player bolts use would put a 3-stud-wide
	-- slab on screen 20 times over.
	projectile_boss_bolt = {
		shape     = "bolt",
		stretch   = 2.8,
		girth     = 1.15,
		coreColor = FIRE_CORE_COLOR,
		trail = {
			widthStuds   = 2.40,
			lifetimeSec  = 0.30,
			color        = FIRE_TRAIL_GRADIENT,
			transparency = TRAIL_FADE,
		},
	},

	-- Wizard boss.
	projectile_boss_arcane_bolt = {
		shape     = "bolt",
		stretch   = 3.2,
		girth     = 1.40,
		coreColor = ARCANE_CORE_COLOR,
		trail = {
			widthStuds   = 1.10,
			lifetimeSec  = 0.28,
			color        = ARCANE_GRADIENT,
			transparency = TRAIL_FADE,
		},
	},
}

VfxConfig.PROJECTILE_BODIES = PROJECTILE_BODIES

-- ScreenImpact's camera shake: how the vertical axis differs from the
-- horizontal one, so the motion is a wobble and not a diagonal line.
VfxConfig.SCREEN_SHAKE = {
	verticalHzRatio = 1.7,
	verticalAmplitudeRatio = 0.6,
}

VfxConfig.PERF = {
	maxBlockPops     = 16,
	-- Solid pieces alive at once across all effects (Vfx/SolidBurst). Past
	-- it new pieces are dropped, not queued.
	maxSolidPieces   = 120,
	allowLights      = true,
	-- Multiplier on every burst's emitCount when the player has chosen
	-- Reduced effects (Settings). Lights and screen impact are skipped
	-- outright; particles are thinned, not removed, so a cast still lands.
	reducedVfxEmitScale = 0.5,
}

function VfxConfig.resolveCastId(color: string, tier: number): string
	return "cast_" .. color .. "_t" .. tier
end

-- Block pop burst for a block's `Block.Color` attribute.
--
-- The wildcard's colour is stored as Wildcard.COLOR rather than one of the
-- three spell colours, and its entry is keyed "wild" instead, so unknown
-- and wildcard both land somewhere real. Falling back to the red pop for
-- an unrecognised colour is deliberate: a missing burst reads as "the tap
-- didn't register", which is a worse lie than a wrong hue.
function VfxConfig.resolveBlockPopId(color: string?): string
	local id = "block_pop_" .. tostring(color)
	if VfxConfig.EFFECTS[id] then return id end
	if color ~= nil and not Colors.isSpellColor(color) then
		return "block_pop_wild"
	end
	return "block_pop_red"
end

-- The sustained mote halo for a charge of `color`.
--
-- A resolver rather than a direct index for the same reason resolveCastId
-- is one: the caller has a colour string off the wire (a character
-- attribute, in this case) and should not be building effect ids by
-- concatenation at three different call sites. Falls back to red so an
-- unrecognised colour draws *something* — a silently haloless orb would
-- read as the charge having failed.
function VfxConfig.resolveChargeMotesId(color: string?): string
	local id = "charge_motes_" .. tostring(color)
	if VfxConfig.EFFECTS[id] then return id end
	return "charge_motes_red"
end

-- Impact effects are keyed by effect kind, optionally refined by tier.
-- A tiered entry ("impact_damage_t3") wins when one is authored for the
-- casting tier; otherwise the shared per-kind entry is used.
--
-- Opt-in by design: most kinds read fine at every tier and only need one
-- entry, so authoring a tiered variant is how you say "this tier should
-- land differently" — currently just Inferno's T3 eruption. Callers that
-- have no tier in hand can keep omitting the argument.
function VfxConfig.resolveImpactId(effectKind: string, tier: number?): string
	local base = "impact_" .. effectKind
	if tier then
		local tiered = base .. "_t" .. tier
		if VfxConfig.EFFECTS[tiered] then return tiered end
	end
	return base
end

return VfxConfig
