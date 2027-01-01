--!strict

----------------------------------------------------------------------
-- BossDialogueConfig
----------------------------------------------------------------------
-- What Professor Brain says during a fight, when, and how his speech bubble
-- looks.
--
-- To add, change or remove a line, edit the lists in TRIGGERS: nothing else
-- needs to know. Keep a line under MAX_LINE_CHARS, so it can be read before
-- the next attack. `BossDialogueRules` picks the lines; `BossDialogueGui`
-- notices the moments.
--
-- Pixel values are authored at HudConstants.REFERENCE_HEIGHT.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local BossIntroConfig = require(script.Parent.BossIntroConfig)

export type Trigger = {
	-- The highest one waiting is said. BIG_PRIORITY and up also cuts a smaller
	-- line short and needs only BIG_GAP_SEC of quiet first.
	priority: number,
	-- How often he says anything at all about it: 1 = every time.
	chance: number,
	-- From the moment itself to the line.
	delaySec: number,
	-- How long the line may be held up (by a warning, by another line) before
	-- it is too late to say.
	waitSec: number,
	lines: { string },
	-- How he sounds saying it: one of these is picked for each line. Empty =
	-- in silence.
	mumbleSoundIds: { string },
}

local SFX = VfxConfig.SFX
local SMUG = { SFX.bossTalkSmug1, SFX.bossTalkSmug2, SFX.bossTalkSmug3 }
local ANGRY = { SFX.bossTalkAngry1, SFX.bossTalkAngry2, SFX.bossTalkAngry3 }
local SURPRISED = { SFX.bossTalkSurprised1, SFX.bossTalkSurprised2 }
local HURT = { SFX.bossTalkHurt1, SFX.bossTalkHurt2, SFX.bossTalkHurt3 }

local BIG_PRIORITY = 3
-- The opening's tip fades before he speaks.
local AFTER_TIP_SEC = 0.3

-- An attack's line comes as the attack does, once its warning is gone.
local function attackTrigger(lines: { string }): Trigger
	return { priority = 1, chance = 0.35, delaySec = 0.3, waitSec = 1, lines = lines, mumbleSoundIds = SMUG }
end

local triggers: { [string]: Trigger } = {
	-- The players have been let go, and have read the opening's tip.
	waking = {
		priority = BIG_PRIORITY,
		chance = 1,
		delaySec = BossIntroConfig.TIP_SEC + AFTER_TIP_SEC,
		waitSec = 4,
		mumbleSoundIds = SURPRISED,
		lines = {
			"Who woke me up? I was dreaming of dictionaries!",
			"Is it lunch time? I smell fresh letters!",
			"BURP! Pardon me. That was a long word.",
			"Yum! You look like you know tasty words.",
		},
	},

	-- Attacks, by the name the server gives them.
	[BossConstants.EYE_LASER_ATTACK] = attackTrigger({
		"Eye see you!",
		"I before E, except after ZAP!",
		"Look into my eyes. No, really!",
	}),
	[BossConstants.BOMB_LOB_ATTACK] = attackTrigger({
		"Word scramble! I like mine with toast.",
		"Oops. I burped up a word!",
		"Bet you can't spell THIS one!",
	}),
	[BossConstants.GROUND_SLAM_ATTACK] = attackTrigger({
		"That's what I call a full STOMP!",
		"BOOM! Four letters. Very filling.",
		"Make room! I'm a heavy reader!",
	}),
	[BossConstants.LEAP_SLAM_ATTACK] = attackTrigger({
		"Special delivery: one heavy thinker!",
		"I jumped to a conclusion!",
		"Look out below! Big brain coming down!",
	}),

	wardUp = {
		priority = BIG_PRIORITY,
		chance = 1,
		delaySec = 0.4,
		waitSec = 3,
		mumbleSoundIds = SMUG,
		lines = {
			"Don't pop my letters! They're my dessert!",
			"My lunch box is LOCKED. No snacks for you!",
			"You can't hurt me! I'm in a word bubble!",
		},
	},
	wardBroken = {
		priority = BIG_PRIORITY,
		chance = 1,
		delaySec = 0.2,
		waitSec = 2,
		mumbleSoundIds = ANGRY,
		lines = {
			"Hey! Those were my leftovers!",
			"My letters! I was saving those!",
			"Ow! You broke my spell-check!",
		},
	},
	-- Dizzy after a slam of either kind: his core is open and hits do more.
	exposed = {
		priority = 2,
		chance = 0.5,
		delaySec = 0.1,
		waitSec = 0.5,
		mumbleSoundIds = HURT,
		lines = {
			"Ouch... I bit off more than I can spell!",
			"Ugh... I have a spelling ache.",
			"Uh-oh. What's the word for dizzy?",
		},
	},
	-- He pulled in a letter and nobody popped it first.
	eating = {
		priority = 1,
		chance = 0.3,
		delaySec = 0.3,
		waitSec = 1,
		mumbleSoundIds = SMUG,
		lines = {
			"Mmm... alphabet soup!",
			"Crunchy! Needs more vowels.",
			"I eat my words. Yours too!",
			"Yum! That one was letter-licious!",
		},
	},
	frozen = {
		priority = 2,
		chance = 0.6,
		delaySec = 0.2,
		waitSec = 1,
		mumbleSoundIds = SURPRISED,
		lines = {
			"B-b-brain f-f-freeze!",
			"Who ordered the i-i-ice cream?",
			"C-c-can't spell c-c-cold!",
		},
	},
	-- The first time he is down to LOW_HEALTH and to LAST_HEALTH.
	lowHealth = {
		priority = BIG_PRIORITY,
		chance = 1,
		delaySec = 0.2,
		waitSec = 6,
		mumbleSoundIds = ANGRY,
		lines = {
			"Stop! You're giving me a headache!",
			"I'm losing my words! And my lunch!",
			"Who taught you to spell so well?",
		},
	},
	aboutToDie = {
		priority = BIG_PRIORITY + 1,
		chance = 1,
		delaySec = 0,
		waitSec = 4,
		mumbleSoundIds = HURT,
		lines = {
			"THE END? I hate that page!",
			"No fair! You studied!",
			"I can't... think of... a good... word...",
		},
	},
}

