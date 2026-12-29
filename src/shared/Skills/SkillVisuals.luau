--!strict

----------------------------------------------------------------------
-- SkillVisuals
----------------------------------------------------------------------
-- Visual primitives reused across SkillDelivery handlers:
--
--   spawnShockwave(center, radius, opts) — a thin neon cylinder lying on
--     the ground plane, with an optional cosmetic-effect overlay.
--   spawnBarrier(footCFrame, opts)       — an anchored collidable slab
--     that springs up out of the ground; the Stone Wall body.
--   spawnTelegraph(style, rig, ...)      — the warning a rig draws while
--     it winds an attack up: a pulsing ground disc or a swelling glow.
--
-- Lives next to SkillDelivery so handlers that need the same visual
-- (aoe windup, projectile splash impact) share one source of truth
-- instead of duplicating the Part construction inline.
--
-- spawnBarrier is the only primitive here that collides. Everything
-- else is CanCollide = false cosmetics.
--
-- Which VM you're on is handled here, once, not at every call site.
-- Cosmetics can't be drawn server-side at all (spawnEffect refuses, and
-- the comment there says why), so the two cosmetic primitives broadcast
-- when called on the server and draw when called on a client. Handlers
-- just say what should happen and let this module route it.
--
-- `drawnLocallyBy` is the UserId of a client that has already drawn this
-- effect itself, so the broadcast can skip it and avoid showing them two.
--
-- Exactly one cue carries it: the cast cue (`spawnCastCue`), which the
-- caster's VfxController draws from `SpellResolved` on the frame they
-- cast and the authoritative run then broadcasts to everyone else with
-- `drawnLocallyBy = ctx.predictedBy`. Delivery draws nothing on the
-- predicted run, so every impact cue belongs to every client, the caster
-- included, and takes no exclusion (refactor chunk 7, Q9(a)).
--
-- The `RunService:IsServer()` branch below is NOT a leftover of the old
-- dual-VM delivery, and does not go away with it. This module has two
-- kinds of caller and always will:
--
--   server, describing  — SkillDelivery raising an impact or a shockwave
--   client, drawing     — WorldVfxController rendering a received
--                         broadcast, CosmeticProjectile rendering its own
--                         impacts
--
-- The second kind is presentation. It is already on a machine with a
-- renderer and has no run context to consult, so routing on which VM we
-- are is the honest question here — unlike in SkillDelivery, where it was
-- standing in for "which of two simultaneous runs is this".
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Debris            = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillTypes     = require(ReplicatedStorage.Shared.Skills.SkillTypes)
local VfxBroadcast   = require(ReplicatedStorage.Shared.Vfx.VfxBroadcast)
local VfxConfig      = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local spawnEffect    = require(ReplicatedStorage.Shared.Vfx.spawnEffect)

local SHOCKWAVE_THICKNESS_STUDS = 0.4
local SHOCKWAVE_DEFAULT_COLOR   = Color3.fromRGB(255, 210, 0)
local SHOCKWAVE_TRANSPARENCY    = 0.35
local SHOCKWAVE_LIFETIME_SEC    = 0.5
local SHOCKWAVE_Y_OFFSET        = -2

-- Floor on how long a point-effect anchor lives. Covers the sound tail,
-- which outlasts the particle burst for most entries.
local POINT_ANCHOR_MIN_LIFETIME_SEC = 4

----------------------------------------------------------------------
-- Telegraph
----------------------------------------------------------------------
-- The windup warning, moved here from the deleted BossWindupClient and its
-- private RemoteEvent (refactor chunk 10, audit F33). It was the last
-- server-to-client effect with a lane of its own; it now describes itself
-- through VfxBroadcast like every other cosmetic, and a client draws it.
--
-- Two styles, both keyed off how long the windup lasts, because the whole
-- point of a telegraph is that it runs out when the attack lands:
--
--   aoe_indicator — a flat disc on the ground covering the danger zone,
--                   pulsing faster as the window closes
--   charge_glow   — a ball over the rig that swells as the attack builds,
--                   for an attack with no ground footprint to show
--
-- Animated per frame rather than tweened: both accelerate, and no
-- EasingStyle exposes "pulse faster toward the end" as a dial. Each runs on
-- its own Heartbeat and drops it the moment its Part is gone, so a rig that
-- dies mid-windup takes its warning with it.

