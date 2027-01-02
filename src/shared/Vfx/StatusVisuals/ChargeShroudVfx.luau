--!strict

----------------------------------------------------------------------
-- ChargeShroudVfx — what a player winding up a held cast looks like.
----------------------------------------------------------------------
-- The caster is wrapped in their school's element (fire, ice, or leaves and
-- stone), thicker, taller and faster the further the charge has climbed,
-- with the name of the spell a release would fire over their head.
--
-- This module owns a charge's life: `start`, `setTier`, then `release` or
-- `stop`. It feeds one intensity to the parts that draw:
--   Vfx/ChargeShroud/ShroudPieces   the solid rings round the body
--   Vfx/ChargeShroud/SpellNameTag   the name and its ornaments
--   here                            particles, light, motes drawn inward
-- The looks are in Vfx/ChargeShroud/ShroudConfig.
--
-- Not an EFFECTS entry: spawnEffect fixes a duration at author time and hands
-- back nothing to grow or stop, and a charge ends when the player lets go.
--
-- CLIENT ONLY. SpellMenuGui draws the local player's, ChargeShroudController
-- everyone else's.
----------------------------------------------------------------------

local Debris            = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")

local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local Locale        = require(ReplicatedStorage.Shared.Localization.Locale)
local Logger        = require(ReplicatedStorage.Shared.Core.Logger)
local MotePath      = require(ReplicatedStorage.Shared.Vfx.MotePath)
local Settings      = require(ReplicatedStorage.Shared.Settings)
local ShroudConfig  = require(ReplicatedStorage.Shared.Vfx.ChargeShroud.ShroudConfig)
local ShroudPart    = require(ReplicatedStorage.Shared.Vfx.ChargeShroud.ShroudPart)
local ShroudPieces  = require(ReplicatedStorage.Shared.Vfx.ChargeShroud.ShroudPieces)
local SpellNameTag  = require(ReplicatedStorage.Shared.Vfx.ChargeShroud.SpellNameTag)
local VfxConfig     = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local makeInert     = require(ReplicatedStorage.Shared.Vfx.makeInert)

-- The gameplay facts the drawing needs, handed over so that this module does
-- not query the spell roster.
--   topTier    the *roster's* highest tier, not this colour's: a rival reads
--              how much is coming, not how near the caster is to a ceiling.
--   tierNames  the spell each tier of this colour would fire.
--   seeThrough the local player's own, thinned so they can see past it.
export type ChargeInputs = {
	topTier: number,
	tierNames: { string },
	seeThrough: boolean?,
}

local log = Logger.new("ChargeShroudVfx")

-- Bounded, and a wait rather than FindFirstChild: this is required on the
-- first frames of a session, before the templates have surely replicated.
local VfxTemplates: Instance? = ReplicatedStorage:WaitForChild("VfxTemplates", 10)

----------------------------------------------------------------------
-- Intensity
----------------------------------------------------------------------

-- How fast the look follows the charge. A rival's client only hears of whole
-- tiers, and this turns those steps into growth.
local INTENSITY_FOLLOW_PER_SEC = 7

-- Each tier crossed kicks the shroud outward, then it settles.
local SURGE_SETTLE_SEC = 0.35
local SURGE_LENGTH_SHARE = 0.45
local SURGE_RADIUS_SHARE = 0.3

-- The shroud straining at what its caster can pay for.
local STRAIN_RAD_PER_SEC = 18
local STRAIN_LENGTH_SHARE = 0.08

local SEE_THROUGH_TRANSPARENCY = 0.3

----------------------------------------------------------------------
-- Endings
----------------------------------------------------------------------

-- A cast throws the shroud outward; a cancel lets it sink into the body.
local FIRE_SEC = 0.22
local FIRE_RADIUS_FACTOR = 2.6
local COLLAPSE_SEC = 0.16
local COLLAPSE_RADIUS_FACTOR = 0.3

local SHARD_COUNT = 8
local SHARD_SIZE_STUDS = 0.5
local SHARD_THROW_STUDS = 4
local SHARD_SEC = 0.3
-- The notice of a refused cast stays this long, then lifts away.
local BLOCKED_HOLD_SEC = 0.7

