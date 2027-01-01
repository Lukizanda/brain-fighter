--!strict

----------------------------------------------------------------------
-- BossWarningGui
----------------------------------------------------------------------
-- Tells this player that the boss is about to attack, which attack it is and
-- what to do: a card under the boss bar that empties as the attack comes, an
-- opening sound of its own, and a pointer at the screen's edge when the boss,
-- or the circle he is about to jump to, is out of view. The body tells (BossPoses) show the same thing at the boss,
-- where a player busy spelling may not be looking.
--
-- Everything comes from attributes the server writes on the boss, PendingAttack
-- and WindupEndsAt, and who and where an aimed attack is for. A warning ends when its time is up, or at
-- once when the attack will not come: the boss is frozen, dead or gone, or
-- the server took the attack back.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossWarningBuilder = require(ReplicatedStorage.Shared.Hud.BossWarningBuilder)
local BossWarningConfig = require(ReplicatedStorage.Shared.Hud.BossWarningConfig)
local HudConstants = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudGate = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudLayoutManager = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local Settings = require(ReplicatedStorage.Shared.Settings)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local BombClientConstants = require(script.Parent.Parent.Vfx.BombClientConstants)
local PlayerSession = require(script.Parent.Parent.PlayerSession)

local C = BossWarningConfig
local TAU = 2 * math.pi
local CENTRE = Vector2.new(0.5, 0.5)

local log = Logger.new("BossWarningGui")
local player = Players.LocalPlayer
local session = PlayerSession.get()

local handle = BossWarningBuilder.build()
handle.screenGui.DisplayOrder = HudConstants.LAYERS.Feedback
handle.screenGui.Parent = player:WaitForChild("PlayerGui")
HudGate.bindScreenGui(handle.screenGui, HudGate.Policy.ArenaOnly)
local hudScale = HudLayoutManager:attachScale(handle.screenGui)

type Warning = {
	boss: Model,
	attack: string,
	endsAt: number,
	-- How much of it was left when this client first saw it.
	totalSec: number,
	isTarget: boolean,
	threads: { thread },
}

local current: Warning? = nil

----------------------------------------------------------------------
-- Sound
----------------------------------------------------------------------

-- One Sound for each beat of each attack, made once and kept: a new Sound is
-- silent for its first 0.4 s while it loads, which is a third of a warning.
-- Under SoundService: the same from anywhere in the arena, and
-- SettingsController routes them to the SFX volume.
local soundsOf: { [string]: { Sound } } = {}
for name, attack in C.ATTACKS do
	local kept: { Sound } = {}
	local spec = attack.sound
	if spec then
		for _ in spec.beats do
			local sound = Instance.new("Sound")
			sound.Name = C.SOUND_NAME
			sound.SoundId = spec.soundId
			sound.Volume = spec.volume
			sound.PlaybackSpeed = spec.speed
			sound.Parent = SoundService
			table.insert(kept, sound)
		end
	end
	soundsOf[name] = kept
end

local function playBeat(sound: Sound, startSec: number)
	sound.TimePosition = startSec
	sound:Play()
end

local function startSound(warning: Warning)
	local spec = (C.ATTACKS[warning.attack] or C.UNKNOWN).sound
	if not spec or warning.totalSec < C.SOUND_MIN_LEFT_SEC then
		return
	end
	for index, beat in spec.beats do
		local sound = soundsOf[warning.attack][index]
		if beat <= 0 then
			playBeat(sound, spec.startSec)
		else
			table.insert(warning.threads, task.delay(beat, function()
				playBeat(sound, spec.startSec)
			end))
		end
	end
end

local function stopSound(warning: Warning)
	for _, thread in warning.threads do
		pcall(task.cancel, thread)
	end
	local kept = soundsOf[warning.attack]
	if kept then
		for _, sound in kept do
			sound:Stop()
		end
	end
end

----------------------------------------------------------------------
-- The warning in force
----------------------------------------------------------------------

-- The attack `boss` is winding up and when it lands, if it is still coming.
local function comingFrom(boss: Instance, serverNow: number): (string?, number)
	local attack = boss:GetAttribute(BossConstants.PENDING_ATTACK_ATTRIBUTE)
	local endsAt = boss:GetAttribute(BossConstants.WINDUP_ENDS_AT_ATTRIBUTE)
	if type(attack) ~= "string" or type(endsAt) ~= "number" or serverNow >= endsAt then
		return nil, 0
	end
	local humanoid = boss:FindFirstChildOfClass("Humanoid")
	if boss:GetAttribute(SkillConstants.FROZEN_ATTRIBUTE)
		or (humanoid and humanoid.Health <= 0)
		or Arena.idOf(boss) ~= Arena.idOf(player)
	then
		return nil, 0
	end
	return attack, endsAt
end

local function isTargetOf(boss: Model, attack: string): boolean
	local isLeap = attack == BossConstants.LEAP_SLAM_ATTACK
	local target = boss:GetAttribute(if isLeap then BossConstants.LEAP_TARGET_ATTRIBUTE else BossConstants.LASER_TARGET_ATTRIBUTE)
	return type(target) ~= "number" or target == player.UserId
