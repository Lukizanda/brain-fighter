--!strict
----------------------------------------------------------------------
-- Effects/Blue
----------------------------------------------------------------------
-- Blue school, ice and glass: Frost Nip, Shield, Stasis.
-- An entry here replaces the inline VfxConfig.EFFECTS entry of the same
-- id. Move an entry here when you rework it. This file cannot require
-- VfxConfig; take what you need from `context` (VfxTypes.EffectContext).
--
-- Three breaks that must not look alike: a shield bursts outward as thin
-- panes, ice drops as thick chunks, melting ice slumps and steams.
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
local STASIS_BODY = { ABYSS, DEEP, DEEP }

-- A blade with some thickness, so it reads as a crystal from any side.
local CRYSTAL = Vector3.new(0.45, 1, 0.55)
-- A thin triangle of glass.
local PANE = Vector3.new(0.07, 1, 0.8)

return function(context: VfxTypes.EffectContext): { [string]: VfxTypes.EffectSpec }
	local C = context.colors
	local SFX = context.sfx

	local function sparks(count: number): VfxTypes.EmitterSpec
		return {
			template    = "ImpactBurst",
			color       = C.blue,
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

	-- Thick chunks falling off a rig as its ice gives out.
	local function chunkDrop(count: number, size: NumberRange, scatter: number, height: number): VfxTypes.SolidSpec
		return {
			motion = "burst",
			shape = "chunk",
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

	return {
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

		-- Stasis (blue T3, found by resolveImpactId): a dark casing closes
		-- over the target and a frost ring opens on the floor.
		impact_freeze_t3 = {
			solids = {
				{
					motion = "ring",
					radius = 6.5,
					colors = { DEEP, PALE },
					lifetime = NumberRange.new(1.6, 1.6),
					startFraction = 0.6,
					growSec = 0.12,
					strokeStuds = 0.8,
					fillTransparency = 0.45,
				},
				{
					motion = "crown",
					shape = "shard",
					count = 7,
					size = NumberRange.new(7, 8.2),
					proportions = Vector3.new(0.3, 1, 0.42),
					colors = STASIS_BODY,
					transparency = NumberSequence.new(0.15),
					lifetime = NumberRange.new(1.3, 1.35),
					onGround = true,
					radius = 2.6,
					tiltDeg = -16,
					twistDeg = 20,
					-- Fully closed at 0.30 s, with the Stasis sound's thunk.
					popSec = 0.3,
					shrinkSec = 0.18,
				},
				{
					motion = "crown",
					shape = "shard",
					count = 6,
					size = NumberRange.new(2.6, 3.4),
					proportions = CRYSTAL,
					colors = { MID, PALE },
					lifetime = NumberRange.new(1.3, 1.35),
					onGround = true,
					radius = 2.8,
					tiltDeg = 42,
					twistDeg = 20,
					popSec = 0.2,
					shrinkSec = 0.18,
				},
				{
					motion = "crown",
					shape = "shard",
					count = 4,
					size = NumberRange.new(2.2, 2.8),
					proportions = CRYSTAL,
					colors = ICE_EDGE,
					lifetime = NumberRange.new(1.15, 1.2),
					offset = Vector3.new(0, 2.6, 0),
					delaySec = 0.18,
					radius = 0.8,
					tiltDeg = 30,
					popSec = 0.12,
					shrinkSec = 0.18,
				},
			},
			emitters = { sparks(14) },
			sound = { soundId = SFX.freezeHit, volume = 0.85 },
			totalDurationSec = 0.7,
			anchor = "targetHumanoidRootPart",
		},

		-- A freeze or a chill running out (no melt). Silent until the dry
		-- shatter sound exists.
		status_freeze_end = {
			solids = { chunkDrop(12, NumberRange.new(1.1, 2), 1.8, 0) },
			totalDurationSec = 0.7,
			anchor = "targetHumanoidRootPart",
		},
		status_chill_end = {
			solids = { chunkDrop(6, NumberRange.new(0.7, 1.2), 1.1, -1.4) },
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