-- Fallback when the skill carries no radius — an `aoe_indicator` on a
-- non-aoe delivery. Wide enough to read as a danger zone rather than as a
-- decal on the boss's feet.
local TELEGRAPH_DEFAULT_RADIUS_STUDS = 12

-- Slack past the windup before Debris reclaims the Part, covering the frame
-- the animation ends on.
local TELEGRAPH_CLEANUP_GRACE_SEC = 0.1

local TELEGRAPH_DISC_THICKNESS_STUDS = 0.25
-- Sunk below the rig's root so the disc lies on the floor instead of
-- cutting through its shins.
local TELEGRAPH_DISC_Y_OFFSET = -2.5
local TELEGRAPH_DISC_COLOR = Color3.fromRGB(255, 55, 0)
local TELEGRAPH_DISC_TRANSPARENCY = 0.55

-- The pulse: opacity swings by AMPLITUDE around BASE, at a frequency that
-- climbs from START to START + GAIN across the window. Accelerating rather
-- than steady is what reads as "now", and it is the cue a player dodges on.
local TELEGRAPH_DISC_PULSE_BASE      = 0.45
local TELEGRAPH_DISC_PULSE_AMPLITUDE = 0.3
local TELEGRAPH_PULSE_FREQ_START     = 4
local TELEGRAPH_PULSE_FREQ_GAIN      = 10

local TELEGRAPH_GLOW_COLOR = Color3.fromRGB(255, 210, 0)
local TELEGRAPH_GLOW_DIAMETER_MIN = 3
local TELEGRAPH_GLOW_DIAMETER_MAX = 6
local TELEGRAPH_GLOW_Y_OFFSET = 2
-- Size wobble and opacity shimmer, both on their own clocks so the ball
-- never looks like it is breathing on a metronome.
local TELEGRAPH_GLOW_WOBBLE_STUDS    = 0.4
local TELEGRAPH_GLOW_WOBBLE_FREQ     = 7
local TELEGRAPH_GLOW_SHIMMER_BASE      = 0.25
local TELEGRAPH_GLOW_SHIMMER_AMPLITUDE = 0.2
local TELEGRAPH_GLOW_SHIMMER_FREQ      = 5
local TELEGRAPH_GLOW_SPAWN_TRANSPARENCY = 0.35

local BARRIER_DEFAULT_SIZE     = Vector3.new(16, 10, 2)
local BARRIER_DEFAULT_COLOR    = Color3.fromRGB(120, 118, 110)
local BARRIER_DEFAULT_LIFETIME = 6

----------------------------------------------------------------------
-- Barrier rise
----------------------------------------------------------------------
-- The wall starts buried by its own full height — top face flush with
-- the ground — waits a beat, then climbs into place.
--
-- THE WAIT IS NOT PACING, IT IS CORRECTNESS. A Part's *initial*
-- replication is slower than the property updates that follow it: the
-- client gets the instance a chunk of a second after the server made it,
-- by which time the server has already moved it. The first version of
-- this shipped without the wait and measured 202.8 studs on the client's
-- very first frame of a wall that was created at 197.5 and settles at
-- 207.5 — so every client's first sight of it was a half-height slab
-- hanging in the air, mid-climb. Which is exactly what a pop looks like.
--
-- Holding still until every client has the Part is what makes the rise
-- something they can watch rather than something they arrive late to.
-- The dust starts at t=0, so the beat reads as the ground giving way
-- before the wall breaks through it rather than as a stall.
local BARRIER_TELL_SEC = 0.18

-- Long enough to read as heavy, short enough that a defensive cast still
-- lands in time to matter. Total time-to-solid is TELL + RISE.
local BARRIER_RISE_SEC = 0.55

