--!strict

----------------------------------------------------------------------
-- EyeLaser (boss pose layer)
----------------------------------------------------------------------
-- The body tell and the picture of the boss's eye laser. It reads the three
-- Laser* attributes on the boss: sight lines while it charges, a white
-- "move now" flash while the aim is locked, then the beams until the server
-- clears the attributes or LaserEndsAt passes.
--
-- `apply` only poses the body. Everything drawn is updated by the layer's own
-- PreRender connection, for two reasons: the eyes' CFrames there include this
-- frame's joints, and the puppet stops calling layers while the boss is
-- frozen or far away, which would leave a beam hanging in the air.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local BrainBody = require(ReplicatedStorage.Shared.Boss.BrainBody)
local EyeLaserRules = require(ReplicatedStorage.Shared.Boss.EyeLaserRules)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local Plants = require(ReplicatedStorage.Shared.Skills.Plants)
local SkillBuffs = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local Settings = require(ReplicatedStorage.Shared.Settings)
local LoopSound = require(ReplicatedStorage.Shared.Vfx.LoopSound)
local ScreenImpact = require(ReplicatedStorage.Shared.Vfx.ScreenImpact)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local makeInert = require(ReplicatedStorage.Shared.Vfx.makeInert)
local spawnEffect = require(ReplicatedStorage.Shared.Vfx.spawnEffect)
local PoseTypes = require(script.Parent.PoseTypes)
local C = require(script.Parent.EyeLaserConstants)

local TAU = 2 * math.pi

-- One stretch of beam: a white-hot core inside a sheath inside a rim.
type Segment = { core: Part, sheath: Part, rim: Part }

type Mark = { part: Part, bornAt: number }

type Laser = {
	firesAt: number,
	endsAt: number,
	aim: Vector3, -- where the beam is drawn
	worldAim: Vector3, -- the published aim, smoothed
	gap: Vector3?, -- the published gap, smoothed; nil until it burns
	ignited: boolean,
	lastScorch: Vector3?,
}

type Posed = {
	weight: number,
	offset: CFrame,
	swell: number,
	-- Advanced only by `apply`, so a held puppet (frozen, far away) starts
	-- the ease-out when it is animated again instead of snapping.
	releasedSec: number,
}

type State = {
	model: Model,
	humanoid: Humanoid?,
	eyes: { BasePart },
	root: BasePart?,
	-- Between the eyes of the unposed body, in the root's frame: where the
	-- server's beam starts.
	restOrigin: Vector3,
	folder: Folder,
	-- Left eye, right eye, then the single beam past the aim.
	segments: { Segment },
	eyeGlows: { Part },
	reticle: Part,
	impact: Part,
	light: PointLight,
	sparks: ParticleEmitter,
	marks: { Mark },
	nextMark: number,
	rayParams: RaycastParams,
	ignore: { Instance },
	soundAt: Attachment?,
	chargeSoundAt: Attachment?,
	chargeThread: thread?,
	loop: Sound?,
	burn: Sound?,
	laser: Laser?,
	-- Set when a burning beam stops, for the fade and the smoulder.
	endedAt: number?,
	-- The last pose drawn for a laser, eased out from once there is none.
	posed: Posed?,
	lastAim: Vector3,
	nextShakeAt: number,
	connection: RBXScriptConnection?,
}

-- ── Config the server runs on ────────────────────────────────────────

local function timing(): (number, number, number)
	local spec: any = (BossConfig.BOSS_TYPES :: any)[BossConfig.DEFAULT_TYPE]
	local skill: any = spec.skills[BossConstants.EYE_LASER_ATTACK]
	local params: any = skill and skill.deliveryParams
	local prep: any = spec.attackPrepSec and spec.attackPrepSec[BossConstants.EYE_LASER_ATTACK]
	return prep or C.FALLBACK_PREP_SEC,
		(params and params.lockSec) or C.FALLBACK_LOCK_SEC,
		(params and params.maxRangeStuds) or C.FALLBACK_MAX_RANGE_STUDS
end

local PREP_SEC, LOCK_SEC, MAX_RANGE_STUDS = timing()

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function lerp(a: number, b: number, x: number): number
	return a + (b - a) * x
end

-- ── Parts ────────────────────────────────────────────────────────────