----------------------------------------------------------------------
-- Particles and light
----------------------------------------------------------------------

-- Particles are born anywhere in this box round the body.
local AURA_SIZE = Vector3.new(3.6, 4.5, 3.6)
local AURA_ABOVE_FLOOR_STUDS = 2.3
-- Emitters over every charging player this client draws. They run for the
-- whole hold, on top of every shot and impact in the air.
local EMITTER_CAP = 12
local STRAIN_RATE_FACTOR = 1.5

-- Dim: the pieces stand inside the light, and more bleaches them white.
local LIGHT_BRIGHTNESS = NumberRange.new(0.4, 1.1)
local LIGHT_RANGE_STUDS = NumberRange.new(9, 15)

----------------------------------------------------------------------
-- Motes: mana pulled out of the world into the caster
----------------------------------------------------------------------

local MOTE_RING_RADIUS_STUDS = 8
local MOTE_RING_RADIUS_MIN_FRACTION = 0.7
local MOTE_RING_RADIUS_SPAN_FRACTION = 0.5
local MOTE_SIZE_STUDS = 0.4
local MOTE_END_SCALE = 0.2
local MOTE_FLIGHT_SEC = 0.55
local MOTE_FLIGHT_JITTER = 0.3
local MOTE_CURVE_STUDS = 4
local MOTE_SPAWN_PER_SEC_PER_TIER = 7
-- Most motes one frame may launch: the tier can come from a replicated
-- attribute, and a bad one must not keep the loop running.
local MAX_MOTES_PER_STEP = 8
local MAX_MOTE_BACKLOG = 1
-- Over every charging player. Past it a shroud just draws no more in.
local MOTE_PART_CAP = 48

----------------------------------------------------------------------
-- Words
----------------------------------------------------------------------

local BLOCKED_TEXT = Locale.line("charge.blocked", "Can't see them!")
local BLOCKED_TEXT_COLOR = Color3.fromRGB(255, 110, 100)
-- The caster's pointer is off the button, so letting go would cancel.
local CANCEL_TEXT = Locale.line("charge.cancel", "Let go to cancel")
local CANCEL_TEXT_COLOR = Color3.fromRGB(255, 255, 255)

type Mote = {
	part: BasePart,
	path: MotePath.Path,
	elapsed: number,
}

type LiveEmitter = {
	emitter: ParticleEmitter,
	rate: NumberRange,
}

type Ending = {
	age: number,
	duration: number,
	radiusFactor: number,
}

type Entry = {
	root: BasePart,
	footDrop: number,
	color: string,
	element: ShroudConfig.Element,
	inputs: ChargeInputs,
	countScale: number,

	tier: number,
	-- 0 to 1 toward the next tier. Only the caster's own client knows it.
	alpha: number,
	atCeiling: boolean,
	-- The target of this instant spell is out of sight (set by the caster).
	blocked: boolean,
	-- Letting go now would cancel (set by the caster).
	cancelling: boolean,

	-- What is drawn, following the charge.
	intensity: number,
	surge: number,
	clock: number,
	ending: Ending?,

	pieces: ShroudPieces.Pieces,
	tag: SpellNameTag.Tag?,
	aura: BasePart,
	emitters: { LiveEmitter },
	light: PointLight?,
	moteBudget: number,
	motes: { Mote },
	connection: RBXScriptConnection?,
}

local liveMotes = 0
local liveEmitters = 0

-- Charges still being held. One that has ended leaves at once and plays out
-- its ending on its own, so the next press can start inside it.
local active: { [Model]: Entry } = {}

local ChargeShroudVfx = {}

local function resolveHead(character: Model): BasePart?
	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head
	end
	return CharacterRefs.rootOf(character)
end

local function footDropOf(character: Model, root: BasePart): number
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return root.Size.Y / 2 + (if humanoid then humanoid.HipHeight else 0)
end

-- 0 at tier 1, 1 at the roster's top tier.
local function intensityOf(entry: Entry): number
	return math.clamp((entry.tier + entry.alpha - 1) / math.max(entry.inputs.topTier - 1, 1), 0, 1)
