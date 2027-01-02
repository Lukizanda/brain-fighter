--!strict
----------------------------------------------------------------------
-- Effects/Blue
----------------------------------------------------------------------
-- Blue school, ice and glass: Shield, Frost Nip, Blizzard.
-- An entry here replaces the inline VfxConfig.EFFECTS entry of the same
-- id. Move an entry here when you rework it. This file cannot require
-- VfxConfig; take what you need from `context` (VfxTypes.EffectContext).
--
-- Three breaks that must not look alike: a shield bursts outward as thin
-- panes, ice drops as lumps of crystal, melting ice slumps and steams.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VfxTypes = require(ReplicatedStorage.Shared.Vfx.VfxTypes)

-- Deep and mid carry the shape on the cream wall; pale and frost carry it
-- on the dark one.
local DEEP = Color3.fromRGB(18, 62, 178)
local MID = Color3.fromRGB(36, 124, 255)
local PALE = Color3.fromRGB(140, 214, 255)
local FROST = Color3.fromRGB(232, 248, 255)
local ABYSS = Color3.fromRGB(12, 36, 112)

local ICE_BODY = { DEEP, MID, MID }
local ICE_EDGE = { PALE, FROST }
local CASING_BODY = { ABYSS, DEEP, DEEP }

-- A blade with some thickness, so it reads as a crystal from any side.
local CRYSTAL = Vector3.new(0.45, 1, 0.55)
-- A thin triangle of glass.
local PANE = Vector3.new(0.07, 1, 0.8)