local function newPart(folder: Folder, shape: Enum.PartType, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Shape = shape
	makeInert(part, true)
	part.Material = material
	part.Color = color
	part.Transparency = 1
	part.Parent = folder
	return part
end

local function newSegment(folder: Folder): Segment
	return {
		core = newPart(folder, Enum.PartType.Cylinder, C.CORE_COLOR, Enum.Material.Neon),
		sheath = newPart(folder, Enum.PartType.Cylinder, C.SHEATH_COLOR, Enum.Material.Neon),
		rim = newPart(folder, Enum.PartType.Cylinder, C.RIM_COLOR, Enum.Material.SmoothPlastic),
	}
end

local function drawLayer(part: Part, from: Vector3, to: Vector3, diameter: number, transparency: number)
	local length = (to - from).Magnitude
	if length < C.MIN_SEGMENT_STUDS or diameter <= 0 then
		part.Transparency = 1
		return
	end
	part.Size = Vector3.new(length, diameter, diameter)
	-- A Cylinder lies along its X axis.
	part.CFrame = CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.pi / 2, 0)
	part.Transparency = transparency
end

local function hideSegment(segment: Segment)
	segment.core.Transparency = 1
	segment.sheath.Transparency = 1
	segment.rim.Transparency = 1
end

local function drawBall(part: Part, at: Vector3, diameter: number, color: Color3, transparency: number)
	part.Size = Vector3.one * diameter
	part.CFrame = CFrame.new(at)
	part.Color = color
	part.Transparency = transparency
end

local function hideImpact(state: State)
	state.impact.Transparency = 1
	state.light.Enabled = false
	state.sparks.Enabled = false
end

-- ── Sound ────────────────────────────────────────────────────────────

local function hasSound(effectId: string): boolean
	local effect = VfxConfig.EFFECTS[effectId]
	return effect ~= nil and effect.sound ~= nil and effect.sound.soundId ~= ""
end

local function play(effectId: string, at: Attachment?, startAtSec: number?)
	local effect = VfxConfig.EFFECTS[effectId]
	if effect and at and at.Parent then
		spawnEffect(effect, at, startAtSec)
	end
end

local function stopChargeSound(state: State)
	if state.chargeThread then
		task.cancel(state.chargeThread)
		state.chargeThread = nil
	end
	if state.chargeSoundAt then
		state.chargeSoundAt:Destroy()
		state.chargeSoundAt = nil
	end
end

-- Started so that it ends on ignition; a late client starts part-way in.
local function startChargeSound(state: State, root: BasePart, left: number)
	stopChargeSound(state)
	if left <= 0 or not hasSound(C.CHARGE_EFFECT_ID) then
		return
	end
	local at = Instance.new("Attachment")
	at.Parent = root
	state.chargeSoundAt = at
	local early = left - C.CHARGE_SOUND_SEC
	if early > 0 then
		state.chargeThread = task.delay(early, function()
			state.chargeThread = nil
			play(C.CHARGE_EFFECT_ID, at)
		end)
	else
		play(C.CHARGE_EFFECT_ID, at, -early)
	end
end

local function loopAt(anchor: BasePart | Attachment, id: string, volume: number, near: number, far: number): Sound?
	if id == "" then
		return nil
	end
	local sound = LoopSound.start(anchor, id, volume)
	sound.RollOffMinDistance = near
	sound.RollOffMaxDistance = far
	return sound
end

-- The hum stays at the boss; the burning rides the impact point.
local function startLoops(state: State)
	state.loop = loopAt(state.soundAt or state.impact, VfxConfig.SFX.bossLaserLoop,
		C.LOOP_VOLUME, C.LOOP_EMITTER_SIZE, C.LOOP_ROLLOFF_MAX_DISTANCE)
	state.burn = loopAt(state.impact, VfxConfig.SFX.bossLaserBurn,
		C.BURN_VOLUME, C.BURN_EMITTER_SIZE, C.BURN_ROLLOFF_MAX_DISTANCE)
end

local function stopLoops(state: State)
	LoopSound.stop(state.loop, C.LOOP_FADE_SEC)
	LoopSound.stop(state.burn, C.LOOP_FADE_SEC)
	state.loop = nil
	state.burn = nil
end

-- ── Geometry ─────────────────────────────────────────────────────────