end

local function isDimmed(entry: Entry): boolean
	return entry.blocked or entry.cancelling
end

----------------------------------------------------------------------
-- Particles
----------------------------------------------------------------------

local function newAura(root: BasePart, footDrop: number): BasePart
	local aura = Instance.new("Part")
	aura.Name = "ChargeAura"
	aura.Size = AURA_SIZE
	aura.Transparency = 1
	makeInert(aura)
	aura.CFrame = root.CFrame * CFrame.new(0, AURA_ABOVE_FLOOR_STUDS - footDrop, 0)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = aura
	weld.Part1 = root
	weld.Parent = aura
	aura.Parent = workspace
	return aura
end

local function newEmitter(source: ShroudConfig.Emitter, aura: BasePart): LiveEmitter?
	if liveEmitters >= EMITTER_CAP then
		return nil
	end
	local spec = source.spec
	local template = if VfxTemplates then VfxTemplates:FindFirstChild(spec.template) else nil
	if not template or not template:IsA("ParticleEmitter") then
		log:warnThrottled("template_" .. spec.template, 30, string.format(
			"template %q missing or wrong class — charge draws without it",
			spec.template
		))
		return nil
	end
	local emitter = template:Clone()
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.LightEmission = source.lightEmission
	if spec.colorSequence then emitter.Color = spec.colorSequence end
	if spec.lifetime then emitter.Lifetime = spec.lifetime end
	if spec.size then emitter.Size = spec.size end
	if spec.speed then emitter.Speed = spec.speed end
	if spec.spreadAngle then emitter.SpreadAngle = spec.spreadAngle end
	if spec.transparency then emitter.Transparency = spec.transparency end
	emitter.Rate = 0
	emitter.Enabled = true
	emitter.Parent = aura
	liveEmitters += 1
	return { emitter = emitter, rate = source.rate }
end

-- Particles already in the air finish; the aura goes after the last of them.
local function releaseAura(entry: Entry)
	local longest = 0
	for _, live in entry.emitters do
		live.emitter.Enabled = false
		longest = math.max(longest, live.emitter.Lifetime.Max)
	end
	liveEmitters -= #entry.emitters
	table.clear(entry.emitters)
	Debris:AddItem(entry.aura, longest)
end

----------------------------------------------------------------------
-- Motes
----------------------------------------------------------------------

local function spawnMote(entry: Entry, foot: Vector3, toward: Vector3)
	if liveMotes >= MOTE_PART_CAP then
		return
	end
	local angle = math.random() * math.pi * 2
	local radius = MOTE_RING_RADIUS_STUDS
		* MotePath.jitterFraction(MOTE_RING_RADIUS_MIN_FRACTION, MOTE_RING_RADIUS_SPAN_FRACTION)
	local spawnAt = foot + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)

	local part = Instance.new("Part")
	part.Name = "ChargeMote"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * MOTE_SIZE_STUDS
	makeInert(part, true)
	part.Material = Enum.Material.Neon
	part.Color = entry.element.moteColor
	part.Position = spawnAt
	part.Parent = workspace

	liveMotes += 1
	table.insert(entry.motes, {
		part = part :: BasePart,
		path = MotePath.new(spawnAt, toward, MOTE_CURVE_STUDS, MOTE_FLIGHT_SEC, MOTE_FLIGHT_JITTER),
		elapsed = 0,
	})
end

local function launchMotes(entry: Entry, dt: number, foot: Vector3, toward: Vector3)
	entry.moteBudget += MOTE_SPAWN_PER_SEC_PER_TIER * entry.tier * entry.countScale * dt
	local launched = 0
	while entry.moteBudget >= 1 and launched < MAX_MOTES_PER_STEP do
		entry.moteBudget -= 1
		launched += 1
		spawnMote(entry, foot, toward)
	end
	entry.moteBudget = math.min(entry.moteBudget, MAX_MOTE_BACKLOG)
end

local function destroyMote(entry: Entry, index: number)
	entry.motes[index].part:Destroy()
	table.remove(entry.motes, index)
	liveMotes -= 1