-- Height rides the STEP response of a CRITICALLY damped second-order
-- system — a mass at rest that gets shoved, accelerates, and eases to a
-- stop without ever passing the mark.
--
-- Two properties, and both are load-bearing. Each replaced a version of
-- this rise that shipped and was rejected:
--
-- 1. STEP, not impulse. The impulse response the letter-block pop-in
--    uses, 1 - e^(-decay*a)*cos(omega*a), starts at its MAXIMUM velocity
--    — its slope at a=0 is `decay` — so it front-loads the travel and no
--    tuning moves that. The first rise used it and covered 72% of the
--    wall's height in the first 50 ms: on paper a spring, on screen a pop
--    with a wobble on the end. The step response leaves rest and
--    accelerates, spreading the motion across the window.
--
-- 2. CRITICALLY damped, so it cannot overshoot. The second rise was
--    underdamped and punched 10% of the wall's height past its resting
--    place before settling back. On a letter block that overshoot is
--    charm; on a slab standing on the ground it is a 1-stud gap of
--    daylight underneath, and the wall reads as leaping into the air at
--    the end of its own entrance. Nothing that rests on the floor may
--    overshoot upward — the floor is the thing it is arriving at.
--
-- Critical damping is exactly the boundary case: the fastest a
-- second-order system can reach its target WITHOUT crossing it. So this
-- is still a spring, and still nothing like a linear slide — it just has
-- no bounce left to spend. It also rules out `Enum.EasingStyle.Back`,
-- whose whole behaviour is the overshoot.
--
--     y(a) = 1 - e^(-rate*a) * (1 + rate*a)
--
-- Monotonic and bounded above by 1 for every a >= 0, which is the
-- guarantee the wall needs.

-- Rate of approach, in e-folds across the rise. Critical damping is
-- asymptotic — it never mathematically arrives — so this is the dial
-- that trades "still visibly creeping when the window ends" against
-- "stops so hard it reads as a cut". 6.6 leaves the slab 99% of the way
-- there at a=1; the remaining ~0.1 stud is snapped by the caller.
local BARRIER_RISE_RATE = 6.6

local BARRIER_RISE_EFFECT_ID      = "wall_rise_rumble"
local BARRIER_RISE_DUST_EFFECT_ID = "wall_rise_dust"

-- The plume is drawn at three points across the wall's base rather than
-- one. A single emitter under a 16-stud slab puts the whole cloud at the
-- centre and leaves both ends visibly rising out of nothing.
--
-- Only the centre point carries the rumble audio: three copies of one
-- sample started on the same frame phase against each other rather than
-- getting louder, and the sound is positional anyway.
--
-- Fraction of the half-width the outer two sit at. 1.0 would put them on
-- the corners, where half the cloud spills past the end of the wall.
local BARRIER_RISE_DUST_SPAN = 0.62

export type ShockwaveOpts = {
	color: Color3?,
	transparency: number?,
	lifetimeSec: number?,
	cosmeticEffectId: string?,
	yOffset: number?,
	-- UserId of the one client that draws this itself. Set it from
	-- dual-VM handlers; leave nil for server-only ones. See the header.
	drawnLocallyBy: number?,
}

export type BarrierOpts = {
	size: Vector3?,
	color: Color3?,
	lifetimeSec: number?,
	-- Played at the base when the slab lands, not when it's created.
	cosmeticEffectId: string?,
	-- Seconds the slab spends climbing out of the ground. 0 places it
	-- fully formed, which is what this used to do.
	riseSec: number?,
}

local SkillVisuals = {}

-- Critically damped step response on [0, 1]. Leaves 0 at rest,
-- accelerates, and eases to ~1 without ever exceeding it — so the slab
-- never lifts off the ground it is arriving at. The (1 + rate*a) factor
-- is what zeroes the initial velocity and what makes the approach
-- critical rather than merely exponential.
local function riseAlpha(alpha: number): number
	local x = BARRIER_RISE_RATE * alpha
	return 1 - math.exp(-x) * (1 + x)
end