-- The line the server hits along: from between the unposed eyes through the
-- aim. It is cast from there, not from the drawn eyes, which the pose moves a
-- few studs: cover that stops the damage must stop the picture. The damage is
-- spent at the aim, so the picture ends at the first solid thing, at a shield
-- shell or a plant (`shielded`) before the aim, or on the floor just past or under it. `joint` is where the two
-- eye beams meet (the aim, or the stop if that comes first). `normal` is nil
-- when the beam ends in the air.
local function cast(state: State, aim: Vector3): (Vector3, Vector3, Vector3, Vector3?, boolean)
	local root = state.root :: BasePart
	local origin = root.CFrame:PointToWorldSpace(state.restOrigin)
	local offset = aim - origin
	if offset.Magnitude < C.MIN_SEGMENT_STUDS then
		return origin, aim, aim, nil, false
	end
	local direction = offset.Unit
	local players = Players:GetPlayers()

	table.clear(state.ignore)
	table.insert(state.ignore, state.model)
	for _, hittable in Hittables.collect(players, nil) do
		table.insert(state.ignore, hittable.model)
	end
	for _, player in players do
		if player.Character then
			table.insert(state.ignore, player.Character)
		end
	end
	state.rayParams.FilterDescendantsInstances = state.ignore

	local reach = offset.Magnitude
	local drawn = math.min(reach + C.BEYOND_AIM_STUDS, MAX_RANGE_STUDS)
	local hit = workspace:Raycast(origin, direction * drawn, state.rayParams)
	local length = if hit then hit.Distance else drawn
	local normal: Vector3? = if hit then hit.Normal else nil
	local shielded = false

	local arenaId = Hittables.arenaOfSource(state.model)
	for _, player in players do
		local character = player.Character
		local hrp = CharacterRefs.rootOf(character)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if hrp and humanoid and humanoid.Health > 0 and Arena.idOf(player) == arenaId
			and SkillBuffs.getShield(humanoid) > 0
		then
			local entry = SkillBuffs.shellEntry(origin, direction * math.min(length, reach), hrp.Position, 0)
			if entry then
				length = entry
				shielded = true
				local out = origin + direction * entry - hrp.Position
				normal = if out.Magnitude > 0 then out.Unit else -direction
			end
		end
	end

	local plant, plantEntry = Plants.inTheWay(state.model, origin, direction * math.min(length, reach))
	if plant and plantEntry then
		length = plantEntry
		shielded = true
		local out = origin + direction * plantEntry - plant.hrp.Position
		local level = Vector3.new(out.X, 0, out.Z)
		normal = if level.Magnitude > 0 then level.Unit else -direction
	end

	local finish = origin + direction * length
	if not hit and not shielded then
		local floor = workspace:Raycast(aim, Vector3.new(0, -C.FLOOR_UNDER_AIM_STUDS, 0), state.rayParams)
		if floor then
			finish = floor.Position
			normal = floor.Normal
		end
	end
	local joint = if length < reach then finish else aim
	return origin, joint, finish, normal, shielded
end

-- Where the beam from `eye` leaves it on its way to `toward`.
local function muzzle(eye: BasePart, toward: Vector3): Vector3
	local offset = toward - eye.Position
	if offset.Magnitude < C.MIN_SEGMENT_STUDS then
		return eye.Position
	end
	return eye.Position + offset.Unit * C.EYE_SURFACE_STUDS
end

local function segmentEnds(state: State, index: number, joint: Vector3, finish: Vector3): (Vector3, Vector3, number)
	local eye = state.eyes[index]
	if eye then
		return muzzle(eye, joint), joint, 1
	end
	return joint, finish, C.MERGED_SCALE
end

-- ── Drawing each stage ───────────────────────────────────────────────

local function drawEyeGlows(state: State, toward: Vector3, diameter: number, color: Color3, transparency: number)
	for i, glow in state.eyeGlows do
		drawBall(glow, muzzle(state.eyes[i], toward), diameter, color, transparency)
	end
end