return function(context: VfxTypes.EffectContext): { [string]: VfxTypes.EffectSpec }
	local C = context.colors
	local SFX = context.sfx
	local BLUE = C.blue

	local function sparks(count: number): VfxTypes.EmitterSpec
		return {
			template    = "ImpactBurst",
			color       = BLUE,
			emitCount   = count,
			lifetime    = NumberRange.new(0.25, 0.45),
			size        = NumberSequence.new({
				NumberSequenceKeypoint.new(0.0, 0.4),
				NumberSequenceKeypoint.new(1.0, 0.0),
			}),
			speed       = NumberRange.new(10, 18),
			spreadAngle = Vector2.new(180, 180),
		}
	end

	-- Glass panes flung out of the shell. `count` of body panes plus a few
	-- deep ones that give the burst an edge.
	local function paneBurst(
		count: number,
		size: NumberRange,
		speed: NumberRange,
		scatter: number
	): { VfxTypes.SolidSpec }
		local function layer(layerCount: number, colors: { Color3 }, transparency: number): VfxTypes.SolidSpec
			return {
				motion = "burst",
				shape = "shard",
				count = layerCount,
				size = size,
				proportions = PANE,
				colors = colors,
				transparency = NumberSequence.new(transparency),
				lifetime = NumberRange.new(0.45, 0.65),
				radius = scatter,
				speed = speed,
				spreadDeg = 180,
				gravity = 8,
				spinDegPerSec = 240,
				shrinkSec = 0.2,
			}
		end
		return {
			layer(count, { PALE, FROST, PALE }, 0.3),
			layer(math.ceil(count / 2), { MID, DEEP }, 0.15),
		}
	end

	-- Lumps of crystal falling off a rig as its ice gives out.
	local function iceDrop(count: number, size: NumberRange, scatter: number, height: number): VfxTypes.SolidSpec
		return {
			motion = "burst",
			shape = "crystal",
			count = count,
			size = size,
			colors = { MID, MID, DEEP, PALE },
			lifetime = NumberRange.new(0.5, 0.65),
			offset = Vector3.new(0, height, 0),
			radius = scatter,
			speed = NumberRange.new(3, 8),
			spreadDeg = 100,
			gravity = 34,
			spinDegPerSec = 160,
			shrinkSec = 0.15,
		}
	end

	-- A low ring of glass thrown out round the caster: panes that snap from
	-- near the body to `radius`, leaning flat.
	local function paneWave(count: number, radius: number, delaySec: number, size: NumberRange): VfxTypes.SolidSpec
		return {
			motion = "crown",
			shape = "shard",
			count = count,
			size = size,
			proportions = PANE,
			colors = { MID, PALE, MID },
			transparency = NumberSequence.new(0.2),
			lifetime = NumberRange.new(0.34, 0.4),
			onGround = true,
			delaySec = delaySec,
			radius = radius,
			tiltDeg = 68,
			twistDeg = 20,
			popSec = 0.2,
			shrinkSec = 0.18,
		}
	end

	-- The frost trailing the duel ice shot: `rate` small sparks a second.
	local function shotFrost(rate: number, size: number, lifetime: NumberRange, color: Color3): VfxTypes.EmitterSpec
		return {
			template = "ImpactBurst",
			colorSequence = ColorSequence.new(color),
			-- Longer than any duel shot's flight; a retired shot switches it off.
			durationSec = 3,
			rate = rate,
			lifetime = lifetime,
			size = NumberSequence.new({
				NumberSequenceKeypoint.new(0.0, size),
				NumberSequenceKeypoint.new(1.0, 0.0),
			}),
			speed = NumberRange.new(2, 5),
			spreadAngle = Vector2.new(180, 180),
			rotation = NumberRange.new(-180, 180),
		}
	end

	-- Blizzard's cast: a ring of ice snaps round the caster, kept low and wide
	-- so it never covers their view. Sound and volume are the shared cast's.
	local blizzardCast = context.castEntry(BLUE, 3, SFX.castBlizzard, context.quietCastVolumeScale)
	blizzardCast.emitters = { sparks(16) }
	blizzardCast.solids = {
		{
			motion = "ring",
			radius = 6,
			colors = { DEEP, PALE },
			lifetime = NumberRange.new(0.55, 0.55),
			startFraction = 0.4,
			growSec = 0.15,
			fadeSec = 0.25,
			strokeStuds = 0.8,
			fillTransparency = 0.7,
			offset = Vector3.new(0, 0.2, 0),
		} :: VfxTypes.SolidSpec,
		{
			motion = "crown",
			shape = "crystal",
			count = 10,
			disorder = 0.5,
			size = NumberRange.new(2.6, 3.2),
			colors = ICE_BODY,
			lifetime = NumberRange.new(0.52, 0.58),
			onGround = true,
			radius = 4.6,
			tiltDeg = 32,
			twistDeg = 180,
			popSec = 0.1,
			shrinkSec = 0.16,
		},
		{
			motion = "crown",
			shape = "crystal",
			count = 6,
			disorder = 0.5,
			size = NumberRange.new(1.4, 1.9),
			colors = ICE_EDGE,
			lifetime = NumberRange.new(0.48, 0.54),
			onGround = true,
			radius = 3.6,
			tiltDeg = 20,
			twistDeg = 180,
			popSec = 0.1,
			shrinkSec = 0.16,
		},
	}

	return {
		cast_blue_t3 = blizzardCast,

		-- The duel Frost Nip shot in flight. Its solid is
		-- VfxConfig.PROJECTILE_BODIES under the same id; on a hit it uses
		-- impact_chill.
		projectile_blue_t2 = {
			emitters = {
				shotFrost(34, 0.8, NumberRange.new(0.2, 0.35), MID),
				shotFrost(18, 0.55, NumberRange.new(0.3, 0.5), PALE),
			},
			sound = { soundId = SFX.flightFrostNip, volume = 0.4, pitchRange = context.sfxJitter },
			totalDurationSec = 3.5,
			anchor = "worldPosition",
		},

		-- Shield's duel shockwave, played at the caster: a floor ring that
		-- reaches 15 studs, as far as the push does, in 0.3 s, and glass thrown out low with it.
		shield_shockwave = {
			solids = {
				{
					motion = "ring",
					radius = 15,
					colors = { MID, PALE },
					lifetime = NumberRange.new(0.6, 0.6),
					startFraction = 0.12,
					growSec = 0.3,
					fadeSec = 0.3,
					strokeStuds = 1.8,
					fillTransparency = 0.86,
					-- Clear of the gym's painted floor.
					offset = Vector3.new(0, 0.2, 0),
				},
				{
					motion = "ring",
					radius = 13.9,
					colors = { DEEP },
					lifetime = NumberRange.new(0.5, 0.5),
					startFraction = 0.12,
					growSec = 0.3,
					fadeSec = 0.3,
					strokeStuds = 0.5,
					offset = Vector3.new(0, 0.25, 0),
				},
				-- A short flash at the caster, where the push starts.
				{
					motion = "ring",
					radius = 5,
					colors = { FROST, PALE },
					lifetime = NumberRange.new(0.3, 0.3),
					startFraction = 0.5,
					growSec = 0.1,
					fadeSec = 0.25,
					strokeStuds = 1.2,
					fillTransparency = 0.4,
					offset = Vector3.new(0, 0.3, 0),
				},
				paneWave(10, 5, 0, NumberRange.new(2, 2.4)),
				paneWave(8, 11, 0.07, NumberRange.new(1.6, 2)),
			},
			emitters = { sparks(16) },
			sound = { soundId = SFX.shieldShockwave, volume = 0.9 },
			totalDurationSec = 0.7,
			anchor = "targetHumanoidRootPart",
		},

		-- Frost Nip on a boss or NPC (they freeze): shards snap round the
		-- target, hold, then break off.
		impact_freeze = {
			solids = {
				{
					motion = "crown",
					shape = "shard",
					count = 7,
					size = NumberRange.new(3, 3.8),
					proportions = CRYSTAL,
					colors = ICE_BODY,
					lifetime = NumberRange.new(0.75, 0.8),
					offset = Vector3.new(0, -0.8, 0),
					radius = 1.2,
					tiltDeg = 55,
					twistDeg = 30,
					popSec = 0.09,
					shrinkSec = 0.12,
				},
				{
					motion = "crown",
					shape = "shard",
					count = 5,
					size = NumberRange.new(2, 2.6),
					proportions = CRYSTAL,
					colors = ICE_EDGE,
					lifetime = NumberRange.new(0.7, 0.75),
					offset = Vector3.new(0, 0.6, 0),
					radius = 1.1,
					tiltDeg = 30,
					twistDeg = 30,
					popSec = 0.09,
					shrinkSec = 0.12,
				},
				{
					motion = "burst",
					shape = "shard",
					count = 6,
					size = NumberRange.new(1, 1.6),
					proportions = CRYSTAL,
					colors = { MID, PALE },
					lifetime = NumberRange.new(0.4, 0.5),
					delaySec = 0.68,
					radius = 2,
					speed = NumberRange.new(6, 12),
					gravity = 30,
					spinDegPerSec = 200,
					shrinkSec = 0.15,
				},
			},
			emitters = { sparks(10) },
			sound = { soundId = SFX.freezeHit, volume = 0.85 },
			totalDurationSec = 0.7,
			anchor = "targetHumanoidRootPart",
		},

		-- Frost Nip on a duelist (a slow): a smaller, lower ring of frost.
		-- Its sound is the freeze hit, higher and quieter.
		impact_chill = {
			solids = {
				{
					motion = "crown",
					shape = "shard",
					count = 5,
					size = NumberRange.new(2, 2.6),
					proportions = CRYSTAL,
					colors = { MID, MID, PALE },
					lifetime = NumberRange.new(0.6, 0.65),
					offset = Vector3.new(0, -1.6, 0),
					radius = 1.2,
					tiltDeg = 55,
					twistDeg = 30,
					popSec = 0.09,
					shrinkSec = 0.15,
				},
				{
					motion = "crown",
					shape = "shard",
					count = 3,
					size = NumberRange.new(1.2, 1.6),
					proportions = CRYSTAL,
					colors = ICE_EDGE,
					lifetime = NumberRange.new(0.55, 0.6),
					offset = Vector3.new(0, -0.6, 0),
					radius = 1.1,
					tiltDeg = 40,
					popSec = 0.09,
					shrinkSec = 0.15,
				},
			},
			emitters = { sparks(6) },
			sound = { soundId = SFX.freezeHit, volume = 0.55, pitchRange = NumberRange.new(1.3, 1.36) },
			totalDurationSec = 0.6,
			anchor = "targetHumanoidRootPart",
		},

		-- Blizzard freezing a boss (blue T3, found by resolveImpactId): a tall dark
		-- casing closes over it, a frost ring races out and an outer crown of
		-- crystals stands up round the whole.
		impact_freeze_t3 = {
			solids = {
				{
					motion = "ring",
					radius = 17,
					colors = { MID, PALE },
					lifetime = NumberRange.new(0.8, 0.8),
					startFraction = 0.15,
					growSec = 0.25,
					fadeSec = 0.45,
					strokeStuds = 1.3,
					fillTransparency = 0.82,
					-- Clear of the gym's painted floor and the ring under it.
					offset = Vector3.new(0, 0.25, 0),
				} :: VfxTypes.SolidSpec,
				{
					motion = "ring",
					radius = 10.5,
					colors = { DEEP, PALE },
					lifetime = NumberRange.new(1.6, 1.6),
					startFraction = 0.6,
					growSec = 0.12,
					strokeStuds = 0.9,
					fillTransparency = 0.45,
					offset = Vector3.new(0, 0.2, 0),
				},
				{
					motion = "crown",
					shape = "shard",
					count = 11,
					size = NumberRange.new(13, 15.5),
					proportions = Vector3.new(0.28, 1, 0.42),
					colors = CASING_BODY,
					transparency = NumberSequence.new(0.25),
					clearsCamera = true,
					lifetime = NumberRange.new(1.3, 1.35),
					onGround = true,
					-- Outside the Brain, which is about 10 studs wide.
					radius = 7,
					tiltDeg = -13,
					twistDeg = 20,
					-- Fully closed at 0.30 s, with the sound's thunk.
					popSec = 0.3,
					shrinkSec = 0.18,
				},
				-- The outer crown.
				{
					motion = "crown",
					shape = "shard",
					count = 10,
					size = NumberRange.new(6, 9),
					clearsCamera = true,
					proportions = Vector3.new(0.24, 1, 0.32),
					colors = { DEEP, MID, PALE },
					lifetime = NumberRange.new(1.2, 1.3),
					onGround = true,
					delaySec = 0.06,
					radius = 10,
					tiltDeg = 24,
					twistDeg = 20,
					popSec = 0.18,
					shrinkSec = 0.22,
				},
				{
					motion = "crown",
					shape = "shard",
					count = 8,
					size = NumberRange.new(3.4, 4.4),
					proportions = CRYSTAL,
					colors = { MID, PALE },
					lifetime = NumberRange.new(1.3, 1.35),
					onGround = true,
					radius = 8,
					tiltDeg = 42,
					twistDeg = 20,
					popSec = 0.2,
					shrinkSec = 0.18,
				},
				{
					motion = "crown",
					shape = "shard",
					count = 5,
					size = NumberRange.new(3, 4),
					proportions = CRYSTAL,
					colors = ICE_EDGE,
					lifetime = NumberRange.new(1.15, 1.2),
					offset = Vector3.new(0, 7, 0),
					delaySec = 0.18,
					radius = 2.5,
					tiltDeg = 30,
					popSec = 0.12,
					shrinkSec = 0.18,
				},
			},
			emitters = { sparks(24) },
			-- The thunk in the file is at 0.30 s, as the casing closes.
			sound = { soundId = SFX.iceCasing, volume = 0.9 },
			totalDurationSec = 0.7,
			anchor = "targetHumanoidRootPart",
		},

		-- A Blizzard landing: a cold rush at the spot, for whoever cannot see the
		-- caster. The ring is StormVfx's.
		storm_land = {
			-- Builds up over the 0.6 s the ring takes to fill; never pitch it.
			sound = { soundId = SFX.stormLand, volume = 0.45 },
			totalDurationSec = 0.6,
			anchor = "worldPosition",
		} :: VfxTypes.EffectSpec,
		-- It starts to hurt: ice bursts up, a cold flash, and the wind hits. The
		-- crown on the edge is StormVfx's.
		storm_arm = {
			solids = {
				{
					motion = "burst",
					shape = "crystal",
					count = 13,
					size = NumberRange.new(1.4, 2.6),
					colors = { MID, DEEP, PALE },
					lifetime = NumberRange.new(0.5, 0.7),
					offset = Vector3.new(0, 1, 0),
					radius = 5,
					speed = NumberRange.new(16, 26),
					spreadDeg = 60,
					gravity = 55,
					spinDegPerSec = 240,
					shrinkSec = 0.2,
				} :: VfxTypes.SolidSpec,
				{
					motion = "burst",
					shape = "snowflake",
					count = 10,
					size = NumberRange.new(1, 1.8),
					colors = { PALE, FROST },
					lifetime = NumberRange.new(0.4, 0.6),
					offset = Vector3.new(0, 1, 0),
					radius = 4,
					speed = NumberRange.new(20, 30),
					spreadDeg = 80,
					gravity = 45,
					spinDegPerSec = 180,
					shrinkSec = 0.2,
				},
			},
			light = { color = PALE, brightness = 5, durationSec = 0.35 },
			sound = { soundId = SFX.stormArm, volume = 0.95 },
			totalDurationSec = 0.6,
			anchor = "worldPosition",
		} :: VfxTypes.EffectSpec,
		-- It is over, or cut short: the last ice bursts outward from the funnel
		-- and the edge, the cloud shrinks away and the wind drops. StormVfx
		-- plays the loop until then.
		storm_end = {
			solids = {
				{
					motion = "burst",
					shape = "crystal",
					count = 12,
					size = NumberRange.new(1.4, 2.4),
					colors = { MID, PALE, DEEP },
					lifetime = NumberRange.new(0.5, 0.7),
					offset = Vector3.new(0, 11, 0),
					radius = 5,
					speed = NumberRange.new(18, 28),
					spreadDeg = 110,
					gravity = 35,
					spinDegPerSec = 240,
					shrinkSec = 0.25,
				} :: VfxTypes.SolidSpec,
				-- The cloud comes apart as snow.
				{
					motion = "burst",
					shape = "snowflake",
					count = 18,
					size = NumberRange.new(1.2, 2.4),
					colors = { PALE, FROST },
					lifetime = NumberRange.new(0.7, 1),
					offset = Vector3.new(0, 16, 0),
					radius = 7,
					speed = NumberRange.new(6, 14),
					spreadDeg = 110,
					gravity = 12,
					spinDegPerSec = 200,
					shrinkSec = 0.4,
				},
				{
					motion = "burst",
					shape = "crystal",
					count = 9,
					size = NumberRange.new(1, 1.8),
					colors = { MID, PALE },
					lifetime = NumberRange.new(0.4, 0.55),
					offset = Vector3.new(0, 1.5, 0),
					radius = 1.5,
					speed = NumberRange.new(24, 34),
					spreadDeg = 85,
					gravity = 50,
					spinDegPerSec = 200,
					shrinkSec = 0.2,
				},
			},
			sound = { soundId = SFX.stormEnd, volume = 0.4 },
			totalDurationSec = 0.8,
			anchor = "worldPosition",
		} :: VfxTypes.EffectSpec,

		-- A freeze or a chill running out (no melt). The chill's shatter is
		-- the freeze's, quieter and higher.
		status_freeze_end = {
			solids = { iceDrop(12, NumberRange.new(1.1, 2), 1.8, 0) },
			sound = { soundId = SFX.iceShatter, volume = 0.8 },
			totalDurationSec = 0.7,
			anchor = "targetHumanoidRootPart",
		},
		status_chill_end = {
			solids = { iceDrop(6, NumberRange.new(0.7, 1.2), 1.1, -1.4) },
			sound = { soundId = SFX.iceShatter, volume = 0.45, pitchRange = NumberRange.new(1.17, 1.23) },
			totalDurationSec = 0.7,
			anchor = "targetHumanoidRootPart",
		},

		-- The shell going up: panes snap into place round the body. Also the
		-- look copied by teleport_depart.
		impact_shield = {
			solids = {
				{
					motion = "crown",
					shape = "shard",
					count = 7,
					size = NumberRange.new(2.6, 3.2),
					proportions = PANE,
					colors = { MID, PALE },
					transparency = NumberSequence.new(0.2),
					lifetime = NumberRange.new(0.5, 0.55),
					offset = Vector3.new(0, -2, 0),
					radius = 3.8,
					tiltDeg = -12,
					popSec = 0.1,
					shrinkSec = 0.2,
				},
				{
					motion = "crown",
					shape = "shard",
					count = 5,
					size = NumberRange.new(2, 2.4),
					proportions = PANE,
					colors = ICE_EDGE,
					transparency = NumberSequence.new(0.3),
					lifetime = NumberRange.new(0.45, 0.5),
					offset = Vector3.new(0, 1.2, 0),
					radius = 3.2,
					tiltDeg = -35,
					popSec = 0.1,
					shrinkSec = 0.2,
				},
			},
			emitters = { sparks(8) },
			sound = { soundId = SFX.shieldForm, volume = 0.7 },
			totalDurationSec = 0.6,
			anchor = "targetHumanoidRootPart",
		},

		-- A shot dying on the shell, at the contact point.
		shield_block = {
			solids = paneBurst(6, NumberRange.new(1.3, 2), NumberRange.new(9, 15), 0.6),
			emitters = { sparks(10) },
			sound = { soundId = SFX.shieldBlock, volume = 0.9, pitchRange = context.sfxJitter },
			totalDurationSec = 0.45,
			anchor = "worldPosition",
		},

		-- The shell failing: the whole bubble leaves as thin panes.
		shield_break = {
			solids = paneBurst(12, NumberRange.new(2.4, 3.6), NumberRange.new(14, 24), 3.6),
			emitters = { sparks(20) },
			sound = { soundId = SFX.shieldBreak, volume = 1.0 },
			totalDurationSec = 1.0,
			anchor = "targetHumanoidRootPart",
		},
	}
end