-- Play a VfxConfig effect at a bare world position.
--
-- `spawnEffect` parents its emitters and its sound to an Instance, so an
-- effect that happens at a point in space — a shot dying on a shield
-- shell, with no Part left to hang it on — needs a throwaway one. The
-- anchor outlives the particle burst because it also carries the sound,
-- which routinely runs longer than `totalDurationSec`.
function SkillVisuals.spawnEffectAtPoint(position: Vector3, effectId: string, drawnLocallyBy: number?)
	-- Server: describe it and let every client build its own anchor. A
	-- server-built one would replicate the Part and the Sound but not the
	-- burst, which is the failure this routing exists to prevent.
	if RunService:IsServer() then
		VfxBroadcast.playAt(effectId, position, drawnLocallyBy)
		return
	end

	local effect = VfxConfig.EFFECTS[effectId]
	if not effect then return end

	local anchor = Instance.new("Part")
	anchor.Name         = "SkillEffectAnchor"
	anchor.Size         = Vector3.one
	anchor.CFrame       = CFrame.new(position)
	anchor.Anchored     = true
	anchor.Transparency = 1
	anchor.CanCollide   = false
	anchor.CanQuery     = false
	anchor.CanTouch     = false
	anchor.CastShadow   = false
	anchor.Parent       = workspace

	spawnEffect(effect, anchor)
	Debris:AddItem(anchor, math.max(effect.totalDurationSec, POINT_ANCHOR_MIN_LIFETIME_SEC))
end

-- Play a VfxConfig effect parented to an existing Instance — an impact
-- burst on the victim's HumanoidRootPart, a glow on a moving Part.
--
-- Only for targets that have existed for more than a frame. The server
-- sends an Instance reference, which arrives nil on any client that
-- hasn't replicated it yet; rigs and characters are long-lived, a Part
-- created this frame is not. For those, use spawnEffectAtPoint.
function SkillVisuals.spawnEffectOn(
	effectId: string,
	target: BasePart | Attachment,
	drawnLocallyBy: number?
)
	if RunService:IsServer() then
		VfxBroadcast.playOn(effectId, target, drawnLocallyBy)
		return
	end

	local effect = VfxConfig.EFFECTS[effectId]
	if not effect then return end
	spawnEffect(effect, target)
end

-- The caster's cast burst — the one cue the prediction layer draws.
--
-- The effect id is resolved here, once, so the predicted draw on the
-- caster's client and the authoritative broadcast from the server cannot
-- pick different entries. Server callers pass `drawnLocallyBy` = the
-- caster's UserId; the caster's own client passes nothing and draws.
function SkillVisuals.spawnCastCue(
	color: string,
	tier: number,
	casterRoot: BasePart | Attachment,
	drawnLocallyBy: number?
)
	local effectId = VfxConfig.resolveCastId(color, tier)
	if not VfxConfig.EFFECTS[effectId] then return end
	SkillVisuals.spawnEffectOn(effectId, casterRoot, drawnLocallyBy)
end

-- Which impact effects a skill draws: one per unique effect kind in its
-- `onImpact`. Deduped by kind so a "damage + damage" entry can't
-- double-emit; kinds with no authored EFFECTS entry are dropped silently.
--
-- The `damage` impacts are fire, and their tiers are Fireball and Inferno.
-- So a spell of another colour draws none of them and shows its own effect
-- instead (Frost Nip: the ice). Boss and NPC skills have no colour and keep
-- the plain one.
function SkillVisuals.impactEffectIds(
	onImpact: { SkillTypes.EffectSpec },
	tier: number?,
	color: string?
): { string }
	local ids: { string } = {}
	local seen: { [string]: true } = {}
	for _, entry in onImpact do
		local kind = entry.kind
		if not kind or seen[kind] then continue end
		seen[kind] = true
		if kind == "damage" and color and color ~= SkillConstants.DAMAGE_IMPACT_COLOR then continue end
		local effectId = VfxConfig.resolveImpactId(kind, tier)
		if VfxConfig.EFFECTS[effectId] then
			table.insert(ids, effectId)
		end
	end
	return ids
end

