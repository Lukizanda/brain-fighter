--!strict

----------------------------------------------------------------------
-- PootuniaVfx
----------------------------------------------------------------------
-- Draws one Pootunia, a turret plant, from its marker part.
-- PootuniaVfxController is the only caller. Looks only: nothing here decides
-- a hit, a heal or an end. Names are in shared/Vfx/PootuniaConstants (C).
--
-- CONTRACT, for the server code that runs a plant
--   Marker   an anchored, invisible part, its CFrame at the floor point and
--            facing where the plant first looks; tag C.TAG. Set the attributes
--            before parenting it. It may sit inside the plant's hit Model.
--              OWNER_ID     caster's UserId, 0 for the bot
--              HEAL_RADIUS  studs (8)
--              PLANTED_AT, ENDS_AT   GetServerTimeNow() stamps
--              HEALTH       1 at first; write the share left on every hit
--              THROWN_FROM  where the seed leaves a caster who is no player
--              SHOT_AT      on every shot, the moment the bomb leaves; write
--                           it WINDUP_SEC ahead, every time, or the
--                           swell and squash before it are cut short
--            Child ObjectValue C.TARGET_VALUE_NAME: the Model or part it aims
--            at, changed as it picks another. Without one it keeps its facing.
--   Seed     drawn from the cast until it lands (PootuniaSeedVfx); the plant comes
--            up then. The server's plant is there from PLANTED_AT.
--   Bomb     one more anchored, invisible part per shot, on the floor where it
--            will land, tag C.BOMB_TAG, with C.BombAttribute set before it is
--            parented (FROM is C.TIP_HEIGHT_STUDS over the plant's marker,
--            FIRED_AT is the shot's SHOT_AT). Destroy it as its cloud ends.
--            Clients draw the flight, the landing circle, the burst and the
--            cloud from that (PootuniaBombVfx). Destroyed in the air, it just
--            goes: no burst.
--   Healing  on each heal tick, set C.HEALING_UNTIL_ATTRIBUTE on the healed
--            character to a stamp a little past the next tick
--            (HealSignVfxController draws it).
--   The end  destroy the marker. The client tells the ends apart itself:
--            HEALTH 0 is a burst, past ENDS_AT is a wilt, anything else (owner
--            gone, round over) a quick shrink. On a kill write HEALTH 0 and
--            destroy the marker C.KILL_LINGER_SEC later: in the same frame,
--            clients never see the zero and nothing bursts. The other two
--            ends need no wait; their farewell outlives the marker.
--   Body     PootuniaBody lists what it is made of, PootuniaRig poses it.
--            Only the tip height and the hit box in C depend on them.
-- And for the client code behind tap to target: see TargetMarkerVfx.
--
-- Effects at C.Vfx.SPROUT, TOOT, SHOT, HURT, LEAK, SCENT, DEFLATE, BURST and
-- WILT are played from here, with their sounds. The server broadcasts none of
-- them. A kill's sound is on DEFLATE, when the plant is let go.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Vfx.PootuniaConstants)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local CosmeticRing = require(ReplicatedStorage.Shared.Vfx.CosmeticRing)

local Body = require(script.Parent.PootuniaBody)
local PootuniaRig = require(script.Parent.PootuniaRig)
local PootuniaSeedVfx = require(script.Parent.PootuniaSeedVfx)
local playVfxAt = require(script.Parent.playVfxAt)

local MODEL_NAME = "PootuniaVfx"
local TURN = math.pi * 2
-- A part cannot be smaller than this on any side.
local MIN_SIZE = Vector3.one * 0.05
-- The usual "back out" ease constant: how far a pop overshoots.
local POP_OVERSHOOT = 1.7
local SEE_THROUGH_STEP = 0.01
-- Two swings that never line up, for a balloon's path.
local WANDER_X, WANDER_Z = 2.3, 1.7
-- Of a rise and fall; under 1 it pops on the way down.
local DEFLATE_ARC_SHARE = 0.7

type LooseSkin = {
	part: BasePart,
	from: CFrame,
	velocity: Vector3,
	spin: Vector3,
	size: Vector3,
	bornAt: number,
	lifeSec: number,
}

type Ending = "burst" | "wilt" | "vanish"

export type Drawing = {
	-- False once nothing is left to draw; then call destroy.
	step: (now: number, dt: number) -> boolean,
	-- The marker has gone. Keep stepping until step says it is over.
	leave: (now: number) -> (),
	destroy: () -> (),
}

local PootuniaVfx = {}

local rng = Random.new()

local function within(range: NumberRange): number
	return rng:NextNumber(range.Min, range.Max)
end

-- 0 to 1 over `length` seconds from `start`.
local function progress(age: number, start: number, length: number): number
	return math.clamp((age - start) / length, 0, 1)
end

local function smooth(x: number): number
	return x * x * (3 - 2 * x)
end

local function backOut(x: number): number
	local u = x - 1
	return 1 + (POP_OVERSHOOT + 1) * u * u * u + POP_OVERSHOOT * u * u
end

local function numberOn(marker: Instance, attribute: string): number?
	local value = marker:GetAttribute(attribute)
	return if type(value) == "number" then value else nil
end

-- How many layers still have their skin.
local function skinsAt(health: number): number
	local share = (health - C.BARE_AT_HEALTH) / (1 - C.BARE_AT_HEALTH)
	return math.clamp(math.ceil(share * Body.LAYER_COUNT), 0, Body.LAYER_COUNT)
end

-- Where the plant should look, or nil to keep looking where it does.
local function aimPoint(marker: BasePart): Vector3?
	local value = marker:FindFirstChild(C.TARGET_VALUE_NAME)
	local target = if value and value:IsA("ObjectValue") then value.Value else nil
	if not target or not target:IsDescendantOf(workspace) then
		return nil
	end
	if target:IsA("BasePart") then
		return target.Position
	elseif target:IsA("Model") then
		return target:GetPivot().Position
	end
	return nil
end

-- What a shot adds to the body: see C.ShotShape.
type Shot = {
	low: number,
	mid: number,
	top: number,
	high: number,
	lean: number,
	flare: number,
	reach: number,
}

local SHAPE: { [string]: Shot } = C.ShotShape

local function between(a: Shot, b: Shot, t: number): Shot
	return {
		low = a.low + (b.low - a.low) * t,
		mid = a.mid + (b.mid - a.mid) * t,
		top = a.top + (b.top - a.top) * t,
		high = a.high + (b.high - a.high) * t,
		lean = a.lean + (b.lean - a.lean) * t,
		flare = a.flare + (b.flare - a.flare) * t,
		reach = a.reach + (b.reach - a.reach) * t,
	}
end

-- `since` seconds after its stamp; negative while it winds up.
local function shotAt(since: number): Shot
	if since < -C.WINDUP_SEC or since > C.RECOIL_SEC then
		return SHAPE.REST
	end
	if since >= 0 then
		local t = since / C.RECOIL_SEC
		local swing = (1 - t) * (1 - t) * math.cos(t * C.RECOIL_BOUNCES * TURN)
		return between(SHAPE.REST, if swing > 0 then SHAPE.STRETCHED else SHAPE.SQUASHED, math.abs(swing))
	end
	local age = since + C.WINDUP_SEC
	if age < C.SWELL_SEC then
		local t = age / C.SWELL_SEC
		local shot = between(SHAPE.REST, SHAPE.SWELLED, smooth(t))
		-- It fills from the bottom up.
		shot.low = SHAPE.SWELLED.low * smooth(progress(t, 0, 1 - C.SWELL_MID_FROM))
		shot.mid = SHAPE.SWELLED.mid * smooth(progress(t, C.SWELL_MID_FROM, 1 - C.SWELL_MID_FROM))
		return shot
	end
	if since < -C.EXTEND_SEC then
		local sunk = progress(age, C.SWELL_SEC, C.SQUASH_SEC * C.SQUASH_SINK_SHARE)
		return between(SHAPE.SWELLED, SHAPE.SQUASHED, smooth(sunk))
	end
	return between(SHAPE.SQUASHED, SHAPE.STRETCHED, smooth(1 + since / C.EXTEND_SEC))
end

-- Whether a plant with its foot at `foot` stands between this player's camera
-- and their character, or round the character itself.
local function isInTheWay(foot: Vector3): boolean
	local camera = workspace.CurrentCamera
	local root = CharacterRefs.rootOf(Players.LocalPlayer.Character)
	if not camera or not root then
		return false
	end
	local from = camera.CFrame.Position
	local sight = root.Position - from
	local across = Vector3.new(sight.X, 0, sight.Z)
	local toFoot = Vector3.new(foot.X - from.X, 0, foot.Z - from.Z)
	-- Where the line of sight passes nearest the plant's middle.
	local t = math.clamp(toFoot:Dot(across) / math.max(across:Dot(across), MIN_SIZE.X), 0, 1)
	local up = from.Y + sight.Y * t - foot.Y
	if up < -root.Size.Y or up > Body.FULL_HEIGHT then
		return false
	end
	local narrowing = progress(up, Body.SHOULDER_HEIGHT, Body.FULL_HEIGHT - Body.SHOULDER_HEIGHT)
	local radius = Body.RADIUS + (Body.TIP_RADIUS - Body.RADIUS) * narrowing
	if t < 1 then
		-- The character is as wide as this on either side of the line.
		radius += C.SEE_THROUGH_MARGIN_STUDS
	end
	return (toFoot - across * t).Magnitude < radius
end

-- `isRival`: seen from the other side of a duel. nil for a marker without its
-- attributes.
function PootuniaVfx.draw(marker: BasePart, isRival: boolean): Drawing?
	local radius = numberOn(marker, C.Attribute.HEAL_RADIUS)
	local plantedAt = numberOn(marker, C.Attribute.PLANTED_AT)
	local endsAt = numberOn(marker, C.Attribute.ENDS_AT)
	if not radius or not plantedAt or not endsAt then
		return nil
	end
	local floor = CFrame.new(marker.Position)
	local tipAt = floor * CFrame.new(0, Body.TIP_HEIGHT, 0)

	local rig = PootuniaRig.new(isRival, MODEL_NAME)

	-- When it comes up: as its seed lands, or when it was planted for someone
	-- who hears of it too late to see one.
	local sproutAt = plantedAt
	local seed: PootuniaSeedVfx.Seed? = nil
	local seenAt = workspace:GetServerTimeNow()
	local landsAt = math.min(seenAt + C.THROW_RELEASE_SEC + C.SEED_SEC, plantedAt + C.SEED_LANDS_BY_SEC)
	if seenAt + C.THROW_RELEASE_SEC < landsAt then
		local thrownFrom = marker:GetAttribute(C.Attribute.THROWN_FROM)
		seed = PootuniaSeedVfx.throw(
			numberOn(marker, C.Attribute.OWNER_ID),
			if typeof(thrownFrom) == "Vector3" then thrownFrom else nil,
			marker.Position,
			landsAt,
			isRival
		)
		if seed then
			sproutAt = landsAt
		end
	end

	local ring: CosmeticRing.Ring? = nil
	local ringSize = Vector3.zero
	if not isRival then
		local made = CosmeticRing.new(marker.Position + Vector3.yAxis * C.HEAL_RING_LIFT_STUDS, {
			radius = radius,
			color = C.HEAL_RING_COLOR,
			fillColor = C.HEAL_RING_FILL_COLOR,
			strokeStuds = C.HEAL_RING_STROKE_STUDS,
			outlineTransparency = C.HEAL_RING_OUTLINE_TRANSPARENCY,
			fillTransparency = C.HEAL_RING_FILL_TRANSPARENCY,
		})
		made.setFill(1)
		made.part.Parent = rig.model
		ringSize = made.part.Size
		ring = made
	end

	local look = marker.CFrame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)

	local health = numberOn(marker, C.Attribute.HEALTH) or 1
	-- What is drawn follows `health` over a moment instead of jumping.
	local shownHealth = health
	-- Per layer, 1 with its skin on; and how many have gone, in PEEL_ORDER.
	local skins = table.create(Body.LAYER_COUNT, 1)
	local bared = 0
	local seeThrough = 0
	local hurtAt = -math.huge
	local seenShot = numberOn(marker, C.Attribute.SHOT_AT)
	local lastShot = SHAPE.REST
	local puffed = seenShot ~= nil and workspace:GetServerTimeNow() - seenShot > C.SHOT_NEWS_SEC
	local tooted = puffed
	local sprouted = false
	local nextScentAt = sproutAt + C.OPEN_FROM_SEC
	local nextLeakAt = 0
	local ending: Ending? = nil
	local endingAt = 0
	local letGo = false
	local shedInFlight = 0
	local standing = true

	local loose: { LooseSkin } = {}

	-- Lets go the next skin in PEEL_ORDER; past the last, a pale one.
	local function shed(now: number, lifeSec: number)
		bared += 1
		local layer = Body.PEEL_ORDER[(bared - 1) % Body.LAYER_COUNT + 1]
		local part = rig.peel(layer)
		local outward = part.Position - rig.tip().Position
		local away = Vector3.new(outward.X, 0, outward.Z)
		local direction = if away.Magnitude > MIN_SIZE.X then away.Unit else floor.LookVector
		table.insert(loose, {
			part = part,
			from = part.CFrame,
			velocity = direction * within(C.LOOSE_SKIN_SPEED) + Vector3.yAxis * within(C.LOOSE_SKIN_LIFT),
			spin = rng:NextUnitVector() * within(C.LOOSE_SKIN_SPIN),
			size = part.Size,
			bornAt = now,
			lifeSec = lifeSec,
		})
	end

	-- One already hurt when it comes into view has no skins to throw.
	while bared < Body.LAYER_COUNT - skinsAt(health) do
		bared += 1
		local layer = Body.PEEL_ORDER[bared]
		rig.peel(layer):Destroy()
		skins[layer] = 0
	end

	local function finish(how: Ending, now: number)
		if ending then
			return
		end
		ending = how
		endingAt = now
		if how == "wilt" then
			playVfxAt(C.Vfx.WILT, tipAt)
		end
	end

	local function readHealth(now: number)
		local current = numberOn(marker, C.Attribute.HEALTH) or health
		if current < health then
			if current <= 0 then
				health = current
				finish("burst", now)
				return
			end
			while bared < Body.LAYER_COUNT - skinsAt(current) do
				shed(now, C.LOOSE_SKIN_LIFE_SEC)
			end
			nextLeakAt = now + C.LEAK_EVERY_SEC
			if now - hurtAt >= C.HURT_GAP_SEC then
				hurtAt = now
				playVfxAt(C.Vfx.HURT, tipAt)
			end
		end
		health = current
	end

	local function stepLoose(now: number)
		for index = #loose, 1, -1 do
			local skin = loose[index]
			local age = now - skin.bornAt
			if age >= skin.lifeSec then
				skin.part:Destroy()
				table.remove(loose, index)
				continue
			end
			local position = skin.from.Position
				+ skin.velocity * age
				- Vector3.yAxis * (C.LOOSE_SKIN_GRAVITY * age * age / 2)
			local rest = floor.Y + C.HEAL_RING_LIFT_STUDS
			local spin = skin.spin * age
			skin.part.CFrame = CFrame.new(position.X, math.max(position.Y, rest), position.Z)
				* CFrame.Angles(spin.X, spin.Y, spin.Z)
				* skin.from.Rotation
			local shrink = math.clamp((skin.lifeSec - age) / C.LOOSE_SKIN_SHRINK_SEC, 0, 1)
			skin.part.Size = (skin.size * shrink):Max(MIN_SIZE)
		end
	end

	-- Turns toward the target, `dt` seconds' worth.
	local function turn(dt: number)
		local target = aimPoint(marker)
		if not target then
			return
		end
		local toward = target - marker.Position
		local wantedYaw = math.atan2(-toward.X, -toward.Z)
		yaw += ((wantedYaw - yaw + math.pi) % TURN - math.pi) * (1 - math.exp(-C.TURN_RATE * dt))
	end

	local function readShot(now: number): Shot
		local stamp = numberOn(marker, C.Attribute.SHOT_AT)
		if ending then
			return between(lastShot, SHAPE.REST, progress(now, endingAt, C.SHOT_DROP_SEC))
		end
		if not stamp then
			return SHAPE.REST
		end
		if stamp ~= seenShot then
			seenShot = stamp
			puffed = false
			tooted = false
		end
		lastShot = shotAt(now - stamp)
		return lastShot
	end

	-- After the pose, so the puff leaves the tip where it now is.
	local function playPuffs(now: number)
		if ending then
			return
		end
		if seenShot and not tooted and now >= seenShot - C.SHOT_SOUND_LEAD_SEC then
			tooted = true
			if now - seenShot < C.SHOT_NEWS_SEC then
				playVfxAt(C.Vfx.TOOT, rig.tip())
			end
		end
		if seenShot and not puffed and now >= seenShot then
			puffed = true
			if now - seenShot < C.SHOT_NEWS_SEC then
				playVfxAt(C.Vfx.SHOT, rig.tip())
			end
		end
		if ring and now >= nextScentAt then
			nextScentAt = now + C.SCENT_EVERY_SEC
			playVfxAt(C.Vfx.SCENT, tipAt)
		end
		if health < 1 and now >= nextLeakAt then
			nextLeakAt = now + C.LEAK_EVERY_SEC
			playVfxAt(C.Vfx.LEAK, tipAt)
		end
	end

	local function clearBody()
		standing = false
		if ring then
			ring.destroy()
			ring = nil
		end
		-- Loose skins still lie in the model; the rest of it goes.
		local flying: { [Instance]: true } = {}
		for _, skin in loose do
			flying[skin.part] = true
		end
		for _, part in rig.model:GetChildren() do
			if not flying[part] then
				part:Destroy()
			end
		end
	end

	local function dropSeed()
		if seed then
			seed.destroy()
			seed = nil
		end
	end

	local function step(now: number, dt: number): boolean
		if not ending then
			readHealth(now)
		end
		if not ending and now >= endsAt then
			finish("wilt", now)
		end
		if now < sproutAt then
			if seed and not ending then
				seed.step(now)
			end
			return not ending
		end
		if not sprouted then
			sprouted = true
			dropSeed()
			rig.model.Parent = workspace
			if now - sproutAt < C.SHOT_NEWS_SEC then
				playVfxAt(C.Vfx.SPROUT, floor)
			end
		end
		stepLoose(now)
		if not standing then
			return #loose > 0
		end

		if not ending then
			turn(dt)
		end
		local age = now - sproutAt
		local shot = readShot(now)
		-- A killed plant swells from where it was; it does not sag first.
		local wantedHealth = if ending == "burst" then shownHealth else health
		shownHealth += (wantedHealth - shownHealth) * (1 - math.exp(-C.TURN_RATE * dt))
		local hurt = 1 - math.max(shownHealth, 0)

		local rise = backOut(progress(age, 0, C.RISE_SEC))
		local open = backOut(progress(age, C.OPEN_FROM_SEC, C.OPEN_SEC))
		local breath = math.sin(age * C.BREATHE_HZ * TURN) * C.BREATHE_SHARE

		local shake = 0
		local sinceHurt = now - hurtAt
		if sinceHurt < C.HURT_SHAKE_SEC then
			shake = math.sin(sinceHurt * C.HURT_SHAKE_HZ * TURN) * C.HURT_SHAKE_STUDS * (1 - sinceHurt / C.HURT_SHAKE_SEC)
		end
		-- A skin's layer shrinks as it goes.
		for order = 1, math.min(bared, Body.LAYER_COUNT) do
			local layer = Body.PEEL_ORDER[order]
			skins[layer] = math.max(0, skins[layer] - dt / C.PEEL_SEC)
		end
		local high = (math.max(rise, 1) + breath + shot.high) * (1 - hurt * C.HURT_SAG)
		local steady = 1 - shot.reach
		local sway = math.sin(age * C.SWAY_HZ * TURN) * C.SWAY_STUDS + shake
		local pose: PootuniaRig.Pose = {
			base = floor * CFrame.new(0, -C.RISE_FROM_STUDS * math.max(1 - rise, 0), 0) * CFrame.Angles(0, yaw, 0),
			scale = 1,
			low = 1 - breath + shot.low,
			mid = 1 - breath / 2 + shot.mid,
			top = 1 + shot.top,
			-- Its rise overshoots as a stretch, so its foot never leaves the floor.
			-- At full stretch the tip is where the bomb starts, hurt or not.
			high = high + (rig.highFor(C.TIP_HEIGHT_STUDS, skins) - high) * shot.reach,
			lean = Vector2.new(sway * steady, -shot.lean),
			roots = math.max(backOut(progress(age, C.ROOTS_FROM_SEC, C.ROOTS_SEC)), 0),
			open = math.max(open, 0) + shot.flare,
			skins = skins,
			fade = 0,
			fadeTo = C.WILT_COLOR,
		}

		local ringShare = 1 - (1 - progress(age, 0, C.HEAL_RING_GROW_SEC)) ^ 2
		if ending then
			local gone = now - endingAt
			local length = if ending == "burst" then C.KILL_SWELL_SEC + C.DEFLATE_SEC elseif ending == "wilt" then C.WILT_SEC else C.VANISH_SEC
			local t = math.clamp(gone / length, 0, 1)
			ringShare *= 1 - math.clamp(gone / C.VANISH_SEC, 0, 1)
			if ending == "burst" and gone < C.KILL_SWELL_SEC then
				-- Holding it in: fuller and shakier, its neck pinched.
				local full = smooth(gone / C.KILL_SWELL_SEC)
				local tremble = math.sin(gone * C.KILL_TREMBLE_HZ * TURN) * full
				local wide = (C.KILL_SWELL_WIDE - 1 + tremble * C.KILL_TREMBLE_SHARE) * full
				pose.low += wide
				pose.mid += wide
				pose.top += (C.KILL_SWELL_PINCH - 1) * full
				pose.high *= 1 + (C.KILL_SWELL_HIGH - 1 - tremble * C.KILL_TREMBLE_SHARE) * full
				pose.lean += Vector2.new(tremble * C.KILL_TREMBLE_STUDS, 0)
				pose.open = 1 - full / 2
			elseif ending == "burst" then
				if not letGo then
					letGo = true
					playVfxAt(C.Vfx.DEFLATE, tipAt)
				end
				t = math.clamp((gone - C.KILL_SWELL_SEC) / C.DEFLATE_SEC, 0, 1)
				-- Shedding as it goes.
				while shedInFlight < C.DEFLATE_SHED and t * (C.DEFLATE_SHED + 1) > shedInFlight + 1 do
					shedInFlight += 1
					shed(now, C.BURST_SKIN_LIFE_SEC)
				end
				-- Up and about, head over heels, smaller and smaller. It turns
				-- about its middle.
				local wander = t * TURN * C.DEFLATE_TURNS
				local middle = Body.FULL_HEIGHT / 2
				pose.scale = 1 + (C.DEFLATE_TO_SCALE - 1) * t
				pose.base = floor
					* CFrame.new(
						math.sin(wander * WANDER_X / 2) * C.DEFLATE_WANDER_STUDS * t,
						middle + C.DEFLATE_RISE_STUDS * math.sin(t * math.pi * DEFLATE_ARC_SHARE),
						math.sin(wander * WANDER_Z / 2) * C.DEFLATE_WANDER_STUDS * t
					)
					* CFrame.Angles(0, yaw + wander, 0)
					* CFrame.Angles(
						math.sin(wander) * math.rad(C.DEFLATE_TIP_DEG),
						0,
						math.sin(wander * WANDER_Z) * math.rad(C.DEFLATE_TIP_DEG)
					)
					* CFrame.new(0, -middle * pose.scale, 0)
				pose.low = C.KILL_SWELL_WIDE + (1 - C.KILL_SWELL_WIDE) * t
				pose.mid = pose.low
			elseif ending == "wilt" then
				local down = smooth(math.min(t / C.WILT_SINK_FROM, 1))
				pose.high *= 1 + (C.WILT_HIGH - 1) * down
				pose.low *= 1 + (C.WILT_WIDE - 1) * down
				pose.lean += Vector2.new(C.WILT_LEAN_STUDS * down, 0)
				pose.open = 1 - down / 2
				pose.fade = down * C.WILT_FADE
				pose.scale = 1 - progress(t, C.WILT_SINK_FROM, 1 - C.WILT_SINK_FROM)
			else
				pose.scale = 1 - t
			end
			if t >= 1 then
				if ending == "burst" then
					rig.pose(pose)
					playVfxAt(C.Vfx.BURST, pose.base * CFrame.new(0, Body.SHOULDER_HEIGHT * pose.scale, 0))
					for _ = C.DEFLATE_SHED + 1, Body.LAYER_COUNT do
						shed(now, C.BURST_SKIN_LIFE_SEC)
					end
				end
				clearBody()
				return #loose > 0
			end
		end

		if ring and ending and ringShare <= 0 then
			-- Shrunk to nothing it would still draw as a small hoop.
			ring.destroy()
			ring = nil
		end
		if ring then
			-- Exactly the heal's radius from when it has opened until the end.
			ring.part.Size = Vector3.new(ringSize.X * ringShare, ringSize.Y, ringSize.Z * ringShare):Max(MIN_SIZE)
		end
		rig.pose(pose)
		local wanted = if isInTheWay(marker.Position) then C.SEE_THROUGH else 0
		seeThrough += (wanted - seeThrough) * (1 - math.exp(-C.SEE_THROUGH_RATE * dt))
		if math.abs(wanted - seeThrough) < SEE_THROUGH_STEP then
			seeThrough = wanted
		end
		rig.setSeeThrough(seeThrough)
		playPuffs(now)
		return true
	end

	return {
		step = step,
		leave = function(now: number)
			if ending then
				return
			end
			-- Its last health may have arrived with its removal.
			readHealth(now)
			finish(if now >= endsAt then "wilt" else "vanish", now)
		end,
		destroy = function()
			if ring then
				ring.destroy()
			end
			dropSeed()
			rig.destroy()
		end,
	}
end

return PootuniaVfx
