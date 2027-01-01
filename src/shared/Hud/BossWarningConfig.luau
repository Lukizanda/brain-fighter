--!strict

----------------------------------------------------------------------
-- BossWarningConfig
----------------------------------------------------------------------
-- The warning a player gets before every boss attack: what each attack is
-- called, what to do about it, its colour and its opening sound, and how the
-- card and the off-screen pointer look.
--
-- The colours are the body tells' own (client/Vfx/BossPoses), so the card,
-- the pointer and the boss agree. The icon and the words say it again for a
-- player who cannot tell the colours apart.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local HudConstants = require(script.Parent.HudConstants)
local HudTheme = require(script.Parent.HudTheme)
local MindFullIndicatorConfig = require(script.Parent.MindFullIndicatorConfig)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)

-- The opening sound of a warning. It is heard the same wherever the boss is;
-- the boss's own charge or rise, in the world, says where.
export type WarningSound = {
	soundId: string,
	volume: number,
	speed: number,
	-- Seconds into the file to start from: past a quiet build-up.
	startSec: number,
	-- When it plays, in seconds from the start of the warning.
	beats: { number },
}

export type AttackWarning = {
	icon: string,
	title: string,
	advice: string,
	-- Shown to the players an aimed attack is not aimed at.
	adviceNotTarget: string?,
	color: Color3,
	sound: WarningSound?,
}

local SFX = VfxConfig.SFX

-- Under the boss bar and the "mind full" line, which share the top middle.
local CARD_GAP = 8
local CARD_TOP = HudConstants.REGIONS.TopCenter.Position.Y.Offset + MindFullIndicatorConfig.HEIGHT + CARD_GAP

local attacks: { [string]: AttackWarning } = {
	[BossConstants.EYE_LASER_ATTACK] = {
		icon = "👁",
		title = "EYE LASER",
		advice = "Run or hide!",
		adviceNotTarget = "Stay out of the beam!",
		color = Color3.fromRGB(255, 60, 40),
		-- His voice, hissing upward. The charge itself is at the boss.
		sound = {
			soundId = SFX.bossWarnLaser,
			volume = 1,
			speed = 1,
			startSec = 0,
			beats = { 0 },
		},
	},
	[BossConstants.BOMB_LOB_ATTACK] = {
		icon = "💣",
		title = "WORD BOMB",
		advice = "Get ready to spell it!",
		color = Color3.fromRGB(180, 100, 240),
		-- Once for each gulp of the body (Telegraph), which peak at 0.35 and
		-- 0.92 s; the swallow takes 0.05 s to get going.
		sound = {
			soundId = SFX.bossWarnBomb,
			volume = 1,
			speed = 1,
			startSec = 0,
			beats = { 0.3, 0.87 },
		},
	},
	[BossConstants.GROUND_SLAM_ATTACK] = {
		icon = "💥",
		title = "GROUND SLAM",
		advice = "Get away from the boss!",
		color = Color3.fromRGB(255, 150, 40),
		-- The floor cracks, over the boss's own rising growl.
		sound = {
			soundId = SFX.bossWarnSlam,
			volume = 1,
			speed = 1,
			startSec = 0,
			beats = { 0 },
		},
	},
	-- The same trouble as the slam, so the same look and sound; what to do is not.
	[BossConstants.LEAP_SLAM_ATTACK] = {
		icon = "💥",
		title = "JUMP SLAM",
		advice = "Get out of the circle!",
		adviceNotTarget = "Stay out of the circle!",
		color = Color3.fromRGB(255, 150, 40),
		sound = {
			soundId = SFX.bossWarnSlam,
			volume = 1,
			speed = 1,
			startSec = 0,
			beats = { 0 },
		},
	},
	[BossConstants.VOLLEY_ATTACK] = {
		icon = "🔥",
		title = "FIREBALLS",
		advice = "Keep moving!",
		color = Color3.fromRGB(255, 90, 40),
	},
}

local BossWarningConfig = {
	GUI_NAME = "BossWarningGui",
	CARD_NAME = "Card",
	POINTER_NAME = "Pointer",
	SOUND_NAME = "BossWarningSound",

	ATTACKS = attacks,
	-- An attack with no entry of its own.
	UNKNOWN = {
		icon = "!",
		title = "BOSS ATTACK",
		advice = "Watch out!",
		color = Color3.fromRGB(255, 90, 40),
	} :: AttackWarning,

	-- With less of the warning left than this when a client first sees it, the
	-- opening sound would land on the attack itself.
	SOUND_MIN_LEFT_SEC = 0.5,

	-- ── The card ───────────────────────────────────────────────
	CARD_SIZE = Vector2.new(460, 92),
	CARD_TOP = CARD_TOP,
	CARD_GAP = CARD_GAP,
	CARD_RADIUS = HudTheme.RADIUS.MEDIUM,
	-- The pale face of the pointer, so a dark icon shows on it.
	ICON_BACK_COLOR = HudTheme.COLOR.CARD_TOP,
	-- The card's icon sits on a disc of the attack's colour, rimmed in ink.
	ICON_DISC_SIZE = UDim2.new(0, 58, 0, 58),
	ICON_DISC_POSITION = UDim2.new(0, 14, 0, 10),
	ICON_RIM_COLOR = HudTheme.COLOR.INK,
	ICON_RIM = HudTheme.STROKE.PANEL,
	-- The icon's share of its disc.
	ICON_SHARE = 0.74,
	TITLE_SIZE = UDim2.new(1, -100, 0, 40),
	TITLE_POSITION = UDim2.new(0, 86, 0, 6),
	TITLE_TEXT_SIZE = HudTheme.TYPE.HEADLINE,
	ADVICE_SIZE = UDim2.new(1, -100, 0, 24),
	ADVICE_POSITION = UDim2.new(0, 86, 0, 45),
	ADVICE_COLOR = HudTheme.COLOR.TEXT_ON_CARD,
	FONT = HudTheme.FONT.DISPLAY,
	ADVICE_FONT = HudTheme.FONT.BODY,
	-- Empties as the attack comes: gone is now.
	TIMER_HEIGHT = 8,
	TIMER_INSET = 12,
	TIMER_BOTTOM = 12,
	TIMER_BACK_COLOR = Color3.fromRGB(70, 60, 66),

	-- It lands a size up and settles. Reduced effects leaves this out.
	POP_SCALE = 1.25,
	POP_SEC = 0.18,

	-- ── The pointer, while the boss is out of view ─────────────
	POINTER_DIAMETER = 84,
	POINTER_ARROW = "▲",
	POINTER_ARROW_SIZE = 88,
	-- From the middle of the pointer to the middle of its arrow.
	POINTER_ARROW_REACH = 64,
	POINTER_STROKE = 4,
	-- Where the pointer may sit, in shares of the screen: clear of the card
	-- above, the buttons below and the energy orbs on the right.
	POINTER_MIN = Vector2.new(0.08, 0.38),
	POINTER_MAX = Vector2.new(0.8, 0.72),
	-- It throbs by this share of its size, this often. Reduced effects holds
	-- it still.
	POINTER_THROB = 0.12,
	POINTER_THROB_HZ = 3,
}

return BossWarningConfig