-- Those effects, on the struck rig.
--
-- Takes no `drawnLocallyBy` on purpose: nothing predicts an impact, so
-- every client — the caster included — gets it from the server.
function SkillVisuals.spawnImpactCues(
	onImpact: { SkillTypes.EffectSpec },
	targetRoot: BasePart | Attachment,
	tier: number?,
	color: string?
)
	for _, effectId in SkillVisuals.impactEffectIds(onImpact, tier, color) do
		SkillVisuals.spawnEffectOn(effectId, targetRoot)
	end
end

-- Returns the ring Part on a client, and nil on the server — the server
-- doesn't build one, it asks the clients to. No caller uses the return
-- value today; the type says so rather than handing back a fake Part.
function SkillVisuals.spawnShockwave(center: Vector3, radius: number, opts: ShockwaveOpts?): BasePart?
	local o            = opts or {}

	-- Purely cosmetic — CanCollide = false, no gameplay reads it — so
	-- unlike spawnBarrier there is no reason for the server to own one.
	-- Drawing it on each client also puts the ring exactly where that
	-- client saw the impact, instead of a replication frame behind.
	if RunService:IsServer() then
		VfxBroadcast.shockwave(center, radius, {
			color            = o.color,
			transparency     = o.transparency,
			lifetimeSec      = o.lifetimeSec,
			cosmeticEffectId = o.cosmeticEffectId,
			yOffset          = o.yOffset,
			drawnLocallyBy   = o.drawnLocallyBy,
		})
		return nil
	end

	local color        = o.color        or SHOCKWAVE_DEFAULT_COLOR
	local transparency = o.transparency or SHOCKWAVE_TRANSPARENCY
	local lifetimeSec  = o.lifetimeSec  or SHOCKWAVE_LIFETIME_SEC
	local yOffset      = o.yOffset      or SHOCKWAVE_Y_OFFSET

	local shockwave = Instance.new("Part")
	shockwave.Name         = "SkillShockwave"
	shockwave.Shape        = Enum.PartType.Cylinder
	shockwave.Size         = Vector3.new(SHOCKWAVE_THICKNESS_STUDS, radius * 2, radius * 2)
	shockwave.CFrame       = CFrame.new(center.X, center.Y + yOffset, center.Z)
		* CFrame.Angles(0, 0, math.pi / 2)
	shockwave.Anchored     = true
	shockwave.CanCollide   = false
	shockwave.Color        = color
	shockwave.Material     = Enum.Material.Neon
	shockwave.Transparency = transparency
	shockwave.Parent       = workspace
	Debris:AddItem(shockwave, lifetimeSec)

	-- On an anchor of its own, not on the ring: the ring is gone after
	-- `lifetimeSec` (0.5 s by default) and would take the sound with it.
	-- The boss slam's sound runs 1.8 s.
	if o.cosmeticEffectId then
		SkillVisuals.spawnEffectAtPoint(shockwave.Position, o.cosmeticEffectId)
	end

	return shockwave
end

-- The stone plume along a barrier's base: three points across the width,
-- centre one sounded, flanks silent.
--
-- Shared by the two ends of a wall's life — it rises out of this and it
-- collapses back into it — so the span and the which-point-is-sounded
-- rule live in one place rather than being re-derived by the crumble
-- controller. Same dust either way: it is the same stone at the same
-- spot, and what distinguishes arriving from collapsing is which way the
-- slab is going, not what the ground does about it.
--
-- Routes per VM through spawnEffectAtPoint, so the server broadcasting a
-- rise and a client drawing its own crumble both work unchanged.
function SkillVisuals.barrierGroundDust(footCFrame: CFrame, size: Vector3)
	local flankOffset = footCFrame.RightVector * (size.X / 2 * BARRIER_RISE_DUST_SPAN)
	SkillVisuals.spawnEffectAtPoint(footCFrame.Position, BARRIER_RISE_EFFECT_ID)
	SkillVisuals.spawnEffectAtPoint(footCFrame.Position + flankOffset, BARRIER_RISE_DUST_EFFECT_ID)
	SkillVisuals.spawnEffectAtPoint(footCFrame.Position - flankOffset, BARRIER_RISE_DUST_EFFECT_ID)
end

