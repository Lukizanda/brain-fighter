--!strict

----------------------------------------------------------------------
-- StormVfx
----------------------------------------------------------------------
-- Draws one storm from its marker part. StormVfxController is the only caller.
--
--   warning   the ring on the floor, filling; the cloud gathering overhead
--   acting    a crown of ice erupts round the edge; ribbons of wind and snow
--             turn above head height and icicles drop from the cloud
--   ending    everything breaks outward (storm_end throws the last ice, and
--             is all there is of the ending when a storm is cut short)
--
-- The ring's outer edge is the storm's exact radius and is always drawn. The
-- cloud, wind and snow are StormSky's. The shapes are VfxMesh's. Everything is posed from the
-- shared clock, collides with nothing and goes with the marker.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Skills.StormConstants)
local CosmeticRing = require(ReplicatedStorage.Shared.Vfx.CosmeticRing)
local LoopSound = require(ReplicatedStorage.Shared.Vfx.LoopSound)
local Settings = require(ReplicatedStorage.Shared.Settings)
local SkillVisuals = require(ReplicatedStorage.Shared.Skills.SkillVisuals)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)

local StormSky = require(script.Parent.StormSky)

local FOLDER_NAME = "StormVfx"
local TURN = math.pi * 2
-- The ring fill divides by the warning's length, which must not be zero.
local MIN_WARN_SEC = 0.05
-- Overshoot of a crystal's eruption (the usual "back out" ease constant).
local POP_OVERSHOOT = 1.7
-- Seeds an icicle's spot from the storm's start, so every client agrees.
local SEED_PER_SEC = 1000

type Crystal = {
	piece: StormSky.Piece,
	size: Vector3,
	foot: CFrame,
	outward: Vector3,
	delay: number,
}

type Fragment = {
	piece: StormSky.Piece,
	size: number,
	velocity: Vector3,
	turn: Vector3,
}

type Icicle = {
	piece: StormSky.Piece,
	fragments: { Fragment },
	-- Which drop of the storm it is showing.
	drop: number,
	spot: Vector3,
	length: number,
	yaw: number,
}

export type Drawing = {
	step: (now: number) -> (),
	destroy: () -> (),
}

local StormVfx = {}

local rng = Random.new()

local function within(source: Random, range: NumberRange): number
	return source:NextNumber(range.Min, range.Max)
end

