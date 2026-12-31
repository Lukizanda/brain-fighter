--!strict

----------------------------------------------------------------------
-- BossHudGui
----------------------------------------------------------------------
-- Boss health bar + phase indicator mounted in its own ScreenGui.
-- Listens to BossHealthChanged and BossPhaseChanged RemoteEvents from
-- BossService.
--
-- Hidden until a boss spawns (BossPhaseChanged fires with index ≥ 1).
-- Hides again when the boss is defeated (phase index = 0).
-- A player who enters mid-fight is sent the current state by the server
-- (Boss/Scripts/BossHudSync), so health and phase are not looked up here. The word
-- ward's message is read off the boss's own attributes.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")

local Arena             = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossConstants     = require(ReplicatedStorage.Shared.Boss.BossConstants)
local SkillConstants    = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local Logger            = require(ReplicatedStorage.Shared.Core.Logger)
local HudConstants       = require(ReplicatedStorage.Shared.Hud.HudConstants)
local HudGate            = require(ReplicatedStorage.Shared.Hud.HudGate)
local HudLayoutManager   = require(ReplicatedStorage.Shared.Hud.HudLayoutManager)
local BossHudBuilder     = require(ReplicatedStorage.Shared.Hud.BossHudBuilder)
local BossHudConfig      = require(ReplicatedStorage.Shared.Hud.BossHudConfig)

local bossEvents        = ReplicatedStorage.Shared.Boss.BossEvents
local BossHealthChanged = bossEvents.BossHealthChanged :: RemoteEvent
local BossPhaseChanged  = bossEvents.BossPhaseChanged  :: RemoteEvent
local BossGrew          = bossEvents.BossGrew          :: RemoteEvent

local log = Logger.new("BossHudGui")

-- ---------------------------------------------------------------
-- GUI Construction
-- ---------------------------------------------------------------

local handle = BossHudBuilder.build()
-- Own ScreenGui so we can use IgnoreGuiInset=true and sit flush at the
-- top of the screen where the round timer used to live.
handle.screenGui.DisplayOrder = HudConstants.LAYERS.Overlay
handle.screenGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

-- Round and competition chrome: no meaning in the hub.
HudGate.bindScreenGui(handle.screenGui, HudGate.Policy.ArenaOnly)
HudLayoutManager:attachScale(handle.screenGui)

-- ---------------------------------------------------------------
-- Debug hotkey (Studio only)
-- ---------------------------------------------------------------

if RunService:IsStudio() then
	local phaseDebugVisible = false

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end
		if input.KeyCode == BossHudConfig.PHASE_DEBUG_KEY then
			phaseDebugVisible = not phaseDebugVisible
			handle.phaseLabel.Visible = phaseDebugVisible
			log:info("phase label " .. (phaseDebugVisible and "ON" or "OFF"))
		end
	end)
end

-- ---------------------------------------------------------------
-- Remote event connections
-- ---------------------------------------------------------------

BossHealthChanged.OnClientEvent:Connect(function(
	currentHP: number,
	maxHP: number,
	phaseIndex: number,
	fighters: number?
)
	if phaseIndex == 0 then
		-- Boss defeated
		handle:setFighters(1)
		handle:setShown(false)
		return
	end

	handle:setShown(true)
	local fraction = if maxHP > 0 then currentHP / maxHP else 0
	handle:setHealthFraction(fraction)
	handle:setPhase(phaseIndex)
	handle:setFighters(fighters or 1)
end)

BossGrew.OnClientEvent:Connect(function(fighters: number, addedHealth: number)
	handle:setFighters(fighters)
	handle:pulseGrowth(addedHealth)
end)

BossPhaseChanged.OnClientEvent:Connect(function(phaseIndex: number)
	if phaseIndex == 0 then
		handle:setShown(false)
	else
		handle:setShown(true)
		handle:setPhase(phaseIndex)
	end
end)

-- ---------------------------------------------------------------
-- Word ward: read off the boss itself, so a late joiner sees it too
-- ---------------------------------------------------------------

local player = Players.LocalPlayer

local function refreshWard()
	local lettersLeft = 0
	for _, boss in CollectionService:GetTagged(SkillConstants.BOSS_TAG) do
		local left = boss:GetAttribute(BossConstants.WARD_LETTERS_LEFT_ATTRIBUTE)
		if type(left) == "number" and Arena.idOf(boss) == Arena.idOf(player) then
			lettersLeft = left
		end
	end
	handle:setWardLetters(lettersLeft)
end

local function watchBoss(boss: Instance)
	-- Dropped with the boss when it is destroyed.
	boss:GetAttributeChangedSignal(BossConstants.WARD_LETTERS_LEFT_ATTRIBUTE):Connect(refreshWard)
	refreshWard()
end

CollectionService:GetInstanceAddedSignal(SkillConstants.BOSS_TAG):Connect(watchBoss)
CollectionService:GetInstanceRemovedSignal(SkillConstants.BOSS_TAG):Connect(refreshWard)
player:GetAttributeChangedSignal(Arena.ID_ATTRIBUTE):Connect(refreshWard)
for _, boss in CollectionService:GetTagged(SkillConstants.BOSS_TAG) do
	watchBoss(boss)
end

-- A player who leaves mid-fight is off the roster before the boss goes, so
-- no "defeated" reaches them. Without this the old bar is waiting on their
-- next arena entry, before that arena has a boss.
HudGate.stateChanged:Connect(function()
	if not HudGate.isInArena() then
		handle:setFighters(1)
		handle:setShown(false)
	end
end)
