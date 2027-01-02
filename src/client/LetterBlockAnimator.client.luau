--!strict

----------------------------------------------------------------------
-- LetterBlockAnimator
----------------------------------------------------------------------
-- Client-only visual animator for floating letter blocks. Bobs the
-- block on a vertical sine and slowly rotates it around its Y axis,
-- per the LetterBlock design (see wiki/systems/LetterBlock.md).
--
-- Hooked to CollectionService tag = LetterBlocks.TAG. Each block
-- gets a random phase offset on track so the arena doesn't bob in
-- unison.
--
-- Also owns the spawn-in intro. The spawner refills the arena the
-- instant a block is consumed, so without an intro a replacement
-- block snaps into existence at full size next to the one the player
-- just shot. The intro scales it up on a Back/Out curve (overshoot,
-- then settle) while fading it in, so a refill reads as arriving
-- rather than teleporting.
--
-- The intro lives here rather than in its own controller because this
-- module already owns each block's transform every frame — a second
-- system writing scale/transparency would fight it (see
-- wiki/concepts/SingleOwnership.md).
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local OrbBody = require(ReplicatedStorage.Shared.LetterBlocks.OrbBody)
local TowConstants = require(ReplicatedStorage.Shared.BlockSpawner.TowConstants)
local WardConstants = require(ReplicatedStorage.Shared.BlockSpawner.WardConstants)
local TowCurve = require(ReplicatedStorage.Shared.BlockSpawner.TowCurve)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local ViewCone = require(ReplicatedStorage.Shared.Vfx.ViewCone)

local NEAR_THRESHOLD_STUDS = 60
local FAR_THRESHOLD_STUDS  = 150
local N_BUCKETS             = 4

-- A block out of the camera's view holds still and its letter is not turned.
-- Moving the blocks was most of this script's cost, and most of them are
-- behind the camera at any moment (wiki/design/performance-plan.md). This is
-- how far a block and its bob may reach from its resting place; a cube's
-- corner is 5.2 studs out, and the rest covers a camera turning in one frame.
local VIEW_RADIUS_STUDS = 8

local BOB_AMPLITUDE_STUDS = 0.5
local BOB_PERIOD_SECONDS = 1.5

-- Was 6 deg/s, which is a full turn per minute -- slow enough that the
-- eye does not register it as motion at all, so a field of blocks read
-- as static scenery.
local ROTATION_DEGREES_PER_SECOND = 28

-- ...and about a tilted axis rather than straight Y. A vertical spin
-- sweeps the same four side faces past the camera forever and keeps the
-- top and bottom permanently hidden; tilting it tumbles the block, so
-- every face takes a turn and the lighting changes across them as it
-- goes. The azimuth of the tilt is rolled per block, for the same
-- reason the bob phase is: a field turning on one shared axis reads as
-- a mechanism.
local SPIN_TILT_DEGREES = 20

local TAU = math.pi * 2
local BOB_FREQUENCY = TAU / BOB_PERIOD_SECONDS
local ROTATION_RADIANS_PER_SECOND = math.rad(ROTATION_DEGREES_PER_SECOND)
local SPIN_TILT_RADIANS = math.rad(SPIN_TILT_DEGREES)

----------------------------------------------------------------------
-- Spawn-in intro tunables
----------------------------------------------------------------------

local INTRO_DURATION_SECONDS = 0.45

-- ±fraction of jitter on the duration. A consumed block triggers one
-- refill, but a joining player can receive a whole arena at once —
-- jittered durations keep that from reading as a single synchronised
-- inflate.
local INTRO_DURATION_JITTER = 0.15

-- Model:ScaleTo rejects zero, and a hair of starting size reads as
-- "materialising" rather than "growing from nothing".
local INTRO_START_SCALE_FRACTION = 0.08

-- Opacity resolves just past the spring's first peak, so the block is
-- solid by the time it is at its biggest and the ring-down reads as
-- weight rather than as the block still arriving.
local INTRO_FADE_FRACTION = 0.45

