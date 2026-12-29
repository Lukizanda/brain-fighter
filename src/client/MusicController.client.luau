--!strict

----------------------------------------------------------------------
-- MusicController
----------------------------------------------------------------------
-- Plays the background music on this client. Nothing else plays music, and
-- nothing else writes the instances in the folder it makes.
--
-- Signal path, one writer and one job per volume:
--   AudioPlayer (one per track; crossfade) → Dip (big boss moments)
--     → Setting (the Music slider) → AudioDeviceOutput
-- The Sound effects slider only routes `Sound` instances, so the two
-- sliders stay independent.
--
-- Which track: `Music.trackFor`, fed by the player's PlayerState / ArenaId
-- attributes and the arena slot's Mode, as ArenaLighting does. Whether a boss
-- is alive comes from BossHealthChanged, which the server sends to the
-- arena's roster and to anyone joining mid-fight; unlike the boss Model it
-- does not depend on what has streamed in.
--
-- A track starts from its first bar each time it is entered, unless it is
-- wanted again while still fading out. Design: wiki/design/music.md.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Music = require(ReplicatedStorage.Shared.Music)
local MusicConstants = require(ReplicatedStorage.Shared.Music.MusicConstants)
local Settings = require(ReplicatedStorage.Shared.Settings)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)

local BossHealthChanged = ReplicatedStorage.Shared.Boss.BossEvents.BossHealthChanged :: RemoteEvent

local log = Logger.new("MusicController")

local C = MusicConstants
local player = Players.LocalPlayer
local holder = Settings.localHolder()

-- The phase index BossHealthChanged carries once the boss is gone.
local PHASE_DEFEATED = 0

local connections: { RBXScriptConnection } = {}

----------------------------------------------------------------------
-- Signal path
----------------------------------------------------------------------

local folder = Instance.new("Folder")
folder.Name = C.FOLDER_NAME

local function wire(source: Instance, target: Instance)
	local connection = Instance.new("Wire")
	connection.SourceInstance = source
	connection.TargetInstance = target
	connection.Parent = source
end

local function settingGain(): number
	return Settings.volumeToGain(Settings.read(holder, Settings.Keys.MusicVolume))
end

local output = Instance.new("AudioDeviceOutput")
output.Parent = folder

local settingFader = Instance.new("AudioFader")
settingFader.Name = "Setting"
settingFader.Volume = settingGain()
settingFader.Parent = folder
wire(settingFader, output)

local dipFader = Instance.new("AudioFader")
dipFader.Name = "Dip"
dipFader.Parent = folder
wire(dipFader, settingFader)

local players: { [string]: AudioPlayer } = {}
for name, track in C.TRACKS do
	local audio = Instance.new("AudioPlayer")
	audio.Name = name
	audio.Volume = 0
	audio.Looping = true
	audio.LoopRegion = track.loopRegion
	audio.Asset = track.asset
	audio.Parent = folder
	wire(audio, dipFader)
	players[name] = audio
end

folder.Parent = SoundService

----------------------------------------------------------------------
-- Tracks
----------------------------------------------------------------------

local current: string? = nil
local fades: { [string]: Tween } = {}
local bossAlive = false

local function fade(name: string, volume: number, seconds: number): Tween
	local running = fades[name]
	if running then
		running:Cancel()
	end
	local tween = TweenService:Create(
		players[name],
		TweenInfo.new(seconds, Enum.EasingStyle.Linear),
		{ Volume = volume }
	)
	fades[name] = tween
	tween:Play()
	return tween
end

local function fadeOut(name: string)
	local tween = fade(name, 0, C.FADE_OUT_SEC)
	tween.Completed:Once(function(state: Enum.PlaybackState)
		-- Cancelled means the track was wanted again.
		if state == Enum.PlaybackState.Completed then
			players[name]:Stop()
		end
	end)
end

