--!strict

----------------------------------------------------------------------
-- DeathScreenConfig
----------------------------------------------------------------------
-- Tunable constants for the death overlay + respawn countdown.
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
	-- Countdown re-render cadence. Coarser than a frame since the label
	-- only shows whole seconds.
	TICK_SEC = 0.1,
}

return DeathScreenConfig