-- Scale rides a damped harmonic — the spring:
--     y(t) = 1 - e^(-decay*t) * cos(omega*t)
-- y(0) = 0 and y(1) settles on 1, with the first peak overshooting the
-- final scale by INTRO_SPRING_OVERSHOOT before ringing back down.
--
-- Enum.EasingStyle.Back overshoots too, but its magnitude is a fixed
-- engine constant (~10%) and it only crosses the settle point once.
-- Springiness wants both of those as dials, hence the explicit curve.
local INTRO_SPRING_OVERSHOOT = 0.20

-- Half-cycles of the cosine across the intro. 3 gives the shape you
-- want from a spring: overshoot, a shallow dip under, then settle.
-- 1 degenerates to a Back-style single overshoot; 5+ starts to read as
-- rubber rather than weight.
local INTRO_SPRING_HALF_CYCLES = 3

local SPRING_OMEGA = math.pi * INTRO_SPRING_HALF_CYCLES
-- The first peak lands at omega*t = pi, where the envelope has decayed
-- to e^(-decay*pi/omega). Solving that for decay puts the peak exactly
-- on the requested overshoot instead of wherever the math happens to
-- land.
local SPRING_DECAY = -math.log(INTRO_SPRING_OVERSHOOT) * SPRING_OMEGA / math.pi

-- Quad/Out on opacity, which must not overshoot — transparency clamps.
local INTRO_FADE_EASING_STYLE = Enum.EasingStyle.Quad
local INTRO_FADE_EASING_DIRECTION = Enum.EasingDirection.Out

local FULLY_TRANSPARENT = 1
local CUBE_CHILD_NAME = "Cube"

-- After the camera has moved for this frame, so an orb's letter does not
-- trail a fast turn by a frame.
local GLYPH_RENDER_STEP_NAME = "LetterOrbGlyphs"
local GLYPH_RENDER_PRIORITY = Enum.RenderPriority.Camera.Value + 1

local log = Logger.new("LetterBlockAnimator")

local isOrbStyle = LetterBlocks.isOrbStyle()

-- One numeric property to drive from fully transparent back to the
-- value the block replicated in with. Captured per instance so the
-- intro restores authored values instead of assuming zero.
type FadeTarget = {
	instance: any, -- indexed by `property`
	property: string,
	finalValue: number,
}

type Intro = {
	elapsed: number,
	duration: number,
	startScale: number,
	finalScale: number,
	fades: { FadeTarget },
	emitters: { ParticleEmitter },
}

-- One face's border: the stroke that draws it and the frame it is
-- centred on. They move together (see LetterBlocks.applyBorderThickness)
-- so they are cached together.
type BorderTarget = {
	frame: Frame,
	stroke: UIStroke,
}

type State = {
	basePosition: Vector3,
	phaseOffset: number,
	rotation: number,
	spinAxis: Vector3,
	bucket: number,
	intro: Intro?,
	borders: { BorderTarget },
	pixelsPerStud: number,
	borderThickness: number,
	-- The plate an orb's letter is drawn on, and its ball. Nil until found,
	-- and for good on a cube.
	plate: BasePart?,
	body: BasePart?,
}

-- Unit vector SPIN_TILT_DEGREES off vertical, at a random compass
-- bearing. Rolled once at track time so a block's tumble is a stable
-- trait rather than something that rerolls mid-life.
local function randomSpinAxis(): Vector3
	local azimuth = math.random() * TAU
	return Vector3.new(
		math.sin(SPIN_TILT_RADIANS) * math.cos(azimuth),
		math.cos(SPIN_TILT_RADIANS),
		math.sin(SPIN_TILT_RADIANS) * math.sin(azimuth)
	)
end

local trackedBlocks: { [Model]: State } = {}
local connections: { RBXScriptConnection } = {}

local function lerp(from: number, to: number, alpha: number): number
	return from + (to - from) * alpha
end

-- Damped harmonic on [0, 1]. Rises past 1, rings back through it, and
-- lands on ~1. Slightly overshoots 1 at t = 1 by the residual envelope
-- (well under a percent), which settleIntro snaps away.
local function springAlpha(alpha: number): number
	return 1 - math.exp(-SPRING_DECAY * alpha) * math.cos(SPRING_OMEGA * alpha)
end

----------------------------------------------------------------------
-- Intro construction
----------------------------------------------------------------------

