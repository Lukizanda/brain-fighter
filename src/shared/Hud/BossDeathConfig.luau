--!strict

----------------------------------------------------------------------
-- BossDeathConfig
----------------------------------------------------------------------
-- What the boss's death cutscene says. It is drawn with the opening's builder
-- and looks (BossIntroBuilder, BossIntroConfig).
----------------------------------------------------------------------

local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local BossDeathConfig = {
	GUI_NAME = "BossDeathGui",
	NAME = L("boss.victory", "VICTORY!"),
	TITLE = L("boss.death_title", "Professor Brain is at a loss for words!"),
}

return BossDeathConfig