local function drawCharge(state: State, laser: Laser, serverNow: number, reduced: boolean)
	local left = laser.firesAt - serverNow
	local _, joint, finish = cast(state, laser.aim)
	local locked = left <= LOCK_SEC
	local charge = math.clamp(1 - left / PREP_SEC, 0, 1)

	local width = lerp(C.SIGHT_DIAMETER_START, C.SIGHT_DIAMETER_END, charge)
	if locked then
		local snap = math.clamp((LOCK_SEC - left) / C.LOCK_SNAP_SEC, 0, 1)
		width = C.LOCK_DIAMETER * lerp(C.LOCK_SNAP_SCALE, 1, smooth(snap))
		if not reduced then
			width *= 1 + C.LOCK_FLICKER_FRACTION * math.sin(serverNow * C.LOCK_FLICKER_HZ * TAU)
		end
	end

	for i, segment in state.segments do
		local from, to, scale = segmentEnds(state, i, joint, finish)
		segment.core.Color = if locked then C.LOCK_CORE_COLOR else C.SIGHT_COLOR
		drawLayer(segment.core, from, to, width * scale, if locked then 0 else C.SIGHT_TRANSPARENCY)
		if locked then
			segment.sheath.Color = C.LOCK_SHEATH_COLOR
			drawLayer(segment.sheath, from, to, width * scale * C.LOCK_SHEATH_SCALE, C.LOCK_SHEATH_TRANSPARENCY)
		else
			segment.sheath.Transparency = 1
		end
		segment.rim.Transparency = 1
	end

	if locked then
		local shrink = smooth((LOCK_SEC - left) / LOCK_SEC)
		local diameter = lerp(C.RETICLE_FROM_DIAMETER, C.RETICLE_TO_DIAMETER, shrink)
		drawBall(state.reticle, joint, diameter, C.RETICLE_COLOR, C.RETICLE_TRANSPARENCY)
		drawEyeGlows(state, joint, C.EYE_GLOW_LOCK_DIAMETER, C.LOCK_CORE_COLOR, 0)
	else
		drawBall(state.reticle, joint, C.DOT_DIAMETER, C.SIGHT_COLOR, C.DOT_TRANSPARENCY)
		local diameter = C.EYE_GLOW_CHARGE_DIAMETER * smooth(charge)
		drawEyeGlows(state, joint, diameter, C.EYE_GLOW_CHARGE_COLOR, C.EYE_GLOW_TRANSPARENCY)
	end
	hideImpact(state)
end

local function beamWidth(sinceFire: number, clock: number, reduced: boolean): number
	local scale: number
	if sinceFire < C.IGNITE_RISE_SEC then
		scale = (1 + C.IGNITE_OVERSHOOT) * sinceFire / C.IGNITE_RISE_SEC
	else
		scale = 1 + C.IGNITE_OVERSHOOT * (1 - smooth((sinceFire - C.IGNITE_RISE_SEC) / C.IGNITE_SETTLE_SEC))
	end
	if not reduced then
		local wave = math.sin(clock * C.FLICKER_HZ * TAU) + math.sin(clock * C.FLICKER_SECOND_HZ * TAU)
		scale *= 1 + C.FLICKER_FRACTION * wave / 2
	end
	return scale
end

local function drawBeams(state: State, joint: Vector3, finish: Vector3, width: number)
	for i, segment in state.segments do
		local from, to, scale = segmentEnds(state, i, joint, finish)
		local k = width * scale
		segment.core.Color = C.CORE_COLOR
		segment.sheath.Color = C.SHEATH_COLOR
		drawLayer(segment.core, from, to, C.CORE_DIAMETER * k, C.CORE_TRANSPARENCY)
		drawLayer(segment.sheath, from, to, C.SHEATH_DIAMETER * k, C.SHEATH_TRANSPARENCY)
		drawLayer(segment.rim, from, to, C.RIM_DIAMETER * k, C.RIM_TRANSPARENCY)
	end
end

local function scorch(state: State, laser: Laser, position: Vector3, normal: Vector3)
	local last = laser.lastScorch
	if last and (position - last).Magnitude < C.SCORCH_SPACING_STUDS then
		return
	end
	laser.lastScorch = position
	local mark = state.marks[state.nextMark]
	state.nextMark = state.nextMark % #state.marks + 1
	local at = position + normal * C.SCORCH_LIFT_STUDS
	mark.part.CFrame = CFrame.lookAt(at, at + normal) * CFrame.Angles(0, math.pi / 2, 0)
	mark.bornAt = os.clock()
end

local function fadeMarks(state: State, clock: number)
	for _, mark in state.marks do
		local age = clock - mark.bornAt
		local part = mark.part
		if age >= C.SCORCH_LIFE_SEC then
			part.Transparency = 1
		elseif age < C.SCORCH_EMBER_SEC then
			part.Material = Enum.Material.Neon
			part.Color = C.SCORCH_EMBER_COLOR:Lerp(C.SCORCH_CHAR_COLOR, age / C.SCORCH_EMBER_SEC)
			part.Transparency = C.SCORCH_TRANSPARENCY
		else
			part.Material = Enum.Material.SmoothPlastic
			part.Color = C.SCORCH_CHAR_COLOR
			local x = (age - C.SCORCH_EMBER_SEC) / (C.SCORCH_LIFE_SEC - C.SCORCH_EMBER_SEC)
			part.Transparency = lerp(C.SCORCH_TRANSPARENCY, 1, x)
		end
	end
