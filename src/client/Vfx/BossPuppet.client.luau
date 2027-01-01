--!strict

----------------------------------------------------------------------
-- BossPuppet
----------------------------------------------------------------------
-- Animates a boss's body on this client (wiki/design/boss-movement.md).
-- The server owns where the boss is and which way it faces; this script
-- only writes the body's Motor6D.Transform values, the lobes' mesh Scale,
-- the core light and synapse beams, and everything BrainDress builds (the
-- folds, face, cap and outline this client adds to the server's skeleton), and
-- the health bar's StudsOffsetWorldSpace, which keeps it over a leaping body,
-- and its name text, which is in this player's language.
-- None of that replicates, so the motion costs nothing on the network and
-- cannot fight the server.
--
-- Single ownership (wiki/concepts/SingleOwnership.md): nothing else writes
-- any of those.
--
-- Base motion (stage 11a):
--   idle    hover bob, breathing lobes, pulsing core, orbiting neurons,
--           eyes on the nearest player
--   moving  leans into its travel, bobs faster, the stem trails behind
--   hit     a wobble that grows with the damage, a white flash, the lobes
--           flinch open
--   frozen  every joint holds its pose
--   dead    no motion of its own: carried from whatever pose it was in into
--           Ceremony's death; one in mid-leap falls meanwhile
--
-- Washes of colour over the body (the hit flash, a tell's tint, a burn's
-- glow) are drawn as the fill of the outline Highlights: a part shows only
-- the nearest Highlight above it, so one put on the whole boss would not be
-- seen. The white face takes only the hit flash, or a tint would hide it.
--
-- Pose layers (BossPoses/): Telegraph (11b), EyeLaser, Exposed (11c) and
-- Ceremony (11d) each add to a neutral Pose every frame (see BossPoses/PoseTypes); the
-- puppet draws the base motion plus that Pose.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local BrainBody = require(ReplicatedStorage.Shared.Boss.BrainBody)
local BrainDress = require(script.Parent.BrainDress)
local C = require(ReplicatedStorage.Shared.Boss.BossPuppetConstants)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local InfernoVfx = require(ReplicatedStorage.Shared.Vfx.StatusVisuals.InfernoVfx)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local DeathMotionConstants = require(script.Parent.BossPoses.DeathMotionConstants)
local PoseTypes = require(script.Parent.BossPoses.PoseTypes)

-- Applied in this order; a later layer may override an earlier one.
local LAYERS: { PoseTypes.Layer } = {
	require(script.Parent.BossPoses.Telegraph) :: PoseTypes.Layer,
	require(script.Parent.BossPoses.EyeLaser) :: PoseTypes.Layer,
	require(script.Parent.BossPoses.Exposed) :: PoseTypes.Layer,
	require(script.Parent.BossPoses.Ceremony) :: PoseTypes.Layer,
}

local log = Logger.new("BossPuppet")

local TAU = 2 * math.pi
local J = BrainBody.Joint

type Puppet = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	joints: { [string]: Motor6D },
	neurons: { Motor6D },
	dress: BrainDress.Dress,
	-- The lobe scale the folds were last drawn at.
	foldScale: Vector3,
	-- And the eyelids.
	eyesShut: number,
	coreLight: PointLight?,
	coreLightColor: Color3,
	synapses: { { beam: Beam, width: number } },
	layerStates: { any },
	pose: PoseTypes.Pose,
	flashUntil: number,
	seed: number,
	bobPhase: number,
	neuronPhase: number,
	pitch: number,
	roll: number,
	wobble: number,
	wobbleVelocity: number,
	lastHealthFraction: number,
	eyeLook: { [string]: CFrame },
	-- The root joint as last posed, in the air by airOffset.
	rootPose: CFrame,
	airOffset: Vector3,
	-- Where that put the body (world): the root's place plus airOffset.
	bodyAt: Vector3,
	label: BillboardGui?,
	-- Where each joint was when it died, how big the lobes were, and when that
	-- was. The root joint without airOffset.
	lastPose: { [string]: CFrame }?,
	lobeScale: Vector3,
	lastLobeScale: Vector3,
	diedAt: number,
	connections: { RBXScriptConnection },
}

local puppets: { [Model]: Puppet } = {}
local connections: { RBXScriptConnection } = {}

-- Exponential approach of `current` toward `goal` over `dt`.
local function approach(current: number, goal: number, dt: number): number
	return goal + (current - goal) * math.exp(-C.SMOOTHING_RATE * dt)
