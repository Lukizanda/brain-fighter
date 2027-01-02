--!strict

----------------------------------------------------------------------
-- spawnEffect — shared runtime for VfxConfig.EFFECTS entries.
----------------------------------------------------------------------
-- Single implementation used by both VfxController (cast/impact bursts
-- on a staff tip / target HRP) and SkillDelivery (cosmetic layer on
-- projectile/AoE physical Parts). Anchoring is the caller's choice —
-- this function only needs a BasePart or Attachment to parent under.
--
-- Templates live in ReplicatedStorage.VfxTemplates as ParticleEmitter
-- instances (Studio-side). Missing templates are logged once per call
-- and skipped — the system gracefully degrades when a template was
-- never authored for a given EffectSpec.
--
-- CLIENT ONLY. Calling this on the server is refused outright — see the
-- guard below for why, and use VfxBroadcast instead.
----------------------------------------------------------------------

local Debris            = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")

local Logger    = require(ReplicatedStorage.Shared.Core.Logger)
local Settings  = require(ReplicatedStorage.Shared.Settings)
local SolidBurst = require(ReplicatedStorage.Shared.Vfx.SolidBurst)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)

local log = Logger.new("spawnEffect")

local VfxTemplates: Instance? = ReplicatedStorage:WaitForChild("VfxTemplates", 10)

-- A SoundSpec whose id is still the authoring placeholder. VfxConfig ships
-- these for effects whose SFX hasn't been sourced yet; playing one would
-- spam "Unable to load sound" every cast.
local UNSET_SOUND_IDS: { [string]: true } = {
	["rbxassetid://0"] = true,
	[""] = true,
}

-- Ceiling on how long a spell Sound may sit in the world waiting for
-- Ended. Ended never fires for an id that fails to load, so without this
-- a bad asset leaks one Instance per cast.
local SOUND_MAX_LIFETIME_SEC = 10

local DEFAULT_SOUND_VOLUME = 0.8

-- Reach of a burst's PointLight. Not per-effect: every effect that flashes
-- wants to light roughly the room it went off in, and a per-entry knob
-- would be one more number to get wrong for no visible gain. Brightness is
-- the dial that varies.
local LIGHT_RANGE_STUDS = 30

-- Sounds are parented to the anchor (a BasePart or Attachment), which is
-- what makes them 3D-positional. Deliberately NOT parented to the emitter
-- attachment: that one is destroyed on `totalDurationSec`, which is the
-- length of the *particle* burst and is routinely shorter than the sound.
local function playSound(spec: VfxConfig.SoundSpec, anchorPart: BasePart | Attachment, startAtSec: number?)
	if UNSET_SOUND_IDS[spec.soundId] then return end

	local sound = Instance.new("Sound")
	sound.Name     = "VfxSound"
	sound.SoundId  = spec.soundId
	sound.Volume   = spec.volume or DEFAULT_SOUND_VOLUME
	-- One asset reused across every cast of a spell gets repetitive fast;
	-- a per-play pitch jitter is the cheapest way to break that up.
	if spec.pitchRange then
		local r = spec.pitchRange
		sound.PlaybackSpeed = r.Min + math.random() * (r.Max - r.Min)
	end
	-- Left at the engine defaults unless a spec asks otherwise, so tuning
	-- one long-range cue can't quietly re-balance every close-range spell.
	if spec.emitterSize        then sound.EmitterSize        = spec.emitterSize        end
	if spec.rollOffMaxDistance then sound.RollOffMaxDistance = spec.rollOffMaxDistance end
	sound.Parent = anchorPart
	-- Set before Play, which starts from the last position a script set.
	if startAtSec and startAtSec > 0 then
		sound.TimePosition = startAtSec
	end
	sound:Play()

	sound.Ended:Once(function()
		sound:Destroy()
	end)
	Debris:AddItem(sound, SOUND_MAX_LIFETIME_SEC)
end

local function applyEmitterOverrides(emitter: ParticleEmitter, spec: VfxConfig.EmitterSpec)
	-- Checked before `color`, and exclusive with it: an entry that sets a
	-- gradient means it, and the palette branch below would flatten the
	-- gradient back to one tint AND stomp the template's LightEmission.
	-- The flipbook fire templates ship at LightEmission 1 (fully additive)
	-- for a reason; being quietly halved to 0.5 is the difference between
	-- flame and a brown smear.
	if spec.texture then
		emitter.Texture = spec.texture
		emitter.FlipbookLayout = Enum.ParticleFlipbookLayout.None
	end
	if spec.colorSequence then
		emitter.Color = spec.colorSequence
	elseif spec.color then
		emitter.Color = ColorSequence.new(spec.color.primary)
		emitter.LightEmission = 0.5
	end
	if spec.lifetime     then emitter.Lifetime     = spec.lifetime     end
	if spec.size         then emitter.Size         = spec.size         end
	if spec.speed        then emitter.Speed        = spec.speed        end
	if spec.spreadAngle  then emitter.SpreadAngle  = spec.spreadAngle  end
	if spec.jet then
		emitter.Shape = Enum.ParticleEmitterShape.Box
		emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		-- `upward` turns the attachment's front to the sky.
		emitter.EmissionDirection = Enum.NormalId.Front
	end
	if spec.rotation     then emitter.Rotation     = spec.rotation     end
	if spec.transparency then emitter.Transparency = spec.transparency end
	if spec.rate         then emitter.Rate         = spec.rate         end
	if spec.lightInfluence then emitter.LightInfluence = spec.lightInfluence end