end

-- What the pointer helps find: the boss. But a leap comes down elsewhere. Its
-- target is standing in the circle and needs to know where the boss is coming
-- from; anyone else needs to know where the circle is.
local function dangerOf(warning: Warning): Vector3
	local landing = warning.boss:GetAttribute(BossConstants.LEAP_TO_ATTRIBUTE)
	if warning.attack == BossConstants.LEAP_SLAM_ATTACK and not warning.isTarget and typeof(landing) == "Vector3" then
		return landing
	end
	return warning.boss:GetPivot().Position
end

local function finish()
	local warning = current
	if warning then
		current = nil
		stopSound(warning)
		handle:hide()
	end
end

-- Under whatever else is up there: the "mind full" line, which is in HudGui and
-- so starts below the top bar, and the bomb's letter strip, since a laser can
-- come before the word is spelled. The strip is in screen pixels.
local function cardTop(): number
	local top = C.CARD_TOP
	if session.mindFullManager:isMindFull() then
		top += GuiService:GetGuiInset().Y / hudScale.Scale
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local strip = playerGui and playerGui:FindFirstChild(BombClientConstants.HUD_GUI_NAME)
	if not strip or not strip:IsA("ScreenGui") or not strip.Enabled then
		return top
	end
	local stripBottom = GuiService:GetGuiInset().Y
		+ BombClientConstants.HUD_TOP_PX
		+ BombClientConstants.HUD_SLOTS_HEIGHT_PX
		+ BombClientConstants.HUD_NOTE_HEIGHT_PX
	return math.max(top, stripBottom / hudScale.Scale + C.CARD_GAP)
end

local function begin(boss: Model, attack: string, endsAt: number, serverNow: number)
	finish()
	local warning: Warning = {
		boss = boss,
		attack = attack,
		endsAt = endsAt,
		totalSec = endsAt - serverNow,
		isTarget = isTargetOf(boss, attack),
		threads = {},
	}
	current = warning
	handle:setCardTop(cardTop())
	handle:show(C.ATTACKS[attack] or C.UNKNOWN, warning.isTarget)
	startSound(warning)
	log:info(string.format("%s lands in %.2f s", attack, warning.totalSec))
end

-- Where on the screen to point at `at`, nil when it is in view. Ahead is up
-- and behind is down, like a compass.
local function pointerTo(camera: Camera, at: Vector3): (Vector2?, number)
	local _, inView = camera:WorldToViewportPoint(at)
	if inView then
		return nil, 0
	end
	local offset = camera.CFrame:PointToObjectSpace(at)
	local bearing = math.atan2(offset.X, -offset.Z)
	local x, y = math.sin(bearing), -math.cos(bearing)
	local reach = CENTRE.X / math.max(math.abs(x), math.abs(y))
	local edge = CENTRE + Vector2.new(x, y) * reach
	return Vector2.new(
		math.clamp(edge.X, C.POINTER_MIN.X, C.POINTER_MAX.X),
		math.clamp(edge.Y, C.POINTER_MIN.Y, C.POINTER_MAX.Y)
	), math.deg(bearing)
end

local function draw(warning: Warning, serverNow: number)
	local left = warning.endsAt - serverNow
	local age = warning.totalSec - left
	local reduced = Settings.isReducedVfx()
	handle:setTimeLeft(left / warning.totalSec)
	local isTarget = isTargetOf(warning.boss, warning.attack)
	if isTarget ~= warning.isTarget then
		warning.isTarget = isTarget
		handle:show(C.ATTACKS[warning.attack] or C.UNKNOWN, isTarget)
	end
	handle:setCardScale(
		if reduced then 1 else 1 + (C.POP_SCALE - 1) * (1 - math.clamp(age / C.POP_SEC, 0, 1))
	)

	local camera = workspace.CurrentCamera
	if camera then
		local position, bearing = pointerTo(camera, dangerOf(warning))
		local throb = if reduced then 0 else C.POINTER_THROB * math.sin(age * C.POINTER_THROB_HZ * TAU)
		handle:setPointer(position, bearing, 1 + throb)
	end
end

local renderConnection = RunService.RenderStepped:Connect(function()
	local serverNow = workspace:GetServerTimeNow()
	for _, boss in CollectionService:GetTagged(SkillConstants.BOSS_TAG) do
		local attack, endsAt = comingFrom(boss, serverNow)
		if attack and boss:IsA("Model") and boss:IsDescendantOf(workspace) then
			local warning = current
			if not warning or warning.boss ~= boss or warning.endsAt ~= endsAt then
				begin(boss, attack, endsAt, serverNow)
			end
			draw(current :: Warning, serverNow)
			return
		end
	end
	finish()
end)

script.Destroying:Connect(function()
	renderConnection:Disconnect()
	finish()
	for _, kept in soundsOf do
		for _, sound in kept do
			sound:Destroy()
		end
	end
	handle:destroy()
end)

log:info("ready")