local function collectFades(block: Model): { FadeTarget }
	local fades: { FadeTarget } = {}

	-- The letter glyph is a TextLabel per cube face. Stroke fades with
	-- the text; leaving it opaque would draw a black outline around an
	-- invisible letter.
	--
	-- The face border (a UIStroke per SurfaceGui, see LetterBlocks) has
	-- the same failure at block scale: it is not a Transparency the
	-- Cube fade reaches, so an unfaded one draws a full-opacity dark
	-- wireframe box around a block that has not arrived yet.
	for _, descendant in ipairs(block:GetDescendants()) do
		if descendant:IsA("BasePart") then
			-- Every part, not only the cube: an orb is several balls, one
			-- inside the other. Its invisible hitbox lerps 1 -> 1.
			table.insert(fades, {
				instance = descendant,
				property = "Transparency",
				finalValue = descendant.Transparency,
			})
		elseif descendant:IsA("TextLabel") then
			table.insert(fades, {
				instance = descendant,
				property = "TextTransparency",
				finalValue = descendant.TextTransparency,
			})
			table.insert(fades, {
				instance = descendant,
				property = "TextStrokeTransparency",
				finalValue = descendant.TextStrokeTransparency,
			})
		elseif descendant:IsA("UIStroke") then
			table.insert(fades, {
				instance = descendant,
				property = "Transparency",
				finalValue = descendant.Transparency,
			})
		elseif descendant:IsA("Frame") then
			-- The face panel is an opaque plate and would otherwise hang
			-- in the air through the whole intro. Captured rather than
			-- assumed: the border Frame is also a Frame and is authored
			-- fully transparent, so it lerps 1 -> 1 and stays a no-op.
			table.insert(fades, {
				instance = descendant,
				property = "BackgroundTransparency",
				finalValue = descendant.BackgroundTransparency,
			})
		end
	end

	return fades
end

-- The ambient mana emitter is rate-based, so at intro scale it would
-- spit sparkles out of a near-point volume before the block exists.
-- Silence it for the intro and switch it back on at the end.
local function collectEmitters(block: Model): { ParticleEmitter }
	local emitters: { ParticleEmitter } = {}
	for _, descendant in ipairs(block:GetDescendants()) do
		if descendant:IsA("ParticleEmitter") and descendant.Enabled then
			table.insert(emitters, descendant)
			descendant.Enabled = false
		end
	end
	return emitters
end

-- A canvas-pixel stroke shrinks on screen with distance, so a constant
-- one is sub-pixel across most of the arena and flickers as the block
-- tumbles. The animator owns UIStroke.Thickness after spawn and holds
-- the border at a roughly constant width on screen; LetterBlocks sets
-- only the first-frame default.
--
-- Ownership sits here for the same reason the intro does: this module
-- already writes each block's visual state every frame, and a second
-- system driving the same property would fight it
-- (wiki/concepts/SingleOwnership.md).
--
-- Cached at track time rather than walked per frame -- this runs over
-- every block on a rolling schedule, and a GetDescendants per block per
-- frame is exactly the cost the bucketing exists to avoid.
--
-- PixelsPerStud is read once here, while the block is at its settled
-- scale. It must NOT be re-read later: Model:ScaleTo drives it
-- inversely, so sampling it mid-intro would read a value up to 1/
-- INTRO_START_SCALE_FRACTION too large and blow the thickness straight
-- to its ceiling for the length of the intro.
local function collectBorders(block: Model): ({ BorderTarget }, number)
	local borders: { BorderTarget } = {}
	local pixelsPerStud = 0

	local cube = block:FindFirstChild(CUBE_CHILD_NAME)
	if not cube then
		return borders, pixelsPerStud
	end

	for _, surface in ipairs(cube:GetChildren()) do
		if surface:IsA("SurfaceGui") then
			pixelsPerStud = surface.PixelsPerStud
			local frame = surface:FindFirstChild(LetterBlocks.BORDER_FRAME_NAME)
			if frame and frame:IsA("Frame") then
				local stroke = frame:FindFirstChildOfClass("UIStroke")
				if stroke then
					table.insert(borders, { frame = frame, stroke = stroke })
				end
			end
		end
	end

	return borders, pixelsPerStud
end