end

local function flyMotes(entry: Entry, dt: number, toward: Vector3)
	for index = #entry.motes, 1, -1 do
		local mote = entry.motes[index]
		mote.elapsed += dt
		local progress = mote.elapsed / mote.path.duration
		if progress >= 1 then
			destroyMote(entry, index)
		else
			mote.part.Position = MotePath.positionAt(mote.path, toward, progress)
			mote.part.Size = Vector3.one * MotePath.sizeAt(MOTE_SIZE_STUDS, MOTE_END_SCALE, progress)
		end
	end
end

----------------------------------------------------------------------
-- The frame
----------------------------------------------------------------------

-- Everything gone, now. Safe on an entry whose ending was still playing.
local function cleanUp(entry: Entry)
	local connection = entry.connection
	if not connection then
		return
	end
	connection:Disconnect()
	entry.connection = nil
	ShroudPieces.destroy(entry.pieces)
	for index = #entry.motes, 1, -1 do
		destroyMote(entry, index)
	end
	local tag = entry.tag
	if tag then
		SpellNameTag.destroy(tag)
		entry.tag = nil
	end
	releaseAura(entry)
end

local function refreshEmitters(entry: Entry)
	local lit = entry.tier >= 1 and not isDimmed(entry) and not entry.ending
	for _, live in entry.emitters do
		local rate = ShroudConfig.ramp(live.rate, entry.intensity) * entry.countScale
		if entry.atCeiling then
			rate *= STRAIN_RATE_FACTOR
		end
		live.emitter.Rate = if lit then rate else 0
	end
end

local function refreshLight(entry: Entry, remaining: number)
	local light = entry.light
	if not light then
		return
	end
	local share = if isDimmed(entry) then 0 else remaining
	light.Brightness = ShroudConfig.ramp(LIGHT_BRIGHTNESS, entry.intensity) * share
	light.Range = ShroudConfig.ramp(LIGHT_RANGE_STUDS, entry.intensity)
end

local function step(character: Model, entry: Entry, dt: number)
	local root = entry.root
	if not root:IsDescendantOf(workspace) then
		if active[character] == entry then
			active[character] = nil
		end
		cleanUp(entry)
		return
	end

	entry.clock += dt
	entry.surge = math.max(entry.surge - dt / SURGE_SETTLE_SEC, 0)
	entry.intensity += (intensityOf(entry) - entry.intensity) * math.min(dt * INTENSITY_FOLLOW_PER_SEC, 1)

	local foot = root.Position - Vector3.new(0, entry.footDrop, 0)
	local surge = entry.surge * entry.surge
	local lengthFactor = 1 + SURGE_LENGTH_SHARE * surge
	local radiusFactor = 1 + SURGE_RADIUS_SHARE * surge
	local straining = entry.atCeiling and not isDimmed(entry)
	if straining then
		lengthFactor *= 1 + STRAIN_LENGTH_SHARE * math.sin(entry.clock * STRAIN_RAD_PER_SEC)
	end

	local remaining = 1
	local ending = entry.ending
	if ending then
		ending.age += dt
		local progress = math.min(ending.age / ending.duration, 1)
		local eased = 1 - (1 - progress) * (1 - progress)
		remaining = 1 - eased
		lengthFactor *= remaining
		radiusFactor *= 1 + (ending.radiusFactor - 1) * eased
	end

	local batch = ShroudPart.newBatch()
	if remaining > 0 then
		ShroudPieces.step(entry.pieces, dt, {
			foot = foot,
			intensity = entry.intensity,
			straining = straining,
			lengthFactor = lengthFactor,
			radiusFactor = radiusFactor,
		}, batch)
	else
		ShroudPieces.destroy(entry.pieces)
	end
	local tag = entry.tag
	if tag and not SpellNameTag.step(tag, dt, entry.intensity, batch) then
		entry.tag = nil
	end
	ShroudPart.flush(batch)

	if not ending and entry.tier >= 1 and not isDimmed(entry) then
		launchMotes(entry, dt, foot, root.Position)
	end
	flyMotes(entry, dt, root.Position)
	refreshEmitters(entry)
	refreshLight(entry, remaining)

	-- Over when the shroud, the words and the last mote have all gone.
	if ending and remaining <= 0 and not entry.tag and #entry.motes == 0 then
		cleanUp(entry)
	end