-- The floor under `at`, looking past anyone standing there.
local function floorAt(at: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local excluded: { Instance } = {}
	local origin = at + Vector3.yAxis * C.FLOOR_PROBE_UP_STUDS
	local down = -Vector3.yAxis * (C.FLOOR_PROBE_UP_STUDS + C.FLOOR_PROBE_DOWN_STUDS)
	for _ = 1, C.FLOOR_PROBE_MAX_SKIPS do
		params.FilterDescendantsInstances = excluded
		local hit = workspace:Raycast(origin, down, params)
		if not hit then
			break
		end
		local model = hit.Instance:FindFirstAncestorOfClass("Model")
		if not model or not model:FindFirstChildOfClass("Humanoid") then
			return hit.Position
		end
		table.insert(excluded, model)
	end
	return at
end

local function buildCrystals(
	batch: StormSky.Batch,
	folder: Folder,
	centre: Vector3,
	radius: number,
	reduced: boolean
): { Crystal }
	local crystals: { Crystal } = {}
	local count = if reduced then C.CRYSTAL_REDUCED_COUNT else C.CRYSTAL_COUNT
	for index = 1, count do
		local stray = rng:NextNumber(-C.CRYSTAL_ANGLE_JITTER, C.CRYSTAL_ANGLE_JITTER)
		local angle = TURN * (index + stray) / count
		local outward = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local tall = rng:NextNumber() < C.CRYSTAL_TALL_CHANCE
		local height = within(rng, if tall then C.CRYSTAL_TALL_HEIGHT else C.CRYSTAL_SHORT_HEIGHT)
		local color = C.CRYSTAL_COLORS[rng:NextInteger(1, #C.CRYSTAL_COLORS)]
		local piece = batch.make("crystal", "StormCrystal", color, folder)
		local size = piece.native * (height / piece.native.Y)
		-- Inside the ring's stroke, which must stay clear.
		local foot = floorAt(centre + outward * (radius - C.RING_STROKE_STUDS - size.X / 2))
		table.insert(crystals, {
			piece = piece,
			size = size,
			-- Leaning out, so the ring's inside stays clear.
			foot = CFrame.lookAlong(foot, outward)
				* CFrame.Angles(math.rad(-within(rng, C.CRYSTAL_TILT_DEG)), 0, 0)
				* CFrame.Angles(0, rng:NextNumber(0, TURN), 0)
				* CFrame.new(0, -height * C.CRYSTAL_SINK_SHARE, 0),
			outward = outward,
			delay = (index - 1) / count * C.CRYSTAL_WAVE_SEC,
		})
	end
	return crystals
end

local function buildIcicles(batch: StormSky.Batch, folder: Folder, reduced: boolean): { Icicle }
	local icicles: { Icicle } = {}
	for _ = 1, if reduced then C.ICICLE_REDUCED_POOL else C.ICICLE_POOL do
		local color = C.ICICLE_COLORS[rng:NextInteger(1, #C.ICICLE_COLORS)]
		local fragments: { Fragment } = {}
		for _ = 1, if reduced then C.ICICLE_REDUCED_FRAGMENTS else C.ICICLE_FRAGMENTS do
			table.insert(fragments, {
				piece = batch.make("crystal", "StormIceChip", color, folder),
				size = 0,
				velocity = Vector3.zero,
				turn = Vector3.zero,
			})
		end
		table.insert(icicles, {
			piece = batch.make("icicle", "StormIcicle", color, folder),
			fragments = fragments,
			drop = -1,
			spot = Vector3.zero,
			length = 0,
			yaw = 0,
		})
	end
	return icicles
end

-- Gives a pooled icicle the spot and shape of one drop.
local function aim(icicle: Icicle, drop: number, seed: number, centre: Vector3, radius: number)
	local roll = Random.new(seed + drop)
	local angle = roll:NextNumber(0, TURN)
	-- The root spreads the spots evenly over the disc.
	local reach = math.sqrt(roll:NextNumber()) * radius * C.ICICLE_SPREAD_SHARE
	icicle.drop = drop
	icicle.spot = floorAt(centre + Vector3.new(math.cos(angle) * reach, 0, math.sin(angle) * reach))
	icicle.length = within(roll, C.ICICLE_LENGTH)
	icicle.yaw = roll:NextNumber(0, TURN)
	for index, fragment in icicle.fragments do
		local heading = icicle.yaw + TURN * index / #icicle.fragments
		local speed = within(roll, C.FRAGMENT_SPEED)
		fragment.size = within(roll, C.FRAGMENT_SIZE)
		fragment.velocity = Vector3.new(
			math.cos(heading) * speed,
			within(roll, C.FRAGMENT_LIFT),
			math.sin(heading) * speed
		)
		fragment.turn = roll:NextUnitVector() * TURN
	end
end

-- `fallen` is the time since this icicle's drop began; nil hides it.
local function poseIcicle(batch: StormSky.Batch, icicle: Icicle, fallen: number?)
	local falling = fallen ~= nil and fallen < C.ICICLE_FALL_SEC
	if falling then
		local u = (fallen :: number) / C.ICICLE_FALL_SEC
		local length = icicle.length
		local tip = (C.ICICLE_DROP_STUDS - length) * (1 - u * u)
		-- Turned over, point down.
		local middle = CFrame.new(icicle.spot + Vector3.yAxis * (tip + length / 2))
			* CFrame.Angles(0, icicle.yaw, 0)
			* CFrame.Angles(0, 0, math.pi)
		batch.show(icicle.piece, middle, icicle.piece.native * (length / icicle.piece.native.Y))
	else
		batch.hide(icicle.piece)
	end

	local broken = if fallen then fallen - C.ICICLE_FALL_SEC else -1
	for _, fragment in icicle.fragments do
		if broken < 0 or broken >= C.ICICLE_SHATTER_SEC then
			batch.hide(fragment.piece)
			continue
		end
		local at = fragment.velocity * broken
		local height = math.max(at.Y - C.FRAGMENT_GRAVITY * broken * broken / 2, 0)
		local size = fragment.size * (1 - (broken / C.ICICLE_SHATTER_SEC) ^ 2)
		local turn = fragment.turn * broken
		batch.show(
			fragment.piece,
			CFrame.new(icicle.spot + Vector3.new(at.X, height + size / 2, at.Z))
				* CFrame.Angles(turn.X, turn.Y, turn.Z),
			fragment.piece.native * (size / fragment.piece.native.Y)
		)
	end
end

-- nil for a marker without its attributes.
function StormVfx.draw(marker: BasePart): Drawing?
	local radius = marker:GetAttribute(C.Attribute.RADIUS)
	local landedAt = marker:GetAttribute(C.Attribute.LANDED_AT)
	local armsAt = marker:GetAttribute(C.Attribute.ARMS_AT)
	local endsAt = marker:GetAttribute(C.Attribute.ENDS_AT)
	if type(radius) ~= "number" or type(landedAt) ~= "number" or type(armsAt) ~= "number" or type(endsAt) ~= "number" then
		return nil
	end
	local centre = marker.Position

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = workspace

	local ring = CosmeticRing.new(centre, {
		radius = radius,
		color = C.RING_COLOR,
		fillColor = C.RING_FILL_COLOR,
		strokeStuds = C.RING_STROKE_STUDS,
		fillTransparency = C.RING_FILL_TRANSPARENCY,
	})
	ring.part.Parent = folder

	local reduced = Settings.isReducedVfx()
	local batch = StormSky.newBatch()
	local sky = StormSky.new(batch, folder, centre, radius, reduced)
	local crystals = buildCrystals(batch, folder, centre, radius, reduced)
	local icicles = buildIcicles(batch, folder, reduced)
	local interval = if reduced then C.ICICLE_REDUCED_INTERVAL_SEC else C.ICICLE_INTERVAL_SEC
	local seed = math.floor(armsAt * SEED_PER_SEC)
	-- No icicle starts that could not land before the storm breaks up.
	local lastDrop = math.floor((endsAt - armsAt - C.BREAK_SEC - C.ICICLE_FALL_SEC) / interval)

	local wind: Sound? = nil
	local windStarted = false
	local windOver = false

	local function stepCrystals(age: number, broken: number)
		for _, crystal in crystals do
			local u = math.clamp((age - crystal.delay) / C.CRYSTAL_POP_SEC, 0, 1) - 1
			local grown = 1 + (POP_OVERSHOOT + 1) * u * u * u + POP_OVERSHOOT * u * u
			local size = crystal.size * (math.max(grown, 0) * (1 - broken))
			local foot = crystal.foot + crystal.outward * (broken * C.CRYSTAL_BREAK_STUDS)
			batch.show(crystal.piece, foot * CFrame.new(0, size.Y / 2, 0), size)
		end
	end

	local function stepIcicles(age: number)
		local newest = math.min(math.floor(age / interval), lastDrop)
		local pool = #icicles
		for slot, icicle in icicles do
			-- The latest drop that falls to this slot.
			local drop = newest - (newest - (slot - 1)) % pool
			if drop < 0 then
				poseIcicle(batch, icicle, nil)
				continue
			end
			if icicle.drop ~= drop then
				aim(icicle, drop, seed, centre, radius)
			end
			poseIcicle(batch, icicle, age - drop * interval)
		end
	end

	local function step(now: number)
		ring.setFill((now - landedAt) / math.max(armsAt - landedAt, MIN_WARN_SEC))
		local age = now - armsAt
		local broken = math.clamp(1 - (endsAt - now) / C.BREAK_SEC, 0, 1)
		local camera = workspace.CurrentCamera
		batch.begin(if camera then camera.CFrame.Position else nil)
		sky.step(now - landedAt, age, endsAt - now, broken)

		if age >= 0 then
			if not windStarted then
				windStarted = true
				wind = LoopSound.start(ring.part, VfxConfig.SFX.stormLoop, C.LOOP_VOLUME)
			end
			if not windOver and now >= endsAt - C.LOOP_FADE_SEC then
				windOver = true
				LoopSound.stop(wind, C.LOOP_FADE_SEC)
			end
			stepCrystals(age, broken)
			stepIcicles(age)
		end
		batch.flush()
	end

	return {
		step = step,
		destroy = function()
			SkillVisuals.spawnEffectAtPoint(centre, C.Vfx.END)
			ring.destroy()
			folder:Destroy()
		end,
	}
end

return StormVfx