end

local function rumble(state: State, origin: Vector3, finish: Vector3, clock: number)
	if clock < state.nextShakeAt then
		return
	end
	local root = CharacterRefs.rootOf(Players.LocalPlayer.Character)
	if not root then
		return
	end
	local distance = EyeLaserRules.distanceToBeam(origin, finish, root.Position)
	local nearness = 1 - math.clamp((distance - C.SHAKE_FULL_STUDS) / (C.SHAKE_RANGE_STUDS - C.SHAKE_FULL_STUDS), 0, 1)
	if nearness <= 0 then
		return
	end
	state.nextShakeAt = clock + C.SHAKE_INTERVAL_SEC
	-- ScreenImpact is the one writer of the camera offset, and skips itself
	-- under Reduced effects.
	ScreenImpact.play(C.SHAKE_PROFILE, nearness)
end

local function drawFire(state: State, laser: Laser, serverNow: number, clock: number, reduced: boolean)
	local origin, joint, finish, normal, shielded = cast(state, laser.aim)
	local sinceFire = serverNow - laser.firesAt
	drawBeams(state, joint, finish, beamWidth(sinceFire, clock, reduced))
	drawEyeGlows(state, joint, C.EYE_GLOW_FIRE_DIAMETER, C.EYE_GLOW_FIRE_COLOR, C.EYE_GLOW_TRANSPARENCY)
	state.reticle.Transparency = 1

	if normal then
		local pulse = if reduced then 0 else math.sin(clock * C.IMPACT_PULSE_HZ * TAU) * C.IMPACT_PULSE_FRACTION
		drawBall(state.impact, finish, C.IMPACT_DIAMETER * (1 + pulse), C.IMPACT_COLOR, C.IMPACT_TRANSPARENCY)
		-- Front faces out of the surface, which is where the sparks fly.
		state.impact.CFrame = CFrame.lookAt(finish, finish + normal)
		state.light.Enabled = VfxConfig.PERF.allowLights and not reduced
		state.sparks.Rate = C.SPARK_RATE * (if reduced then VfxConfig.PERF.reducedVfxEmitScale else 1)
		state.sparks.Enabled = true
		if not shielded then
			scorch(state, laser, finish, normal)
		end
	else
		hideImpact(state)
		-- The burning sound rides this part.
		state.impact.CFrame = CFrame.new(finish)
	end
	rumble(state, origin, finish, clock)
end

local function hideLaser(state: State)
	for _, segment in state.segments do
		hideSegment(segment)
	end
	for _, glow in state.eyeGlows do
		glow.Transparency = 1
	end
	state.reticle.Transparency = 1
	hideImpact(state)
end

-- The thinning beam, then the smouldering eyes.
local function drawAfter(state: State, endedAt: number, clock: number)
	local age = clock - endedAt
	if age >= C.SMOULDER_SEC then
		state.endedAt = nil
		hideLaser(state)
		return
	end
	local _, joint, finish = cast(state, state.lastAim)
	if age < C.END_FADE_SEC then
		drawBeams(state, joint, finish, 1 - age / C.END_FADE_SEC)
	else
		for _, segment in state.segments do
			hideSegment(segment)
		end
	end
	local x = math.clamp(age / C.SMOULDER_SEC, 0, 1)
	drawEyeGlows(state, joint, C.SMOULDER_DIAMETER * (1 - x), C.SMOULDER_COLOR, lerp(C.EYE_GLOW_TRANSPARENCY, 1, x))
	state.reticle.Transparency = 1
	hideImpact(state)
end

-- ── Following the server ─────────────────────────────────────────────

local function finishLaser(state: State, clock: number)
	local laser = state.laser
	if not laser then
		return
	end
	state.laser = nil
	stopChargeSound(state)
	stopLoops(state)
	if laser.ignited then
		state.endedAt = clock
		play(C.END_EFFECT_ID, state.soundAt)
	else
		hideLaser(state)
	end
end