-- Anchored, collidable slab standing on the ground. `footCFrame` is the
-- position and facing of the wall's *base* — the slab is raised by half
-- its height so it rests on that point instead of being buried to the
-- waist in it.
--
-- Collides with everything, including the caster. That's deliberate
-- (design call 2026-08-03): a wall you can walk through but the boss
-- can't reads as broken, and being able to box yourself in is what makes
-- placement a decision.
--
-- The one primitive here that stays server-built, and the split is the
-- point: the slab is gameplay — it has to be the same solid object for
-- everyone or it stops the boss on one machine and not another — while
-- the cosmetic overlay hanging off it is not. So the Part is created
-- here and replicates as normal, and the overlay is broadcast so each
-- client attaches its own emitters to its own copy of that Part.
--
-- The slab arrives from below rather than appearing: it is parented
-- already buried, then driven up on a spring (see the rise constants
-- above) with dust boiling off the base the whole way. Collision follows
-- the visual, because it IS the visual — one Part, moved. Nothing walks
-- through a wall that looks like it hasn't finished arriving, and nothing
-- gets blocked by one that looks like it isn't there yet.
function SkillVisuals.spawnBarrier(footCFrame: CFrame, opts: BarrierOpts?): BasePart
	local o           = opts or {}
	local size        = o.size        or BARRIER_DEFAULT_SIZE
	local color       = o.color       or BARRIER_DEFAULT_COLOR
	local lifetimeSec = o.lifetimeSec or BARRIER_DEFAULT_LIFETIME
	local riseSec     = o.riseSec     or BARRIER_RISE_SEC

	local settledCFrame = footCFrame * CFrame.new(0, size.Y / 2, 0)
	-- Buried by a full wall-height, so the top face starts flush with the
	-- ground and the first thing anyone sees is the crown breaking the
	-- surface. World-space offset, not local: footCFrame is a lookAt with
	-- no pitch today, but a sloped one would otherwise burrow the wall
	-- sideways.
	local buriedCFrame = settledCFrame - Vector3.new(0, size.Y, 0)

	local barrier = Instance.new("Part")
	barrier.Name       = "SkillBarrier"
	barrier.Size       = size
	-- Set before parenting. A Part that replicates once at its settled
	-- CFrame and then jumps underground is the pop this rise removes,
	-- reintroduced one frame earlier.
	barrier.CFrame     = if riseSec > 0 then buriedCFrame else settledCFrame
	barrier.Anchored   = true
	barrier.CanCollide = true
	barrier.Color      = color
	barrier.Material   = Enum.Material.Slate
	-- Set before parenting so it replicates with the Instance and every
	-- client can start cracking without a follow-up round trip. A shared
	-- clock, not a per-VM one — see SkillConstants.BARRIER_EXPIRES_AT.
	barrier:SetAttribute(
		SkillConstants.BARRIER_EXPIRES_AT,
		workspace:GetServerTimeNow() + lifetimeSec
	)
	barrier.Parent     = workspace
	-- What each client's BarrierCrumbleController watches. Tagged before
	-- the Debris timer is armed so a zero-lifetime spec can't be reclaimed
	-- by an untagged slab that nobody ever crumbles.
	CollectionService:AddTag(barrier, SkillConstants.BARRIER_TAG)
	Debris:AddItem(barrier, lifetimeSec)

	-- The settle burst, once the slab is actually down. By position rather
	-- than by Instance: an Instance argument that hasn't replicated to a
	-- given client yet arrives as nil, and the barrier is a Part the server
	-- made moments ago. It's anchored and done moving by then, so the foot
	-- is a stable anchor and the race doesn't exist.
	local function playSettle()
		if o.cosmeticEffectId then
			SkillVisuals.spawnEffectAtPoint(footCFrame.Position, o.cosmeticEffectId)
		end
	end

	if riseSec <= 0 then
		playSettle()
		return barrier
	end

	-- Dust across the base, started on the same frame as the tell.
	SkillVisuals.barrierGroundDust(footCFrame, size)

	-- Driven per frame rather than by a TweenService tween: the spring
	-- overshoots and rings, and no EasingStyle exposes those as dials.
	-- Server-side CFrame writes on an anchored Part replicate as ordinary
	-- property changes (unlike ParticleEmitter:Emit), so every client sees
	-- the same climb — provided it doesn't start before they have the
	-- Part, which is what BARRIER_TELL_SEC is for.
	local elapsed = 0
	local connection: RBXScriptConnection? = nil
	connection = RunService.Heartbeat:Connect(function(dt: number)
		-- Debris can reclaim the barrier mid-rise if a spec ever ships a
		-- lifetime shorter than its rise.
		if not barrier.Parent then
			if connection then connection:Disconnect() end
			return
		end

		elapsed += dt

		-- The tell. Buried and still, while the dust kicks up and the Part
		-- finishes replicating to everyone.
		local climbed = elapsed - BARRIER_TELL_SEC
		if climbed <= 0 then return end

		local alpha = math.min(climbed / riseSec, 1)
		if alpha >= 1 then
			barrier.CFrame = settledCFrame
			if connection then connection:Disconnect() end
			playSettle()
			return
		end

		-- riseAlpha is bounded above by 1, so this never extrapolates past
		-- the settled CFrame — the wall cannot rise off the floor.
		barrier.CFrame = buriedCFrame:Lerp(settledCFrame, riseAlpha(alpha))
	end)

	return barrier