end

-- A one-shot flash: full brightness on the frame the effect lands, decayed
-- to nothing over `durationSec`.
--
-- Tweened rather than switched off, because a PointLight that vanishes on
-- a frame boundary is far more noticeable than one that fades — the whole
-- scene's lighting steps at once, and the eye reads it as a glitch rather
-- than as an explosion ending.
local function spawnLight(
	spec: { color: Color3, brightness: number, durationSec: number },
	anchorPart: BasePart | Attachment
)
	local light = Instance.new("PointLight")
	light.Name       = "VfxLight"
	light.Color      = spec.color
	light.Brightness = spec.brightness
	light.Range      = LIGHT_RANGE_STUDS
	light.Shadows    = false
	light.Parent     = anchorPart

	TweenService:Create(
		light,
		TweenInfo.new(spec.durationSec, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Brightness = 0 }
	):Play()
	Debris:AddItem(light, spec.durationSec + 0.1)
end

-- `soundStartSec` starts the sound that far into its file. For a cue that
-- must END on a moment (the boss's slam warning lands with the slam): a
-- client that learns of it late skips the part it missed instead of
-- finishing late.
local function spawnEffect(
	effectSpec: VfxConfig.EffectSpec,
	anchorPart: BasePart | Attachment,
	soundStartSec: number?
)
	-- Hard stop on the server, and loudly.
	--
	-- `ParticleEmitter:Emit()` does not replicate, so the burst that is the
	-- whole point of most EFFECTS entries renders for nobody when this runs
	-- server-side. What *does* replicate is the anchor, the emitter
	-- instance, the Sound, and any rate-based emitter — enough that a
	-- server-side call looks almost right in a playtest and completely
	-- right in Studio's server view. Three separate fixes shipped against
	-- that illusion before it was named (wiki/log.md, 2026-08-04).
	--
	-- Refusing rather than silently degrading is the point: a warning with
	-- a traceback turns the next occurrence into a five-second fix instead
	-- of another playtest bisect. Server callers want VfxBroadcast.
	if RunService:IsServer() then
		log:warnThrottled("server_call", 5, string.format(
			"refused on the server — ParticleEmitter:Emit() does not replicate, " ..
			"so this would render for nobody. Use VfxBroadcast.playAt/playOn instead.\n%s",
			debug.traceback()
		))
		return
	end

	-- Audio first, and outside the emitters guard: several effects are
	-- sound-only or particle-less (and the emitter-less early return used
	-- to drop their sound silently).
	if effectSpec.sound then
		playSound(effectSpec.sound, anchorPart, soundStartSec)
	end

	-- Light, like sound, is outside the emitters guard — an effect is
	-- allowed to be a flash with no particles.
	--
	-- `PERF.allowLights` is a static config switch that every light honours.
	-- Nothing lowers it at runtime today (the frame-budget throttle that would
	-- is not built), but a burst that ignored it would defeat the switch the
	-- moment someone turns it off or that throttle lands.
	local reduced = Settings.isReducedVfx()
	if effectSpec.light and VfxConfig.PERF.allowLights and not reduced then
		spawnLight(effectSpec.light, anchorPart)
	end

	-- Also outside the emitters guard: an effect may be solid pieces only.
	if effectSpec.solids then
		local origin = if anchorPart:IsA("Attachment")
			then anchorPart.WorldCFrame
			else (anchorPart :: BasePart).CFrame
		local countScale = if reduced then VfxConfig.PERF.reducedVfxEmitScale else 1
		for _, solid in effectSpec.solids do
			SolidBurst.play(solid, origin, countScale)
		end
	end

	if not effectSpec.emitters then return end

	local att = Instance.new("Attachment")
	att.Parent = anchorPart
	if effectSpec.upward then
		att.WorldCFrame = CFrame.lookAt(att.WorldPosition, att.WorldPosition + Vector3.yAxis)
	end
	Debris:AddItem(att, effectSpec.totalDurationSec + 0.1)

	for _, emitterSpec in effectSpec.emitters do
		if not VfxTemplates then
			log:warn("VfxTemplates not found — skipping emitter")
			continue
		end
		local template = VfxTemplates:FindFirstChild(emitterSpec.template)
		if not template or not template:IsA("ParticleEmitter") then
			log:warn(string.format("template %q missing or wrong class — skipping", emitterSpec.template))
			continue
		end

		local emitter = template:Clone() :: ParticleEmitter
		applyEmitterOverrides(emitter, emitterSpec)
		emitter.Parent = att

		if emitterSpec.emitCount then
			local count = emitterSpec.emitCount
			if reduced then
				count = math.max(1, math.floor(count * VfxConfig.PERF.reducedVfxEmitScale))
			end
			emitter.Enabled = false
			emitter:Emit(count)
			Debris:AddItem(emitter, effectSpec.totalDurationSec)
		elseif emitterSpec.durationSec then
			emitter.Enabled = true
			task.delay(emitterSpec.durationSec, function()
				if emitter.Parent then emitter.Enabled = false end
			end)
			Debris:AddItem(emitter, effectSpec.totalDurationSec)
		end
	end
end

return spawnEffect