-- The root and eyes can stream out while the boss's Model stays.
local function bodyInWorld(state: State): boolean
	local root = state.root
	return root ~= nil
		and root:IsDescendantOf(workspace)
		and state.eyes[1]:IsDescendantOf(workspace)
		and state.eyes[2]:IsDescendantOf(workspace)
end

local function dropLaser(state: State)
	state.laser = nil
	state.endedAt = nil
	stopChargeSound(state)
	stopLoops(state)
	hideLaser(state)
end

-- Where to draw the aim: once burning, at its published gap from the chased
-- player as this client sees them (see BossConstants.LASER_GAP_ATTRIBUTE).
local function drawnAim(model: Model, laser: Laser, serverNow: number, dt: number): Vector3
	local userId = model:GetAttribute(BossConstants.LASER_TARGET_ATTRIBUTE)
	local gap = model:GetAttribute(BossConstants.LASER_GAP_ATTRIBUTE)
	local player = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	local root = player and CharacterRefs.rootOf(player.Character)
	if serverNow < laser.firesAt or typeof(gap) ~= "Vector3" or not root then
		laser.gap = nil
		return laser.worldAim
	end
	local last = laser.gap
	local smoothed = if last and (gap - last).Magnitude <= C.AIM_SNAP_STUDS
		then last:Lerp(gap, 1 - math.exp(-C.AIM_SMOOTHING_RATE * dt))
		else gap
	laser.gap = smoothed
	local shift = EyeLaserRules.aimPointFor(root.Position) + smoothed - laser.worldAim
	if shift.Magnitude > C.GAP_MAX_SHIFT_STUDS then
		return laser.worldAim
	end
	return laser.worldAim + shift * math.clamp((serverNow - laser.firesAt) / C.GAP_BLEND_SEC, 0, 1)
end

local function render(state: State, dt: number)
	local model = state.model
	local clock = os.clock()
	local serverNow = workspace:GetServerTimeNow()
	local aim = model:GetAttribute(BossConstants.LASER_AIM_ATTRIBUTE)
	local firesAt = model:GetAttribute(BossConstants.LASER_FIRES_AT_ATTRIBUTE)
	local endsAt = model:GetAttribute(BossConstants.LASER_ENDS_AT_ATTRIBUTE)
	local humanoid = state.humanoid
	local reduced = Settings.isReducedVfx()
	fadeMarks(state, clock)
	if not bodyInWorld(state) then
		dropLaser(state)
		return
	end

	local live = typeof(aim) == "Vector3"
		and typeof(firesAt) == "number"
		and typeof(endsAt) == "number"
		and serverNow < endsAt
		and not model:GetAttribute(SkillConstants.FROZEN_ATTRIBUTE)
		and (humanoid == nil or humanoid.Health > 0)

	if live then
		local published = aim :: Vector3
		local laser = state.laser
		if not laser or laser.firesAt ~= firesAt then
			finishLaser(state, clock)
			local new: Laser = {
				firesAt = firesAt :: number,
				endsAt = endsAt :: number,
				aim = published,
				worldAim = published,
				gap = nil,
				ignited = false,
				lastScorch = nil,
			}
			laser = new
			state.laser = new
			state.endedAt = nil
			local root = CharacterRefs.rootOf(model)
			if root then
				startChargeSound(state, root, new.firesAt - serverNow)
			end
		end
		local current = laser :: Laser
		current.endsAt = endsAt :: number

		local locked = serverNow >= current.firesAt - LOCK_SEC and serverNow < current.firesAt
		if locked or (published - current.worldAim).Magnitude > C.AIM_SNAP_STUDS then
			current.worldAim = published
		else
			current.worldAim = current.worldAim:Lerp(published, 1 - math.exp(-C.AIM_SMOOTHING_RATE * dt))
		end
		current.aim = drawnAim(model, current, serverNow, dt)
		state.lastAim = current.aim

		if serverNow < current.firesAt then
			drawCharge(state, current, serverNow, reduced)
		else
			if not current.ignited then
				current.ignited = true
				startLoops(state)
				if serverNow - current.firesAt <= C.IGNITE_SOUND_MAX_LATE_SEC then
					local id = if hasSound(C.FIRE_EFFECT_ID) then C.FIRE_EFFECT_ID else C.FIRE_FALLBACK_EFFECT_ID
					play(id, state.soundAt)
				end
			end
			drawFire(state, current, serverNow, clock, reduced)
		end
	else
		finishLaser(state, clock)
		local endedAt = state.endedAt
		if endedAt then
			drawAfter(state, endedAt, clock)
		end
	end