end

----------------------------------------------------------------------
-- Public
----------------------------------------------------------------------

-- Wrap `character` in `color`. No-op while one is already up.
function ChargeShroudVfx.start(character: Model, color: string, inputs: ChargeInputs)
	if RunService:IsServer() then
		log:warnThrottled("server_call", 5, string.format(
			"refused on the server — nobody would see it. " ..
			"Write the charge attributes and let ChargeShroudController draw it.\n%s",
			debug.traceback()
		))
		return
	end
	if active[character] then
		return
	end
	local root = CharacterRefs.rootOf(character)
	if not root then
		return
	end

	local element = ShroudConfig.elementFor(color)
	local reduced = Settings.isReducedVfx()
	local countScale = if reduced then VfxConfig.PERF.reducedVfxEmitScale else 1
	local footDrop = footDropOf(character, root)
	local aura = newAura(root, footDrop)

	local emitters: { LiveEmitter } = {}
	for _, source in element.emitters do
		local live = newEmitter(source, aura)
		if live then
			table.insert(emitters, live)
		end
	end

	local light: PointLight? = nil
	if VfxConfig.PERF.allowLights and not reduced then
		local created = Instance.new("PointLight")
		created.Name = "ChargeLight"
		created.Color = element.lightColor
		created.Brightness = 0
		created.Shadows = false
		created.Parent = aura
		light = created
	end

	local entry: Entry = {
		root = root,
		footDrop = footDrop,
		color = color,
		element = element,
		inputs = inputs,
		countScale = countScale,
		tier = 0,
		alpha = 0,
		atCeiling = false,
		blocked = false,
		cancelling = false,
		intensity = 0,
		surge = 0,
		clock = 0,
		ending = nil,
		pieces = ShroudPieces.new(element, countScale, if inputs.seeThrough then SEE_THROUGH_TRANSPARENCY else 0),
		tag = nil,
		aura = aura,
		emitters = emitters,
		light = light,
		moteBudget = 0,
		motes = {},
		connection = nil,
	}
	active[character] = entry
	entry.connection = RunService.Heartbeat:Connect(function(dt: number)
		step(character, entry, dt)
	end)
end

-- What the words should say: the spell a release would fire, or why it would
-- not. Nil below tier 1 and past the end of this colour's list.
local function wordsFor(entry: Entry): (string?, Color3?)
	local name = if entry.tier >= 1 then entry.inputs.tierNames[entry.tier] else nil
	if not name then
		return nil, nil
	elseif entry.cancelling then
		return Locale.text(CANCEL_TEXT), CANCEL_TEXT_COLOR
	elseif entry.blocked then
		return Locale.text(BLOCKED_TEXT), BLOCKED_TEXT_COLOR
	end
	return name, nil
end

local function refreshWords(character: Model, entry: Entry)
	local words, plainColor = wordsFor(entry)
	local tag = entry.tag
	if not words then
		if tag then
			SpellNameTag.leave(tag, false)
		end
		return
	end
	if tag and tag.leaving then
		SpellNameTag.destroy(tag)
		tag = nil
	end
	if not tag then
		local head = resolveHead(character)
		if not head then
			return
		end
		tag = SpellNameTag.new(head, entry.element, entry.countScale)
		entry.tag = tag
	end
	SpellNameTag.show(tag :: SpellNameTag.Tag, words, plainColor)
end

-- `alpha` is 0 to 1 toward the next tier; a client watching someone else only
-- hears of whole tiers and passes 0. `atCeiling` is the caster at the most
-- they can pay for: the shroud strains instead of growing.
function ChargeShroudVfx.setTier(character: Model, tier: number, alpha: number?, atCeiling: boolean?)
	local entry = active[character]
	if not entry then
		return
	end
	local reached = math.max(tier, 0)
	if reached > entry.tier then
		entry.surge = 1
	end
	entry.tier = reached
	entry.alpha = math.clamp(alpha or 0, 0, 1)
	entry.atCeiling = atCeiling == true
	refreshWords(character, entry)