local function buildIntro(block: Model): Intro?
	-- No cube means no visual to fade; let the block appear as-is
	-- rather than half-animating a malformed prefab.
	local cube = block:FindFirstChild(CUBE_CHILD_NAME)
	if not (cube and cube:IsA("BasePart")) then
		return nil
	end

	local finalScale = block:GetScale()
	local jitter = 1 + (math.random() * 2 - 1) * INTRO_DURATION_JITTER

	return {
		elapsed = 0,
		duration = INTRO_DURATION_SECONDS * jitter,
		startScale = finalScale * INTRO_START_SCALE_FRACTION,
		finalScale = finalScale,
		fades = collectFades(block),
		emitters = collectEmitters(block),
	}
end

local function settleIntro(block: Model, intro: Intro)
	block:ScaleTo(intro.finalScale)
	for _, target in ipairs(intro.fades) do
		(target.instance :: any)[target.property] = target.finalValue
	end
	for _, emitter in ipairs(intro.emitters) do
		emitter.Enabled = true
	end
end

local function applyIntro(block: Model, intro: Intro, alpha: number)
	if alpha >= 1 then
		settleIntro(block, intro)
		return
	end

	-- The spring exceeds 1 by design; clamp only the low end so a
	-- negative sample can never reach ScaleTo, which rejects it.
	local scale = math.max(intro.startScale, lerp(intro.startScale, intro.finalScale, springAlpha(alpha)))
	block:ScaleTo(scale)

	local fadeAlpha = TweenService:GetValue(
		math.min(alpha / INTRO_FADE_FRACTION, 1),
		INTRO_FADE_EASING_STYLE,
		INTRO_FADE_EASING_DIRECTION
	)
	for _, target in ipairs(intro.fades) do
		(target.instance :: any)[target.property] =
			lerp(FULLY_TRANSPARENT, target.finalValue, fadeAlpha)
	end
end

----------------------------------------------------------------------
-- Tracking
----------------------------------------------------------------------

local function track(block: Instance, withIntro: boolean)
	if not block:IsA("Model") then return end
	if trackedBlocks[block] then return end

	-- Before buildIntro: it scales the block down, and collectBorders has
	-- to sample PixelsPerStud at the settled scale.
	local borders, pixelsPerStud = collectBorders(block)

	local intro = if withIntro then buildIntro(block) else nil

	trackedBlocks[block] = {
		basePosition = block:GetPivot().Position,
		phaseOffset = math.random() * BOB_PERIOD_SECONDS,
		rotation = 0,
		spinAxis = randomSpinAxis(),
		bucket = math.random(0, N_BUCKETS - 1),
		intro = intro,
		borders = borders,
		pixelsPerStud = pixelsPerStud,
		-- Deliberately not the spawn default: a sentinel guarantees the
		-- first pass writes, rather than matching by luck and leaving a
		-- block on a thickness nobody computed.
		borderThickness = -1,
		plate = nil,
		body = nil,
	}

	-- Apply frame zero here rather than waiting for the next Heartbeat.
	-- One frame at full size and full opacity is exactly the snap this
	-- intro exists to remove.
	if intro then
		applyIntro(block, intro, 0)
	end
end

local function onRemoved(block: Instance)
	if not block:IsA("Model") then return end
	local state = trackedBlocks[block]
	if not state then return end
	-- Phase C: spawn collect-pop emitter at state.basePosition here.
	trackedBlocks[block] = nil
end

-- The glyph is looked up here and not once in `track`: under streaming a
-- block's tag arrives before its parts, and the parts can leave and come
-- back while the Model stays (seen 2026-12-29: every letter in the arena
-- was missed, and sat off its ball).
local function faceGlyphs()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local cone = ViewCone.ofCamera(camera, VIEW_RADIUS_STUDS)
	for block, state in trackedBlocks do
		if not ViewCone.contains(cone, state.basePosition) then
			continue
		end
		if not (state.plate and state.plate.Parent and state.body and state.body.Parent) then
			state.plate, state.body = OrbBody.find(block)
		end
		if state.plate and state.body then
			OrbBody.faceCamera(state.plate, state.body, camera)
		end
	end
end

local frameCount = 0

