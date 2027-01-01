--!strict

----------------------------------------------------------------------
-- BossHudConfig
----------------------------------------------------------------------
-- Tunable constants for the boss health bar + phase indicator.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WardConstants = require(ReplicatedStorage.Shared.BlockSpawner.WardConstants)
local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local HudTheme = require(script.Parent.HudTheme)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

local L = Locale.line

-- Share of the top row the name takes; what shows beside it starts after this.
local NAME_SHARE = 0.32
local AFTER_NAME = NAME_SHARE + 0.01

local BossHudConfig = {
	PHASE_LABELS = { "I", "II", "III", "IV", "V" },
	BAR_TWEEN = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),

	CONTAINER_SIZE = UDim2.new(0.4, 0, 0, 74),
	-- Below the round timer strip (RoundTimerConfig: 6 down, 50 tall), which
	-- shares this layer.
	CONTAINER_POSITION = UDim2.new(0.5, 0, 0, 66),
	CORNER_RADIUS = HudTheme.RADIUS.MEDIUM,

	TOP_ROW_SIZE = UDim2.new(1, -24, 0, 30),
	TOP_ROW_POSITION = UDim2.new(0, 12, 0, 8),

	NAME_TEXT = BossConstants.LABEL_TEXT,
	NAME_SIZE = UDim2.fromScale(NAME_SHARE, 1),
	NAME_COLOR = HudTheme.COLOR.TEXT,
	-- The tallest any of the top row's text gets.
	TEXT_SIZE = HudTheme.TYPE.NUMERAL,

	PHASE_SIZE = UDim2.new(0, 55, 1, 0),
	PHASE_POSITION = UDim2.new(1, -55, 0, 0),
	PHASE_COLOR = HudTheme.COLOR.GOLD,
	-- The numeral is one of PHASE_LABELS.
	PHASE_FORMAT = L("boss.phase", "Phase {1}"),

	BAR_BG_SIZE = UDim2.new(1, -24, 0, 16),
	BAR_BG_POSITION = UDim2.new(0, 12, 0, 43),
	BAR_BG_COLOR = HudTheme.COLOR.BOSS_TRACK,
	BAR_CORNER_RADIUS = HudTheme.RADIUS_PILL,
	BAR_RIM_COLOR = HudTheme.COLOR.INK,
	BAR_RIM = HudTheme.STROKE.THIN,
	BAR_FILL_TOP_COLOR = HudTheme.COLOR.BOSS_TOP,
	BAR_FILL_COLOR = HudTheme.COLOR.BOSS,

	-- "×N" and the health just added, right of the name.
	SCALE_FORMAT = "×%d",
	SCALE_POSITION = UDim2.fromScale(AFTER_NAME, 0),
	SCALE_SIZE = UDim2.new(0, 44, 1, 0),
	GAIN_FORMAT = L("boss.gain_hp", "+{1:int} HP"),
	GAIN_POSITION = UDim2.new(AFTER_NAME, 48, 0, 0),
	GAIN_SIZE = UDim2.new(0, 100, 1, 0),
	SCALE_COLOR = HudTheme.COLOR.GOLD,
	-- The bar flashes gold and back, this many times.
	PULSE_TWEEN = TweenInfo.new(0.3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 2, true),
	GAIN_SHOW_SEC = 3,

	-- While the word ward holds: what to do about it, right of the name. It
	-- shares its place with GAIN, which wins for the seconds it shows.
	WARD_FORMAT = L("boss.ward_letters", "SHIELDED! Pop the {1:int} letters"),
	WARD_FORMAT_LAST = L("boss.ward_last_letter", "SHIELDED! Pop the last letter"),
	WARD_POSITION = UDim2.new(AFTER_NAME, 48, 0, 0),
	WARD_SIZE = UDim2.new(1 - AFTER_NAME, -48, 1, 0),
	WARD_COLOR = WardConstants.GLOW_COLOR,

	-- Debug-only phase label toggle, off by default (see DevDebugHotkeys).
	PHASE_DEBUG_KEY = Enum.KeyCode.Semicolon,
}

return BossHudConfig