end

----------------------------------------------------------------------
-- Telegraph
----------------------------------------------------------------------

-- The rig's root, or nil if it has none — a rig can be destroyed between
-- the server describing the telegraph and a client drawing it.
local function telegraphRoot(rig: Model): BasePart?
	local hrp = rig:FindFirstChild("HumanoidRootPart")
	return if hrp and hrp:IsA("BasePart") then hrp :: BasePart else nil
end

local function renderAoeIndicator(rig: Model, durationSec: number, radiusStuds: number?)
	local root = telegraphRoot(rig)
	if not root then return end

	local radius = radiusStuds or TELEGRAPH_DEFAULT_RADIUS_STUDS
	local center = (root :: BasePart).Position

	local disc = Instance.new("Part")
	disc.Name         = "TelegraphAoeIndicator"
	disc.Shape        = Enum.PartType.Cylinder
	-- A Cylinder's length runs along its local X, so the diameter goes in Y
	-- and Z and the rotation below lays it flat.
	disc.Size         = Vector3.new(TELEGRAPH_DISC_THICKNESS_STUDS, radius * 2, radius * 2)
	disc.CFrame       = CFrame.new(center.X, center.Y + TELEGRAPH_DISC_Y_OFFSET, center.Z)
		* CFrame.Angles(0, 0, math.pi / 2)
	-- Anchored and left where it was drawn: the danger zone is the ground
	-- the attack will land on, not wherever the rig wanders to next.
	disc.Anchored     = true
	disc.CanCollide   = false
	disc.CanQuery     = false
	disc.CanTouch     = false
	disc.CastShadow   = false
	disc.Color        = TELEGRAPH_DISC_COLOR
	disc.Material     = Enum.Material.Neon
	disc.Transparency = TELEGRAPH_DISC_TRANSPARENCY
	disc.Parent       = workspace
	Debris:AddItem(disc, durationSec + TELEGRAPH_CLEANUP_GRACE_SEC)

	local startTime = os.clock()
	local conn: RBXScriptConnection? = nil
	conn = RunService.Heartbeat:Connect(function()
		if not disc.Parent then
			if conn then conn:Disconnect() end
			return
		end
		local elapsed = (os.clock() - startTime) / durationSec
		if elapsed >= 1 then
			if conn then conn:Disconnect() end
			disc:Destroy()
			return
		end
		local freq = TELEGRAPH_PULSE_FREQ_START + elapsed * TELEGRAPH_PULSE_FREQ_GAIN
		disc.Transparency = TELEGRAPH_DISC_PULSE_BASE
			+ TELEGRAPH_DISC_PULSE_AMPLITUDE * math.abs(math.sin(os.clock() * freq))
	end)
end