local BossDialogueConfig = {
	GUI_NAME = "BossDialogueGui",
	BUBBLE_NAME = "Bubble",
	TEXT_NAME = "Line",
	SOUND_NAME = "BossMumble",

	TRIGGERS = triggers,
	-- Shares of his health.
	LOW_HEALTH = 0.25,
	LAST_HEALTH = 0.1,

	-- ── When ───────────────────────────────────────────────────
	-- Quiet between the end of one line and the start of the next.
	GAP_SEC = 12,
	BIG_PRIORITY = BIG_PRIORITY,
	BIG_GAP_SEC = 1,
	-- A line this late is only the network: it is timed from when it was due,
	-- so every player reads it at the same moment.
	SYNC_GRACE_SEC = 0.5,

	-- ── How long ───────────────────────────────────────────────
	TYPE_CHARS_PER_SEC = 35,
	-- Once it is all there: this, plus this for each character.
	HOLD_SEC = 1,
	HOLD_SEC_PER_CHAR = 0.045,
	MAX_LINE_CHARS = 50,

	-- ── Mumble ─────────────────────────────────────────────────
	MUMBLE_VOLUME = 1,
	-- Each line is said a little higher or lower.
	MUMBLE_SPEED_MIN = 0.92,
	MUMBLE_SPEED_MAX = 1.08,
	-- Studs: full volume within the first, silent past the second.
	MUMBLE_ROLLOFF_MIN = 60,
	MUMBLE_ROLLOFF_MAX = 400,

	-- ── The bubble ─────────────────────────────────────────────
	FONT = BossIntroConfig.TEXT_FONT,
	TEXT_SIZE = 34,
	TEXT_COLOR = Color3.fromRGB(44, 18, 34),
	BUBBLE_COLOR = Color3.fromRGB(255, 250, 236),
	STROKE_COLOR = BossIntroConfig.STROKE_COLOR,
	STROKE = 5,
	CORNER = UDim.new(0, 26),
	-- A longer line wraps.
	TEXT_MAX_WIDTH = 340,
	-- Room for a line to come out a little wider on screen than measured.
	TEXT_SLACK = 1.06,
	PADDING = Vector2.new(26, 16),
	-- The side of the square that makes the tail, and how far it sticks out.
	TAIL_SIDE = 30,
	TAIL_REACH = 20,
	-- The tail keeps this far from the bubble's corners.
	TAIL_INSET = 44,
	-- The HUD shrinks with the screen; the bubble no further than this, so it
	-- can still be read on a phone.
	MIN_SCALE = 0.5,

	POP_SEC = 0.16,
	POP_OVERSHOOT = 0.12,
	CLOSE_SEC = 0.1,

	-- ── Where ──────────────────────────────────────────────────
	-- Over his head, or beside or under him when something is in the way up
	-- there. Studs from the middle of the boss.
	SIDE_STUDS = 9,
	SIDE_UP_STUDS = 3,
	UNDER_STUDS = 6,
	-- And this far to one side: the player stands straight under him.
	UNDER_SIDE_STUDS = 7,
	GAP = 10,
	-- While he is out of view it waits at the edge of the screen nearest him,
	-- at the first of these heights with nothing in the way.
	EDGE_HEIGHTS = { 0.4, 0.5, 0.3, 0.6 },
	-- The bubble stays inside these shares of the screen: off the energy orbs
	-- on the right and the thumbs below. Its top is the top bar's.
	AREA_LEFT = 0.02,
	AREA_RIGHT = 0.87,
	AREA_BOTTOM = 0.68,
	-- What it would rather not cover, worst first.
	HUD_WEIGHT = 6,
	LETTER_WEIGHT = 4,
	-- A letter further than this many studs away is smaller, and matters less
	-- by the square of the distance.
	LETTER_NEAR_STUDS = 40,
	BOSS_WEIGHT = 3,
	PLAYER_WEIGHT = 2,
	LABEL_WEIGHT = 2,
	-- Under him, the tail is by the player's head: it reads as the player
	-- talking, so only when everywhere else is worse.
	UNDER_WEIGHT = 8,
	-- Being pushed its own height away from him by the edge of the area.
	PUSHED_WEIGHT = 2,
	-- Studs, half the height of each.
	LETTER_RADIUS = 2,
	BOSS_RADIUS = 5,
	PLAYER_RADIUS = 1,
	-- How often it looks, and how long it stays put once it has moved.
	LOOK_EVERY_SEC = 0.25,
	STAY_SEC = 1,
	-- How fast it slides to a new place (1/s).
	SLIDE_RATE = 14,
}

return BossDialogueConfig