end

local function findJoints(model: Model): ({ [string]: Motor6D }, { Motor6D })
	local joints: { [string]: Motor6D } = {}
	local neurons: { Motor6D } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") then
			if string.sub(d.Name, 1, #BrainBody.NEURON_JOINT_PREFIX) == BrainBody.NEURON_JOINT_PREFIX then
				table.insert(neurons, d)
			else
				joints[d.Name] = d
			end
		end
	end
	table.sort(neurons, function(a, b)
		return a.Name < b.Name
	end)
	return joints, neurons
end

-- Every joint the puppet drives must be there before it starts: with
-- streaming the body can arrive a part at a time.
local function hasAllJoints(joints: { [string]: Motor6D }, neurons: { Motor6D }): boolean
	for _, name in J do
		if not joints[name] then
			return false
		end
	end
	return #neurons == BrainBody.NEURON_COUNT
end

local function healthFraction(humanoid: Humanoid): number
	return humanoid.Health / math.max(humanoid.MaxHealth, 1)
end

-- A hit is a fall in the health fraction, not in hit points: a rescale of the
-- boss moves Health and MaxHealth together and must not flinch. Called
-- deferred, so both of its writes have landed.
local function onHealthChanged(puppet: Puppet)
	local fraction = healthFraction(puppet.humanoid)
	local lost = (puppet.lastHealthFraction - fraction) * puppet.humanoid.MaxHealth
	puppet.lastHealthFraction = fraction
	if lost < C.MIN_HIT_DAMAGE then
		return
	end
	local strength = math.min(lost / C.WOBBLE_FULL_DAMAGE, 1)
	puppet.wobbleVelocity += C.WOBBLE_KICK * C.WOBBLE_STIFFNESS ^ 0.5 * strength
	puppet.flashUntil = os.clock() + C.HIT_FLASH_SEC
end

local function untrack(model: Model)
	local puppet = puppets[model]
	if not puppet then
		return
	end
	puppets[model] = nil
	for _, connection in puppet.connections do
		connection:Disconnect()
	end
	BrainDress.destroy(puppet.dress)
	for i, layer in LAYERS do
		local ok, err = pcall(layer.detach, puppet.layerStates[i])
		if not ok then
			log:warn("Pose layer " .. layer.name .. " failed to detach: " .. tostring(err))
		end
	end
end

-- Undoes what `step` wrote, so a later `track` reads the authored values.
local function restoreBody(puppet: Puppet)
	for _, motor in puppet.joints do
		motor.Transform = CFrame.identity
	end
	for _, motor in puppet.neurons do
		motor.Transform = CFrame.identity
	end
	for _, synapse in puppet.synapses do
		synapse.beam.Width0 = synapse.width
		synapse.beam.Width1 = synapse.width
	end
	if puppet.coreLight then
		puppet.coreLight.Color = puppet.coreLightColor
	end
	if puppet.label then
		puppet.label.StudsOffsetWorldSpace = Vector3.zero
	end
end

local function track(model: Model)
	if puppets[model] or not model:IsA("Model") then
		return
	end
	if model:GetAttribute(BrainBody.BODY_ATTRIBUTE) ~= BrainBody.BODY_NAME then
		return
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = CharacterRefs.rootOf(model)
	if not humanoid or not root then
		return
	end
	local joints, neurons = findJoints(model)
	if not hasAllJoints(joints, neurons) then
		return
	end

	-- Last of the checks: nil means part of the body is still on its way.
	local dress = BrainDress.build(model)
	if not dress then
		return
	end

	local core = BrainBody.find(model, BrainBody.Name.Core)
	local found = core and core:FindFirstChild(BrainBody.CORE_LIGHT_NAME)
	local coreLight: PointLight? = if found and found:IsA("PointLight") then found else nil
	local synapses = {}
	for _, motor in neurons do
		local neuron = motor.Part1
		local beam = neuron and neuron:FindFirstChildOfClass("Beam")
		if beam then
			table.insert(synapses, { beam = beam, width = beam.Width0 })
		end
	end

	local label = root:FindFirstChild(BossConstants.LABEL_NAME)
	local nameText = label and label:FindFirstChildWhichIsA("TextLabel", true)
	if nameText then
		nameText.Text = Locale.text(BossConstants.LABEL_TEXT)
	end
	local puppet: Puppet = {
		model = model,
		humanoid = humanoid,
		root = root,
		joints = joints,
		neurons = neurons,
		dress = dress,
		foldScale = Vector3.one,
		eyesShut = 0,
		coreLight = coreLight,
		coreLightColor = if coreLight then coreLight.Color else Color3.new(1, 1, 1),
		synapses = synapses,
		layerStates = {},
		pose = PoseTypes.neutral(),
		flashUntil = 0,
		seed = math.random() * TAU,
		bobPhase = 0,
		neuronPhase = 0,
		pitch = 0,
		roll = 0,
		wobble = 0,
		wobbleVelocity = 0,
		lastHealthFraction = healthFraction(humanoid),
		eyeLook = {},
		rootPose = CFrame.identity,
		airOffset = Vector3.zero,
		bodyAt = root.Position,
		label = if label and label:IsA("BillboardGui") then label else nil,
		lastPose = nil,
		lobeScale = Vector3.one,
		lastLobeScale = Vector3.one,
		diedAt = 0,
		connections = {},
	}
	table.insert(puppet.connections, humanoid.HealthChanged:Connect(function()
		task.defer(onHealthChanged, puppet)
	end))
	table.insert(puppet.connections, model:GetAttributeChangedSignal(BrainBody.COLOR_ATTRIBUTE):Connect(function()
		local color = model:GetAttribute(BrainBody.COLOR_ATTRIBUTE)
		if typeof(color) == "Color3" then
			BrainDress.paint(dress, color)
		end
	end))
	table.insert(puppet.connections, model.AncestryChanged:Connect(function(_, parent)
		if not parent then
			untrack(model)
		end
	end))
	for i, layer in LAYERS do
		local ok, result = pcall(layer.attach, model)
		puppet.layerStates[i] = if ok then result else {}
		if not ok then
			log:warn("Pose layer " .. layer.name .. " failed to attach: " .. tostring(result))
		end
	end
	puppets[model] = puppet
	log:info("Animating boss body on " .. model:GetFullName())
end

-- The nearest living player character to `from`, within range.
local function nearestCharacter(from: Vector3): Vector3?
	local best: Vector3? = nil
	local bestDistance = C.EYE_LOOK_RANGE
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local hrp = CharacterRefs.rootOf(character)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if hrp and humanoid and humanoid.Health > 0 then
			local distance = (hrp.Position - from).Magnitude
			if distance < bestDistance then
				bestDistance = distance
				best = hrp.Position
			end
		end
	end
	return best
end

-- Turns an eye toward `target` (world space), clamped unless told not to,
-- smoothed, then turned by `offset`.
local function aimEye(puppet: Puppet, jointName: string, target: Vector3?, unclamped: boolean, offset: CFrame, dt: number)
	local motor = puppet.joints[jointName]
	local goal = CFrame.identity
	local eye = motor.Part1
	local brain = motor.Part0
	if target and eye and brain then
		local direction = brain.CFrame:VectorToObjectSpace(target - eye.Position)
		if direction.Magnitude > 0 then
			local look = CFrame.lookAt(Vector3.zero, direction.Unit)
			local angle = math.acos(math.clamp(-direction.Unit.Z, -1, 1))
			local fraction = if not unclamped and angle > C.EYE_MAX_RADIANS then C.EYE_MAX_RADIANS / angle else 1
			goal = CFrame.identity:Lerp(look, fraction)
		end
	end
	local current = puppet.eyeLook[jointName] or CFrame.identity
	local alpha = 1 - math.exp(-C.SMOOTHING_RATE * dt)
	local nextLook = current:Lerp(goal, alpha)
	puppet.eyeLook[jointName] = nextLook
	motor.Transform = nextLook * offset
end

-- Keeps the folds on the surface of a lobe drawn at `scale`: each is moved
-- and stretched by its mesh, which costs no physics, unlike its weld.
local function scaleFolds(puppet: Puppet, scale: Vector3)
	if (scale - puppet.foldScale).Magnitude < C.FOLD_SCALE_STEP then
		return
	end
	puppet.foldScale = scale
	local stretch = scale - Vector3.one
	for _, fold in puppet.dress.folds do
		local rotation = fold.rotation
		fold.mesh.Offset = rotation:VectorToObjectSpace(fold.offset * stretch)
		fold.mesh.Scale = Vector3.new(
			(rotation.XVector * scale).Magnitude,
			(rotation.YVector * scale).Magnitude,
			(rotation.ZVector * scale).Magnitude
		)
	end
end

-- How see-through the hit flash is this frame (1 = no flash).
local function flashTransparency(puppet: Puppet, clock: number): number
	local left = math.max(puppet.flashUntil - clock, 0)
	return 1 - (1 - C.HIT_FLASH_TRANSPARENCY) * left / C.HIT_FLASH_SEC
end

-- The wash of colour over the body between hits, strongest claim first: a
-- pose layer's tint, then the glow of a burn.
local function bodyWash(puppet: Puppet, pose: PoseTypes.Pose): (Color3, number)
	if pose.tint and pose.tintAlpha > 0 then
		return pose.tint, 1 - math.clamp(pose.tintAlpha, 0, 1)
	end
	local burn = puppet.model:FindFirstChild(InfernoVfx.HIGHLIGHT_NAME)
	if burn and burn:IsA("Highlight") then
		return burn.FillColor, burn.FillTransparency
	end
	return C.HIT_FLASH_COLOR, 1
end

local function resetPose(pose: PoseTypes.Pose)
	local neutral = PoseTypes.neutral() :: any
	local target = pose :: any
	for key in target do
		target[key] = nil
	end
	for key, value in neutral do
		target[key] = value
	end
end

local function keepLastPose(puppet: Puppet, now: number)
	local kept = {}
	for name, motor in puppet.joints do
		kept[name] = motor.Transform
	end
	kept[J.Root] = puppet.rootPose
	puppet.lastPose = kept
	puppet.lastLobeScale = puppet.lobeScale
	puppet.diedAt = now
end

-- Puts the body `offset` (world) from the root, and its health bar with it.
local function setAir(puppet: Puppet, offset: Vector3)
	puppet.airOffset = puppet.root.CFrame:VectorToObjectSpace(offset)
	puppet.bodyAt = puppet.root.Position + offset
	local label = puppet.label
	if label and label.StudsOffsetWorldSpace ~= offset then
		label.StudsOffsetWorldSpace = offset
	end
end

-- Nothing holds the body up any more: it falls to where the server has it.
local function fallToRoot(puppet: Puppet, dt: number)
	local gap = puppet.bodyAt - puppet.root.Position
	local left = gap.Magnitude - C.FALL_SPEED * dt
	setAir(puppet, if left > 0 then gap.Unit * left else Vector3.zero)
end

-- It can die mid-lunge: the body is carried into its death, not snapped.
local function easeFromLastPose(puppet: Puppet, lastPose: { [string]: CFrame }, now: number)
	local k = (now - puppet.diedAt) / DeathMotionConstants.CARRY_SEC
	if k >= 1 then
		return
	end
	for name, motor in puppet.joints do
		if name ~= J.Root then
			motor.Transform = lastPose[name]:Lerp(motor.Transform, k)
		end
	end
	puppet.joints[J.Root].Transform = CFrame.new(puppet.airOffset) * lastPose[J.Root]:Lerp(puppet.rootPose, k)
end

local function step(puppet: Puppet, dt: number, now: number, serverNow: number, camera: Camera?)
	local model = puppet.model
	local alive = puppet.humanoid.Health > 0
	if alive and model:GetAttribute(SkillConstants.FROZEN_ATTRIBUTE) then
		-- Every joint holds its pose, but ice does not fly.
		fallToRoot(puppet, dt)
		puppet.joints[J.Root].Transform = CFrame.new(puppet.airOffset) * puppet.rootPose
		return
	end
	local root = puppet.root
	if camera and (camera.CFrame.Position - root.Position).Magnitude > C.MAX_ANIMATE_DISTANCE then
		return
	end

	-- Travel, in the boss's own frame (-Z is forward).
	local velocity = root.AssemblyLinearVelocity
	local flat = Vector3.new(velocity.X, 0, velocity.Z)
	local localVelocity = root.CFrame:VectorToObjectSpace(flat)
	local speed = flat.Magnitude

	-- Let the layers pose the body for this frame.
	local pose = puppet.pose
	resetPose(pose)
	local state = model:GetAttribute("CurrentState")
	local ctx: PoseTypes.Context = {
		model = model,
		root = root,
		humanoid = puppet.humanoid,
		dt = dt,
		clock = now,
		serverNow = serverNow,
		speed = speed,
		state = if typeof(state) == "string" then state else nil,
		alive = alive,
	}
	for i, layer in LAYERS do
		local ok, err = pcall(layer.apply, puppet.layerStates[i], ctx, pose)
		if not ok then
			log:warnThrottled("layer:" .. layer.name, C.LAYER_ERROR_LOG_SEC, "Pose layer " .. layer.name .. " failed: " .. tostring(err))
		end
	end
	if pose.bodyGone then
		BrainDress.hide(puppet.dress)
		return
	end
	if not alive and not puppet.lastPose then
		keepLastPose(puppet, now)
	end
	-- A dead boss does no idle motion; only the layers move it.
	local motion = if alive then pose.motionScale else 0

	local pitchGoal = math.clamp(localVelocity.Z * C.LEAN_RADIANS_PER_SPEED, -C.LEAN_MAX_RADIANS, C.LEAN_MAX_RADIANS)
	local rollGoal = math.clamp(-localVelocity.X * C.LEAN_RADIANS_PER_SPEED, -C.LEAN_MAX_RADIANS, C.LEAN_MAX_RADIANS)
	puppet.pitch = approach(puppet.pitch, pitchGoal * motion, dt)
	puppet.roll = approach(puppet.roll, rollGoal * motion, dt)

	-- Hit spring: x'' = -k x - c x'.
	local accel = -C.WOBBLE_STIFFNESS * puppet.wobble - C.WOBBLE_DAMPING * puppet.wobbleVelocity
	puppet.wobbleVelocity += accel * dt
	puppet.wobble += puppet.wobbleVelocity * dt
	local w = puppet.wobble

	puppet.bobPhase += (C.HOVER_BOB_HZ + speed * C.HOVER_BOB_HZ_PER_SPEED) * TAU * dt
	local hover = C.HOVER_LIFT + math.sin(puppet.bobPhase) * C.HOVER_BOB_AMPLITUDE * motion
	local t = now + puppet.seed

	local j = puppet.joints
	if alive then
		setAir(puppet, root.CFrame:VectorToWorldSpace(pose.airOffset))
	else
		fallToRoot(puppet, dt)
	end
	puppet.rootPose = CFrame.new(0, hover, 0)
		* CFrame.Angles(puppet.pitch + w * C.WOBBLE_TILT_RADIANS, 0, puppet.roll)
		* pose.rootOffset
	j[J.Root].Transform = CFrame.new(puppet.airOffset) * puppet.rootPose

	-- Lobes: the layers' opening plus a flinch on a hit (outward half only).
	local open = pose.lobeOpen + math.max(w, 0) * C.WOBBLE_LOBE_FLINCH_RADIANS
	j[J.LeftLobe].Transform = CFrame.Angles(0, 0, open)
	j[J.RightLobe].Transform = CFrame.Angles(0, 0, -open)

	-- Breathing plus the squash of a hit, times the layers' scale.
	local breath = 1 + math.sin(t * C.BREATH_HZ * TAU) * C.BREATH_SCALE * motion
	local squash = w * C.WOBBLE_SQUASH
	local lobeScale = pose.lobeScale
	if puppet.lastPose then
		lobeScale = puppet.lastLobeScale:Lerp(lobeScale, math.min((now - puppet.diedAt) / DeathMotionConstants.CARRY_SEC, 1))
	end
	puppet.lobeScale = lobeScale
	local scale = Vector3.new(breath * (1 + squash / 2), breath * (1 - squash), breath * (1 + squash / 2)) * lobeScale
	for _, entry in puppet.dress.lobeMeshes do
		entry.mesh.Scale = entry.base * scale
	end
	scaleFolds(puppet, scale)

	-- The face stays on the front of the lobes, and the cap on top of them;
	-- as the lobes fall open or collapse the cap comes to rest on the core.
	j[J.Face].Transform = CFrame.new(0, 0, -C.FACE_DEPTH * (scale.Z - 1))
	local capLift = C.CAP_HEIGHT * (scale.Y - 1) - C.CAP_SINK_PER_RADIAN * math.max(open, 0)
	j[J.Cap].Transform = CFrame.new(0, math.max(capLift, -C.CAP_MAX_SINK) + pose.capLift, 0)

	-- The stem trails the lean and sways.
	local sway = math.sin(t * C.STEM_SWAY_HZ * TAU) * C.STEM_SWAY_RADIANS * motion
	j[J.Stem].Transform = CFrame.Angles(-puppet.pitch * C.STEM_TRAIL, 0, -puppet.roll * C.STEM_TRAIL + sway) * pose.stemOffset

	local target = pose.eyeTarget or nearestCharacter(root.Position)
	aimEye(puppet, J.LeftEye, target, pose.eyeUnclamped, pose.eyeOffset, dt)
	aimEye(puppet, J.RightEye, target, pose.eyeUnclamped, pose.eyeOffset, dt)

	if puppet.lastPose then
		easeFromLastPose(puppet, puppet.lastPose, now)
	end

	if pose.eyesShut ~= puppet.eyesShut then
		puppet.eyesShut = pose.eyesShut
		BrainDress.setEyesShut(puppet.dress, pose.eyesShut)
	end

	puppet.neuronPhase += C.NEURON_ORBIT_HZ * TAU * pose.neuronSpeedScale * dt
	local radius = C.NEURON_ORBIT_RADIUS * pose.neuronRadiusScale
	for i, motor in puppet.neurons do
		local angle = puppet.neuronPhase + (i - 1) * TAU / #puppet.neurons
		local y = C.NEURON_HEIGHT + pose.neuronHeightOffset + math.sin(t * C.NEURON_BOB_HZ * TAU + i) * C.NEURON_BOB_STUDS
		motor.Transform = CFrame.new(math.cos(angle) * radius, y, math.sin(angle) * radius)
	end
	local glow = math.clamp(pose.synapseGlow, 0, 1)
	for _, synapse in puppet.synapses do
		local width = synapse.width * (1 + glow * C.SYNAPSE_GLOW_WIDTH)
		synapse.beam.Width0 = width
		synapse.beam.Width1 = width
		synapse.beam.Transparency = NumberSequence.new(C.SYNAPSE_REST_TRANSPARENCY * (1 - glow))
	end

	local light = puppet.coreLight
	if light then
		local pulse = (math.sin(t * C.CORE_PULSE_HZ * TAU) + 1) / 2
		light.Brightness = (C.CORE_LIGHT_MIN + (C.CORE_LIGHT_MAX - C.CORE_LIGHT_MIN) * pulse) * pose.coreLightScale
		light.Color = pose.coreLightColor or puppet.coreLightColor
	end

	local bodyOutline, faceOutline = puppet.dress.bodyOutline, puppet.dress.faceOutline
	local flash = flashTransparency(puppet, os.clock())
	faceOutline.FillColor = C.HIT_FLASH_COLOR
	faceOutline.FillTransparency = flash
	if flash < 1 then
		bodyOutline.FillColor = C.HIT_FLASH_COLOR
		bodyOutline.FillTransparency = flash
	else
		bodyOutline.FillColor, bodyOutline.FillTransparency = bodyWash(puppet, pose)
	end
end

-- A boss is tagged before its body has streamed in, and BrainBody's
-- attribute may land after the tag; retry until it is complete.
local pending: { [Model]: boolean } = {}

local function consider(instance: Instance)
	if instance:IsA("Model") then
		pending[instance] = true
	end
end

local function onPreSimulation(dt: number)
	for model in pending do
		if not model.Parent then
			pending[model] = nil
		else
			track(model)
			if puppets[model] then
				pending[model] = nil
			end
		end
	end
	local now = os.clock()
	local serverNow = workspace:GetServerTimeNow()
	local camera = workspace.CurrentCamera
	for model, puppet in puppets do
		-- Streamed out: the shell would fall. Start again when it is back.
		if not BrainDress.isAttached(puppet.dress) then
			untrack(model)
			pending[model] = true
			continue
		end
		step(puppet, dt, now, serverNow, camera)
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local function enable()
	if #connections > 0 then
		return
	end
	table.insert(connections, CollectionService:GetInstanceAddedSignal(SkillConstants.BOSS_TAG):Connect(consider))
	table.insert(connections, CollectionService:GetInstanceRemovedSignal(SkillConstants.BOSS_TAG):Connect(function(instance)
		pending[instance :: Model] = nil
		untrack(instance :: Model)
	end))
	for _, instance in CollectionService:GetTagged(SkillConstants.BOSS_TAG) do
		consider(instance)
	end
	table.insert(connections, RunService.PreSimulation:Connect(onPreSimulation))
end

-- Reversible: each boss goes back to the server's bare skeleton at rest;
-- `enable` dresses and animates the ones still there.
local function disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	table.clear(pending)
	for model, puppet in table.clone(puppets) do
		untrack(model)
		restoreBody(puppet)
	end
end

-- `disable` already leaves nothing behind.
local function destroy()
	disable()
end

enable()
script.Destroying:Connect(destroy)