local function renderChargeGlow(rig: Model, durationSec: number, _radiusStuds: number?)
	local root = telegraphRoot(rig)
	if not root then return end
	local hrp = root :: BasePart

	local glow = Instance.new("Part")
	glow.Name         = "TelegraphChargeGlow"
	glow.Shape        = Enum.PartType.Ball
	glow.Size         = Vector3.one * TELEGRAPH_GLOW_DIAMETER_MIN
	-- Anchored and CFrame-tracked rather than welded, unlike the charge orb
	-- over a player's head: this one grows, and a weld would drag a Part
	-- whose size is being rewritten every frame through the rig's assembly.
	glow.Anchored     = true
	glow.CanCollide   = false
	glow.CanQuery     = false
	glow.CanTouch     = false
	glow.CastShadow   = false
	glow.Material     = Enum.Material.Neon
	glow.Color        = TELEGRAPH_GLOW_COLOR
	glow.Transparency = TELEGRAPH_GLOW_SPAWN_TRANSPARENCY
	glow.CFrame       = hrp.CFrame + Vector3.new(0, TELEGRAPH_GLOW_Y_OFFSET, 0)
	glow.Parent       = workspace
	Debris:AddItem(glow, durationSec + TELEGRAPH_CLEANUP_GRACE_SEC)

	local growth = TELEGRAPH_GLOW_DIAMETER_MAX - TELEGRAPH_GLOW_DIAMETER_MIN
	local startTime = os.clock()
	local conn: RBXScriptConnection? = nil
	conn = RunService.Heartbeat:Connect(function()
		-- `hrp.Parent` as well as the glow's: the rig can be destroyed
		-- mid-windup, and tracking a root that no longer exists leaves the
		-- ball hanging in the air.
		if not glow.Parent or not hrp.Parent then
			if conn then conn:Disconnect() end
			return
		end
		local elapsed = (os.clock() - startTime) / durationSec
		if elapsed >= 1 then
			if conn then conn:Disconnect() end
			glow:Destroy()
			return
		end
		glow.CFrame = hrp.CFrame + Vector3.new(0, TELEGRAPH_GLOW_Y_OFFSET, 0)
		local diameter = TELEGRAPH_GLOW_DIAMETER_MIN
			+ elapsed * growth
			+ TELEGRAPH_GLOW_WOBBLE_STUDS * math.sin(os.clock() * TELEGRAPH_GLOW_WOBBLE_FREQ)
		glow.Size         = Vector3.one * diameter
		glow.Transparency = TELEGRAPH_GLOW_SHIMMER_BASE
			+ TELEGRAPH_GLOW_SHIMMER_AMPLITUDE
			* math.sin(os.clock() * TELEGRAPH_GLOW_SHIMMER_FREQ)
	end)
end

type TelegraphRenderer = (rig: Model, durationSec: number, radiusStuds: number?) -> ()

local TELEGRAPH_RENDERERS: { [string]: TelegraphRenderer } = {
	aoe_indicator = renderAoeIndicator,
	charge_glow   = renderChargeGlow,
}

-- The warning a rig shows while it winds an attack up.
--
-- `style` is the skill's `windupVfx`; an unknown one draws nothing rather
-- than guessing, so a spec can name a style this build has not authored.
-- `durationSec` is the whole window the player has to react in — for an aoe
-- that is the rig's windup *plus* the delivery's own, which the caller adds
-- up because only it knows the delivery. `radiusStuds` is the danger zone
-- and is ignored by styles that don't draw one.
--
-- Routed like every other cosmetic here: described on the server, drawn on
-- each client. The rig crosses the wire as an Instance, which is safe for
-- exactly the reason `playOn` documents — a boss or NPC has existed for far
-- longer than a frame.
function SkillVisuals.spawnTelegraph(
	style: string,
	rig: Model,
	durationSec: number,
	radiusStuds: number?
)
	if RunService:IsServer() then
		VfxBroadcast.telegraph(style, rig, durationSec, radiusStuds)
		return
	end

	local render = TELEGRAPH_RENDERERS[style]
	if not render then return end
	render(rig, durationSec, radiusStuds)
end

return SkillVisuals