local function onHeartbeat(dt: number)
	frameCount = (frameCount + 1) % N_BUCKETS

	local hrp = CharacterRefs.rootOf(Players.LocalPlayer.Character)
	local playerPos: Vector3? = if hrp then hrp.Position else nil

	local camera = workspace.CurrentCamera
	local cone = if camera then ViewCone.ofCamera(camera, VIEW_RADIUS_STUDS) else nil

	local now = os.clock()
	for block, state in pairs(trackedBlocks) do
		if block.Parent then
			state.rotation = (state.rotation + ROTATION_RADIANS_PER_SECOND * dt) % TAU

			-- Border thickness rides the same rolling bucket as the
			-- transform but NOT the same shouldUpdate gate below. That
			-- gate freezes distant blocks, and distant blocks are exactly
			-- the ones whose border is about to disappear -- a block held
			-- still still needs its thickness corrected when the CAMERA
			-- moves toward it.
			--
			-- Camera, not the character: the border's width on screen is
			-- a projection, and the projection is from the camera.
			if camera and state.bucket == frameCount and #state.borders > 0 then
				local thickness = math.round(LetterBlocks.borderThicknessFor(
					(state.basePosition - camera.CFrame.Position).Magnitude,
					state.pixelsPerStud,
					camera.FieldOfView,
					camera.ViewportSize.Y
				))
				-- Rounded and compared before writing. A sub-pixel change
				-- in stroke width is not visible, and skipping it makes a
				-- standing player one comparison per block per bucket
				-- instead of twelve property writes.
				if thickness ~= state.borderThickness then
					state.borderThickness = thickness
					for _, target in ipairs(state.borders) do
						LetterBlocks.applyBorderThickness(target.frame, target.stroke, thickness)
					end
				end
			end

			local intro = state.intro
			if intro then
				intro.elapsed += dt
				local alpha = math.min(intro.elapsed / intro.duration, 1)
				applyIntro(block, intro, alpha)
				if alpha >= 1 then
					state.intro = nil
				end
			end

			-- A block the server is pulling (BlockSpawner's tow) has a base
			-- position that moves. The model's own pivot is rewritten here
			-- every frame, so the server's position cannot be read back
			-- from it; the pool publishes it as an attribute instead. Ease
			-- toward it (it arrives at the network rate, the screen redraws
			-- faster) and, like the intro, opt out of distance culling: a
			-- held-still pivot is very visible on a block that is moving.
			local towPosition = block:GetAttribute(TowConstants.POSITION_ATTRIBUTE)
			local towed = typeof(towPosition) == "Vector3"
			-- A tow with a schedule (hold, then snap) is placed differently in
			-- its two phases. Held, the block follows the published position
			-- (where it began) and trembles, more as the snap nears. Snapping,
			-- it is placed here as a pure function of server time on TowCurve,
			-- from where it was held to the current target, so it arrives at
			-- the published arrive time instead of being smeared by smoothing
			-- a 0.35 s move.
			local trembleOffset = Vector3.zero
			if towed then
				local snapAt = block:GetAttribute(TowConstants.SNAP_AT_ATTRIBUTE)
				local arriveAt = block:GetAttribute(TowConstants.ARRIVE_AT_ATTRIBUTE)
				local from = block:GetAttribute(TowConstants.FROM_ATTRIBUTE)
				local target = block:GetAttribute(TowConstants.TARGET_ATTRIBUTE)
				local scheduled = type(snapAt) == "number" and type(arriveAt) == "number"
					and typeof(from) == "Vector3" and typeof(target) == "Vector3"
				local serverNow = workspace:GetServerTimeNow()
				local pausedAt = block:GetAttribute(TowConstants.PAUSED_AT_ATTRIBUTE)
				if type(pausedAt) == "number" then
					serverNow = math.min(serverNow, pausedAt)
				end
				if scheduled and serverNow >= snapAt then
					state.basePosition = TowCurve.position(from :: any, target :: any, serverNow, snapAt :: any, arriveAt :: any)
				else
					state.basePosition = state.basePosition:Lerp(
						towPosition :: Vector3,
						1 - math.exp(-TowConstants.FOLLOW_RATE_PER_SEC * dt)
					)
					local beganAt = block:GetAttribute(TowConstants.BEGAN_AT_ATTRIBUTE)
					if scheduled and type(beganAt) == "number" and (snapAt :: any) > beganAt then
						local progress = math.clamp((serverNow - beganAt) / ((snapAt :: any) - beganAt), 0, 1)
						local amplitude = lerp(
							TowConstants.TREMBLE_STUDS_START, TowConstants.TREMBLE_STUDS_END, progress
						)
						local phase = (now + state.phaseOffset) * TowConstants.TREMBLE_HZ * TAU
						local ratios = TowConstants.TREMBLE_AXIS_RATIOS
						trembleOffset = Vector3.new(
							math.sin(phase * ratios.X),
							math.sin(phase * ratios.Y),
							math.sin(phase * ratios.Z)
						) * amplitude
					end
				end
			end

			-- A ward letter circles the boss: same rule, its own attribute.
			local wardPosition = block:GetAttribute(WardConstants.POSITION_ATTRIBUTE)
			local warding = typeof(wardPosition) == "Vector3"
			if warding then
				state.basePosition = state.basePosition:Lerp(
					wardPosition :: Vector3,
					1 - math.exp(-WardConstants.FOLLOW_RATE_PER_SEC * dt)
				)
			end

			local shouldUpdate: boolean
			if intro or towed or warding then
				-- Distance culling holds a block's pivot still for whole
				-- frames. That is invisible on a settled block and very
				-- visible on one mid-pop, so the intro opts out.
				shouldUpdate = true
			elseif cone and not ViewCone.contains(cone, state.basePosition) then
				shouldUpdate = false
			elseif playerPos then
				local dist = (state.basePosition - playerPos).Magnitude
				if dist > FAR_THRESHOLD_STUDS then
					shouldUpdate = false
				elseif dist > NEAR_THRESHOLD_STUDS then
					shouldUpdate = state.bucket == frameCount
				else
					shouldUpdate = true
				end
			else
				shouldUpdate = true
			end

			if shouldUpdate then
				local bobOffset = math.sin((now + state.phaseOffset) * BOB_FREQUENCY) * BOB_AMPLITUDE_STUDS
				-- An orb does not tumble: its rotation belongs to
				-- OrbBody.faceCamera, which keeps it parallel to the screen.
				local turn = if isOrbStyle
					then block:GetPivot().Rotation
					else CFrame.fromAxisAngle(state.spinAxis, state.rotation)
				block:PivotTo(
					turn + state.basePosition + Vector3.new(0, bobOffset, 0) + trembleOffset
				)
			end
		else
			trackedBlocks[block] = nil
		end
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local glyphsBound = false

local function enable()
	if #connections > 0 then
		return
	end

	-- Blocks already present when this script starts are part of a settled
	-- arena, not an arrival — introing them would inflate the whole field
	-- in the player's face on join.
	for _, block in ipairs(CollectionService:GetTagged(LetterBlocks.TAG)) do
		track(block, false)
	end

	table.insert(connections, CollectionService:GetInstanceAddedSignal(LetterBlocks.TAG):Connect(function(block: Instance)
		track(block, true)
	end))
	table.insert(connections, CollectionService:GetInstanceRemovedSignal(LetterBlocks.TAG):Connect(onRemoved))

	if isOrbStyle then
		RunService:BindToRenderStep(GLYPH_RENDER_STEP_NAME, GLYPH_RENDER_PRIORITY, faceGlyphs)
		glyphsBound = true
	end
	table.insert(connections, RunService.Heartbeat:Connect(onHeartbeat))
end

-- Reversible. Blocks hang still where they are, any intro finished. They stay
-- tracked: a fresh `track` would take a mid-bob pivot as the resting place.
local function disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if glyphsBound then
		RunService:UnbindFromRenderStep(GLYPH_RENDER_STEP_NAME)
		glyphsBound = false
	end
	for block, state in trackedBlocks do
		if state.intro then
			settleIntro(block, state.intro)
			state.intro = nil
		end
	end
end

local function destroy()
	disable()
	-- Back to rest, for whoever tracks them next.
	for block, state in trackedBlocks do
		if block.Parent then
			block:PivotTo(CFrame.new(state.basePosition))
		end
	end
	table.clear(trackedBlocks)
end

enable()
script.Destroying:Connect(destroy)

log:info("LetterBlockAnimator started")
