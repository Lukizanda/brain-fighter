--!strict

----------------------------------------------------------------------
-- CutsceneSkipConfig
----------------------------------------------------------------------
-- The Skip button over a cutscene: its words, look and place. Sized as a share
-- of the screen like the rest of a cutscene (BossIntroConfig).
----------------------------------------------------------------------

local BossIntroConfig = require(script.Parent.BossIntroConfig)
local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

return {
	-- Not at once: players are still clicking letters when the boss dies.
	DELAY_SEC = 1,

	KEY = Enum.KeyCode.X,
	GAMEPAD_KEY = Enum.KeyCode.ButtonX,

	TEXT = L("cutscene.skip", "Skip"),
	-- With a keyboard: the text, then the key.
	KEY_FORMAT = L("cutscene.skip_key", "{1} [{2}]"),
	-- With friends there: the text, then how many have asked, of how many.
	TALLY_FORMAT = L("cutscene.skip_tally", "{1} ({2}/{3})"),
	WAITING_TEXT = L("cutscene.waiting", "Waiting"),

	-- In the top bar, on the right: clear of Roblox's own buttons, the captions
	-- and a phone's jump button.
	ANCHOR = Vector2.new(1, 0),
	POSITION = UDim2.fromScale(0.98, 0.02),
	SIZE = UDim2.fromScale(0.15, 0.09),
	-- Still a finger wide on a phone.
	MIN_SIZE_PX = Vector2.new(120, 42),
	TEXT_HEIGHT = 0.6,

	FONT = BossIntroConfig.TEXT_FONT,
	TEXT_COLOR = Color3.fromRGB(255, 255, 255),
	FILL_COLOR = Color3.fromRGB(58, 62, 78),
	FILL_TRANSPARENCY = 0.15,
	WAITING_TRANSPARENCY = 0.6,
	CORNER = UDim.new(0.3, 0),
}