end

-- The colour and tier of the live charge on `character`, or nil.
function ChargeShroudVfx.current(character: Model): (string?, number)
	local entry = active[character]
	if not entry then
		return nil, 0
	end
	return entry.color, entry.tier
end

local function refreshDimmed(character: Model, entry: Entry)
	ShroudPieces.setDimmed(entry.pieces, isDimmed(entry))
	refreshWords(character, entry)
end

-- Grey, and "Can't see them!" in place of the name, while the spell it would
-- fire has no line of sight.
function ChargeShroudVfx.setBlocked(character: Model, blocked: boolean)
	local entry = active[character]
	if not entry or entry.blocked == blocked then
		return
	end
	entry.blocked = blocked
	refreshDimmed(character, entry)
end

-- The same under "Let go to cancel". On the caster's screen only.
function ChargeShroudVfx.setCancelling(character: Model, cancelling: boolean)
	local entry = active[character]
	if not entry or entry.cancelling == cancelling then
		return
	end
	entry.cancelling = cancelling
	refreshDimmed(character, entry)
end

local function spawnShard(at: Vector3)
	local shard = Instance.new("Part")
	shard.Name = "ChargeShard"
	shard.Size = Vector3.one * SHARD_SIZE_STUDS
	makeInert(shard, true)
	shard.Material = Enum.Material.SmoothPlastic
	shard.Color = ShroudConfig.DIMMED_COLOR
	shard.CFrame = CFrame.new(at)
	shard.Parent = workspace
	TweenService:Create(shard, TweenInfo.new(SHARD_SEC, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = CFrame.new(at + MotePath.randomDirection() * SHARD_THROW_STUDS),
		Size = Vector3.zero,
		Transparency = 1,
	}):Play()
	Debris:AddItem(shard, SHARD_SEC)
end

-- A notice with no charge under it, so it runs itself.
local function showNotice(head: BasePart, words: string, color: Color3)
	local tag = SpellNameTag.new(head, ShroudConfig.elementFor(""), 1)
	SpellNameTag.show(tag, words, color)
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt: number)
		if not SpellNameTag.step(tag, dt, 0, ShroudPart.newBatch()) then
			connection:Disconnect()
		end
	end)
	task.delay(BLOCKED_HOLD_SEC, SpellNameTag.leave, tag, true)
end

-- A release refused for sight: the shroud breaks apart under a notice.
-- `keepLive` leaves a live charge alone: a server refusal arrives a round
-- trip late, when a live one is a later charge's.
function ChargeShroudVfx.showBlocked(character: Model, keepLive: boolean?)
	if RunService:IsServer() then
		return
	end
	local root = CharacterRefs.rootOf(character)
	local head = resolveHead(character)
	if not root or not head then
		return
	end
	local entry = active[character]
	if entry and not keepLive then
		active[character] = nil
		cleanUp(entry)
	end
	for _ = 1, SHARD_COUNT do
		spawnShard(root.Position)
	end
	showNotice(head, Locale.text(BLOCKED_TEXT), BLOCKED_TEXT_COLOR)
end

local function finish(character: Model, duration: number, radiusFactor: number, rises: boolean)
	local entry = active[character]
	if not entry then
		return
	end
	active[character] = nil
	entry.ending = { age = 0, duration = duration, radiusFactor = radiusFactor }
	local tag = entry.tag
	if tag then
		SpellNameTag.leave(tag, rises)
	end
end

-- The charge firing: the shroud bursts outward and the name lifts away.
function ChargeShroudVfx.release(character: Model)
	finish(character, FIRE_SEC, FIRE_RADIUS_FACTOR, true)
end

-- The charge abandoned: it sinks away. Safe to call again: a cancel, a death
-- and a despawn can all arrive for one charge.
function ChargeShroudVfx.stop(character: Model)
	finish(character, COLLAPSE_SEC, COLLAPSE_RADIUS_FACTOR, false)
end

return ChargeShroudVfx
