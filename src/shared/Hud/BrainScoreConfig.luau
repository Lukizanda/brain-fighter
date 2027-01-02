--!strict

----------------------------------------------------------------------
-- BrainScoreConfig
----------------------------------------------------------------------
-- The Brain score on the victory card: its words, sizes, timing and sounds.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)
local Locale = require(script.Parent.Parent.Localization.Locale)
local VfxConfig = require(script.Parent.Parent.Vfx.VfxConfig)

local L = Locale.line

export type SoundSpec = { soundId: string, volume: number, speed: number }

-- One tap a part, each higher than the last, then the total. Only existing sounds.
local TAP = VfxConfig.SFX.scrambleTap
local PART_SOUNDS: { SoundSpec } = {
	{ soundId = TAP, volume = 0.6, speed = 1 },
	{ soundId = TAP, volume = 0.6, speed = 1.12 },
	{ soundId = TAP, volume = 0.6, speed = 1.26 },
}
local TOTAL_SOUND: SoundSpec = { soundId = TAP, volume = 0.8, speed = 1.5 }
local BEST_SOUND: SoundSpec = { soundId = VfxConfig.SFX.scrambleDefuse, volume = 0.7, speed = 1 }

return table.freeze({
	SPEED = L("score.speed", "Speed"),
	ALIVE = L("score.alive", "Staying alive"),
	WORDS = L("score.words", "Different words"),
	SOLO_TOTAL = L("score.solo_total", "Solo score"),
	TEAM_TOTAL = L("score.team_total", "Team score"),
	NEW_BEST = L("score.new_best", "New best!"),
	NO_DEATHS = L("score.no_deaths", "No deaths"),
	ONE_DEATH = L("score.one_death", "1 death"),
	DEATHS = L("score.deaths", "{1:int} deaths"),
	ONE_WORD = L("score.one_word", "1 word"),
	WORD_COUNT = L("score.word_count", "{1:int} words"),
	TOO_LATE = L("score.too_late", "You came in near the end. Join while the boss has {1:int}% health or more to get a score!"),
	TOO_LITTLE = L("score.too_little", "No score this time. Spell {1:int} different words to get one!"),

	SEC_PER_MIN = 60,
	PARTS = 3,

	-- Seconds after the card appears. What earned the points is there from the
	-- start; the points count up one part after another. All of it has to be over
	-- well before a skipped death scene sends everyone home (SKIPPED_CARD_SEC).
	FIRST_COUNT_AT_SEC = 0.3,
	COUNT_SEC = 0.22,
	COUNT_EVERY_SEC = 0.28,
	TOTAL_COUNT_SEC = 0.25,
	BEST_AFTER_SEC = 0.05,

	ROW_HEIGHT = 44,
	ROW_GAP = 8,
	TOTAL_HEIGHT = 56,
	ROW_PAD = 14,
	ROW_RADIUS = HudTheme.RADIUS.SMALL,
	ROW_RIM = HudTheme.STROKE.THIN,
	ROW_COLOR = HudTheme.COLOR.HIGHLIGHT,
	TOTAL_COLOR = HudTheme.COLOR.GOLD_TOP,
	INK = HudTheme.COLOR.TEXT_ON_CARD,
	-- Shares of a row's width: its name, what was done, the points. A total has
	-- "New best!" in the middle.
	NAME_SHARE = 0.44,
	DETAIL_SHARE = 0.3,
	POINTS_SHARE = 0.26,

	NAME_FONT = HudTheme.FONT.DISPLAY,
	NAME_TEXT_SIZE = HudTheme.TYPE.LABEL,
	DETAIL_FONT = HudTheme.FONT.BODY,
	DETAIL_TEXT_SIZE = HudTheme.TYPE.BODY,
	POINTS_TEXT_SIZE = HudTheme.TYPE.LABEL,
	TOTAL_TEXT_SIZE = HudTheme.TYPE.HEADLINE,
	BEST_TEXT_SIZE = HudTheme.TYPE.LABEL,
	BEST_COLOR = HudTheme.COLOR.TEXT,
	BEST_TILT_DEG = -4,

	SOUND_NAME = "BrainScore",
	PART_SOUNDS = PART_SOUNDS,
	TOTAL_SOUND = TOTAL_SOUND,
	BEST_SOUND = BEST_SOUND,
})