end

-- ── The body ─────────────────────────────────────────────────────────

-- Turns the brain part of the way toward `aim`, so the face stares down the beam.
local function stare(pose: PoseTypes.Pose, root: BasePart, aim: Vector3, weight: number)
	local offset = root.CFrame:PointToObjectSpace(aim)
	local flat = math.sqrt(offset.X * offset.X + offset.Z * offset.Z)
	local limit = C.STARE_MAX_RADIANS
	local pitch = math.clamp(math.atan2(offset.Y, flat) * C.STARE_FRACTION, -limit, limit)
	local yaw = math.clamp(math.atan2(-offset.X, -offset.Z) * C.STARE_FRACTION, -limit, limit)
	pose.rootOffset = pose.rootOffset * CFrame.Angles(0, yaw * weight, 0) * CFrame.Angles(pitch * weight, 0, 0)
end

local function drawnPose(pose: PoseTypes.Pose, draw: number)
	pose.lobeScale = pose.lobeScale * Vector3.one:Lerp(C.DRAW_SQUEEZE_SCALE, draw)
	pose.motionScale *= 1 - (1 - C.DRAW_IDLE_MOTION_LEFT) * draw
	pose.synapseGlow = math.max(pose.synapseGlow, draw)
	pose.coreLightScale *= 1 + C.DRAW_CORE_LIGHT_BOOST * draw
	pose.coreLightColor = C.DRAW_TINT
	pose.tint = C.DRAW_TINT
	pose.tintAlpha = math.max(pose.tintAlpha, C.DRAW_TINT_ALPHA * draw)
	pose.neuronRadiusScale *= lerp(1, C.DRAW_NEURON_RADIUS_SCALE, draw)
	pose.neuronSpeedScale *= 1 + C.DRAW_NEURON_SPEED_BOOST * draw
end

local function poseBody(state: State, ctx: PoseTypes.Context, pose: PoseTypes.Pose)
	local laser = state.laser
	local weight = 0
	local offset = CFrame.identity
	local swell = 0

	if laser and ctx.serverNow < laser.firesAt then
		weight = smooth(1 - (laser.firesAt - ctx.serverNow) / C.DRAW_SEC)
		offset = CFrame.new(0, C.DRAW_RISE_STUDS * weight, C.DRAW_BACK_STUDS * weight)
	elseif laser then
		local sinceFire = ctx.serverNow - laser.firesAt
		local kick = (1 - math.clamp(sinceFire / C.KICK_SEC, 0, 1)) ^ 2
		local shudder = Vector3.zero
		if not Settings.isReducedVfx() then
			shudder = Vector3.new(
				math.sin(ctx.clock * C.SHUDDER_HZ * TAU),
				math.sin(ctx.clock * C.SHUDDER_SECOND_HZ * TAU),
				0
			) * C.SHUDDER_STUDS
		end
		weight = 1
		offset = CFrame.new(shudder + Vector3.new(0, C.DRAW_RISE_STUDS, C.FIRE_BACK_STUDS + C.KICK_STUDS * kick))
			* CFrame.Angles(C.KICK_TILT_RADIANS * kick, 0, 0)
		swell = C.FIRE_LOBE_SWELL
	end

	if laser then
		state.posed = { weight = weight, offset = offset, swell = swell, releasedSec = 0 }
	else
		local posed = state.posed
		if not posed then
			return
		end
		posed.releasedSec += ctx.dt
		local left = 1 - smooth(posed.releasedSec / C.RELEASE_SEC)
		if left <= 0 then
			state.posed = nil
			return
		end
		weight = posed.weight * left
		offset = CFrame.identity:Lerp(posed.offset, left)
		swell = posed.swell * left
	end

	if weight <= 0 then
		return
	end
	drawnPose(pose, weight)
	pose.lobeScale = pose.lobeScale * (1 + swell)
	pose.rootOffset = pose.rootOffset * offset
	stare(pose, ctx.root, state.lastAim, weight)
	pose.eyeTarget = state.lastAim
	pose.eyeUnclamped = true
end

-- ── The layer ────────────────────────────────────────────────────────

