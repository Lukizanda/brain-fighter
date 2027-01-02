--!strict

----------------------------------------------------------------------
-- MeteorField
----------------------------------------------------------------------
-- Draws sudden death's meteors: the warning circle, the rock on its way down
-- and the burst. It is told once where and when each one lands; its place in
-- between is a function of server time, so it arrives with the hit whatever the
-- latency. MeteorVisuals passes on what the server says.
--
-- The circle and the rock are information, so Reduced effects keeps both and
-- drops the trail; the burst and the shake follow that setting by themselves.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Settings = require(ReplicatedStorage.Shared.Settings)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local CosmeticRing = require(ReplicatedStorage.Shared.Vfx.CosmeticRing)
local ScreenImpact = require(ReplicatedStorage.Shared.Vfx.ScreenImpact)

local C = require(script.Parent.MeteorConstants)
local MeteorRock = require(script.Parent.MeteorRock)
local playVfxAt = require(script.Parent.playVfxAt)

-- MeteorShower's Meteor.
export type Meteor = { id: number, ground: Vector3, radius: number, lockedAt: number, landsAt: number }

type Drawing = {
	meteor: Meteor,
	size: number,
	ring: CosmeticRing.Ring,
	-- Gone once it has landed.
	rock: MeteorRock.Rock?,
}

local AWAY = C.START_OFFSET.Unit

local folder = Instance.new("Folder")
folder.Name = C.FOLDER_NAME
folder.Parent = workspace

local drawings: { [number]: Drawing } = {}
local stepping: RBXScriptConnection? = nil
local lastBigBurstAt = -math.huge

local function within(range: NumberRange, value: number): number
	return math.clamp(value, range.Min, range.Max)
end

local function remove(drawing: Drawing)
	drawings[drawing.meteor.id] = nil
	drawing.ring.destroy()
	if drawing.rock then
		drawing.rock.destroy()
	end
end

local function shake(meteor: Meteor)
	local root = CharacterRefs.rootOf(Players.LocalPlayer.Character)
	if root then
		local beyond = math.max((root.Position - meteor.ground).Magnitude - meteor.radius, 0)
		ScreenImpact.play(C.SHAKE, 1 - beyond / C.SHAKE_BEYOND_STUDS)
	end
end

local function burst(meteor: Meteor, now: number)
	local isBig = now - lastBigBurstAt >= C.BIG_BURST_EVERY_SEC
	if isBig then
		lastBigBurstAt = now
	end
	playVfxAt(if isBig then C.BIG_BURST_EFFECT else C.BURST_EFFECT, CFrame.new(meteor.ground + Vector3.yAxis))
	shake(meteor)
end

local function step(drawing: Drawing, now: number)
	local meteor = drawing.meteor
	local progress = (now - meteor.lockedAt) / (meteor.landsAt - meteor.lockedAt)
	drawing.ring.setFill(progress)
	local rock = drawing.rock
	if progress >= 1 then
		if rock then
			drawing.rock = nil
			rock.destroy()
			burst(meteor, now)
		end
		if now >= meteor.landsAt + C.RING_LINGER_SEC then
			remove(drawing)
		end
	elseif rock then
		local height = 1 - math.max(progress, 0) ^ C.FALL_POWER
		local last = meteor.ground + Vector3.yAxis * drawing.size * (0.5 - C.SINK_SHARE)
		local turn = C.TUMBLE_DEG_PER_SEC * (now - meteor.lockedAt)
		rock.place(
			last + C.START_OFFSET * height,
			CFrame.Angles(math.rad(turn.X), math.rad(turn.Y), math.rad(turn.Z)),
			AWAY
		)
	end
end

local function stepAll()
	local now = workspace:GetServerTimeNow()
	for _, drawing in drawings do
		step(drawing, now)
	end
	if next(drawings) == nil and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

local function fallSound(core: BasePart)
	local sound = Instance.new("Sound")
	sound.Name = C.SOUND_NAME
	sound.SoundId = C.FALL_SOUND_ID
	sound.Volume = C.FALL_SOUND_VOLUME
	sound.PlaybackSpeed = C.FALL_SOUND_SPEED
	sound.RollOffMinDistance = C.FALL_SOUND_ROLLOFF.Min
	sound.RollOffMaxDistance = C.FALL_SOUND_ROLLOFF.Max
	sound.Parent = core
	sound:Play()
end

local MeteorField = {}

function MeteorField.fall(meteor: Meteor)
	local now = workspace:GetServerTimeNow()
	if now >= meteor.landsAt or drawings[meteor.id] then
		return
	end
	local size = within(C.SIZE_STUDS, meteor.radius * C.SIZE_SHARE)
	local rock = MeteorRock.new(size, not Settings.isReducedVfx(), folder)
	local ring = CosmeticRing.warning(meteor.ground, {
		radius = meteor.radius,
		color = C.RING_COLOR,
		fillColor = C.RING_FILL_COLOR,
		strokeStuds = within(C.RING_STROKE_STUDS, meteor.radius * C.RING_STROKE_SHARE),
	})
	ring.part.Parent = folder
	local drawing: Drawing = { meteor = meteor, size = size, ring = ring, rock = rock }
	drawings[meteor.id] = drawing
	step(drawing, now)
	fallSound(rock.core)
	if not stepping then
		stepping = RunService.RenderStepped:Connect(stepAll)
	end
end

-- Whatever is still in the air goes at once, without a burst.
function MeteorField.clear()
	for _, drawing in table.clone(drawings) do
		remove(drawing)
	end
end

return MeteorField
