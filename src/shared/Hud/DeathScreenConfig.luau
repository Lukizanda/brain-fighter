--!strict

----------------------------------------------------------------------
-- DeathScreenConfig
----------------------------------------------------------------------
-- Tunable constants for the death overlay + respawn countdown, and for the card
-- of a player who is not coming back this round.
----------------------------------------------------------------------

local HudTheme = require(script.Parent.HudTheme)
local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local DeathScreenConfig = {
	COUNTDOWN_SIZE = UDim2.new(0, 300, 0, 50),
	COUNTDOWN_POSITION = UDim2.new(0.5, -150, 0.4, 0),
	COUNTDOWN_TEXT_COLOR = HudTheme.COLOR.TEXT,
	COUNTDOWN_TEXT_SIZE = HudTheme.TYPE.HEADLINE,
	ELIMINATED_TEXT = L("death.eliminated", "Eliminated"),
	RESPAWN_FORMAT = L("death.back_in", "Back in {1:int}..."),
	RESPAWN_NOW_TEXT = L("death.respawn_now", "Here you go!"),

	-- Out of the round for good (sudden death): a card low on the screen, clear
	-- of the fight being watched.
	OUT_TEXT = L("death.out", "You're out!"),
	WATCHING_FORMAT = L("death.watching", "Watching {1}"),
	OUT_CARD_SIZE = UDim2.fromOffset(420, 92),
	OUT_CARD_POSITION = UDim2.fromScale(0.5, 0.71),
	OUT_TITLE_TEXT_SIZE = HudTheme.TYPE.HEADLINE,
	OUT_TITLE_SHARE = 0.56,
	OUT_LINE_TEXT_SIZE = HudTheme.TYPE.LABEL,
	OUT_LINE_COLOR = HudTheme.COLOR.TEXT_MUTED,
	OUT_INSET = 16,
	OUT_TOUCH_SCALE = 1.5,

	-- Countdown re-render cadence. Coarser than a frame since the label
	-- only shows whole seconds.
	TICK_SEC = 0.1,
}

return DeathScreenConfig