local layer: PoseTypes.Layer = {
	name = "EyeLaser",

	attach = function(model: Model): any
		local folder = Instance.new("Folder")
		folder.Name = C.FOLDER_NAME
		folder.Parent = workspace

		local eyes: { BasePart } = {}
		for _, name in { BrainBody.Name.LeftEye, BrainBody.Name.RightEye } do
			local eye = BrainBody.find(model, name)
			if eye and eye:IsA("BasePart") then
				table.insert(eyes, eye)
			end
		end

		local impact = newPart(folder, Enum.PartType.Ball, C.IMPACT_COLOR, Enum.Material.Neon)
		local light = Instance.new("PointLight")
		light.Color = C.LIGHT_COLOR
		light.Brightness = C.LIGHT_BRIGHTNESS
		light.Range = C.LIGHT_RANGE_STUDS
		light.Shadows = false
		light.Enabled = false
		light.Parent = impact

		local sparks = Instance.new("ParticleEmitter")
		sparks.Enabled = false
		sparks.EmissionDirection = Enum.NormalId.Front
		sparks.Lifetime = C.SPARK_LIFETIME
		sparks.Speed = C.SPARK_SPEED
		sparks.SpreadAngle = Vector2.one * C.SPARK_SPREAD_DEGREES
		sparks.Acceleration = C.SPARK_GRAVITY
		sparks.Size = C.SPARK_SIZE
		sparks.Color = C.SPARK_COLOR
		sparks.LightEmission = 0
		sparks.Parent = impact

		local marks: { Mark } = {}
		for _ = 1, C.SCORCH_COUNT do
			local part = newPart(folder, Enum.PartType.Cylinder, C.SCORCH_CHAR_COLOR, Enum.Material.SmoothPlastic)
			part.Size = Vector3.new(C.SCORCH_THICKNESS, C.SCORCH_DIAMETER, C.SCORCH_DIAMETER)
			table.insert(marks, { part = part, bornAt = -math.huge })
		end

		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.RespectCanCollide = true
		rayParams.IgnoreWater = true

		local soundAt: Attachment? = nil
		local root = CharacterRefs.rootOf(model)
		if root then
			local attachment = Instance.new("Attachment")
			attachment.Parent = root
			soundAt = attachment
		end

		local restOrigin = Vector3.zero
		if root and #eyes == 2 then
			-- Read before the puppet's first pose.
			restOrigin = root.CFrame:PointToObjectSpace((eyes[1].Position + eyes[2].Position) / 2)
		end

		local state: State = {
			model = model,
			root = root,
			restOrigin = restOrigin,
			humanoid = model:FindFirstChildOfClass("Humanoid"),
			eyes = eyes,
			folder = folder,
			segments = { newSegment(folder), newSegment(folder), newSegment(folder) },
			eyeGlows = {
				newPart(folder, Enum.PartType.Ball, C.EYE_GLOW_CHARGE_COLOR, Enum.Material.Neon),
				newPart(folder, Enum.PartType.Ball, C.EYE_GLOW_CHARGE_COLOR, Enum.Material.Neon),
			},
			reticle = newPart(folder, Enum.PartType.Ball, C.RETICLE_COLOR, Enum.Material.Neon),
			impact = impact,
			light = light,
			sparks = sparks,
			marks = marks,
			nextMark = 1,
			rayParams = rayParams,
			ignore = {},
			soundAt = soundAt,
			chargeSoundAt = nil,
			chargeThread = nil,
			loop = nil,
			burn = nil,
			laser = nil,
			endedAt = nil,
			posed = nil,
			lastAim = Vector3.zero,
			nextShakeAt = 0,
			connection = nil,
		}
		-- The puppet only attaches to a boss whose eyes have arrived.
		if root and #eyes == 2 then
			state.connection = RunService.PreRender:Connect(function(dt: number)
				render(state, dt)
			end)
		end
		return state
	end,

	apply = function(raw: any, ctx: PoseTypes.Context, pose: PoseTypes.Pose)
		-- A dead boss is posed by the death sequence.
		if ctx.alive then
			poseBody(raw :: State, ctx, pose)
		end
	end,

	detach = function(raw: any)
		local state = raw :: State
		-- Empty when attach failed.
		if not state.folder then
			return
		end
		if state.connection then
			state.connection:Disconnect()
		end
		stopChargeSound(state)
		stopLoops(state)
		if state.soundAt then
			state.soundAt:Destroy()
		end
		state.folder:Destroy()
	end,
}

return layer