-- Runs in its own thread: a track may still be loading when it is wanted.
local function fadeIn(name: string)
	local audio = players[name]
	local track = C.TRACKS[name]
	local waitedSec = 0
	local warned = false
	while not audio.IsReady do
		waitedSec += task.wait()
		if current ~= name then
			return
		end
		if waitedSec > C.LOAD_WARN_SEC and not warned then
			warned = true
			log:warn(string.format("%s has not loaded after %d s", name, C.LOAD_WARN_SEC))
		end
	end
	if not audio.IsPlaying then
		audio.TimePosition = track.loopRegion.Min
		audio:Play()
	end
	fade(name, C.TRACK_VOLUME, track.fadeInSec)
end

local function refresh()
	local state = player:GetAttribute(Arena.STATE_ATTRIBUTE)
	local arenaId = Arena.idOf(player)
	local wanted = Music.trackFor({
		state = if type(state) == "string" then state else nil,
		arenaId = arenaId,
		mode = Arena.slotModeOf(arenaId),
		bossAlive = bossAlive,
	})
	if wanted == current then
		return
	end
	local previous = current
	current = wanted
	if previous then
		fadeOut(previous)
	end
	if wanted then
		task.spawn(fadeIn, wanted)
	end
	log:info(string.format("music %s -> %s", previous or "silence", wanted or "silence"))
end

table.insert(connections, BossHealthChanged.OnClientEvent:Connect(function(
	_health: number,
	_maxHealth: number,
	phaseIndex: number
)
	local alive = phaseIndex ~= PHASE_DEFEATED
	if alive ~= bossAlive then
		bossAlive = alive
		refresh()
	end
end))
table.insert(connections, player:GetAttributeChangedSignal(Arena.STATE_ATTRIBUTE):Connect(function()
	-- Leaving mid-fight takes the player off the roster before the boss goes,
	-- so no "defeated" reaches them (BossHudGui does the same). Cleared only
	-- here: the boss message can arrive just ahead of the InArena state.
	if player:GetAttribute(Arena.STATE_ATTRIBUTE) ~= Arena.PlayerState.InArena then
		bossAlive = false
	end
	refresh()
end))
table.insert(connections, player:GetAttributeChangedSignal(Arena.ID_ATTRIBUTE):Connect(refresh))
-- A slot can stream in after the attributes change.
table.insert(connections, CollectionService:GetInstanceAddedSignal(Arena.SLOT_TAG):Connect(refresh))

----------------------------------------------------------------------
-- Dip under the word ward going up
----------------------------------------------------------------------

local dipTween: Tween? = nil
local dipThread: thread? = nil

local function fadeDip(volume: number, seconds: number)
	if dipTween then
		dipTween:Cancel()
	end
	local tween = TweenService:Create(dipFader, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { Volume = volume })
	dipTween = tween
	tween:Play()
end

local function dip()
	if dipThread then
		pcall(task.cancel, dipThread)
	end
	fadeDip(C.DIP_VOLUME, C.DIP_ATTACK_SEC)
	dipThread = task.delay(C.DIP_ATTACK_SEC + C.DIP_HOLD_SEC, function()
		dipThread = nil
		fadeDip(1, C.DIP_RELEASE_SEC)
	end)
end

local function watchWard(boss: Instance)
	-- Dropped with the boss when it is destroyed.
	boss:GetAttributeChangedSignal(BossConstants.WARD_UP_ATTRIBUTE):Connect(function()
		if boss:GetAttribute(BossConstants.WARD_UP_ATTRIBUTE) == true and Arena.idOf(boss) == Arena.idOf(player) then
			dip()
		end
	end)
end

table.insert(connections, CollectionService:GetInstanceAddedSignal(SkillConstants.BOSS_TAG):Connect(watchWard))
for _, boss in CollectionService:GetTagged(SkillConstants.BOSS_TAG) do
	watchWard(boss)
end

----------------------------------------------------------------------
-- Music slider
----------------------------------------------------------------------

table.insert(connections, Settings.changed(holder, Settings.Keys.MusicVolume):Connect(function()
	settingFader.Volume = settingGain()
end))

-- Rojo replaces this script on every sync; drop what it made.
script.Destroying:Connect(function()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if dipThread then
		pcall(task.cancel, dipThread)
	end
	folder:Destroy()
end)

refresh()
log:info(string.format("ready — setting %.2f, %s", settingFader.Volume, current or "silence"))
