--!strict

----------------------------------------------------------------------
-- BossIntroConfig
----------------------------------------------------------------------
-- What the boss's opening cutscene says and how it looks. The words are the
-- user's (2027-01-01). Times count back from the end of the entrance, like
-- BossEntranceConstants. Pixel values are authored at
-- HudConstants.REFERENCE_HEIGHT.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossConstants = require(ReplicatedStorage.Shared.Boss.BossConstants)
local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

export type Caption = { fromEndSec: number, text: Locale.Line }

local BossIntroConfig = {
	-- One caption at a time, each until the next.
	STORY = {
		{ fromEndSec = 8, text = L("boss.intro.1", "Shhh... Professor Brain is asleep.") },
		{ fromEndSec = 6.1, text = L("boss.intro.2", "He ate every word in the school.") },
		{ fromEndSec = 4.2, text = L("boss.intro.3", "Now he's waking up... and he's HUNGRY!") },
	} :: { Caption },
	-- With the roar.
	NAME = BossConstants.LABEL_TEXT,
	TITLE = L("boss.title", "The Word Eater"),
	-- As the players are let go, for this long.
	TIP = L("boss.tip", "Spell words to beat him!"),
	TIP_SEC = 3,

	BAR_COLOR = Color3.fromRGB(8, 8, 14),
	-- Share of the screen's height, each.
	BAR_HEIGHT = 0.13,
	BAR_SLIDE_SEC = 0.3,

	TEXT_FONT = Enum.Font.FredokaOne,
	STROKE_COLOR = Color3.fromRGB(20, 10, 24),
	STROKE_THICKNESS = 4,

	CAPTION_COLOR = Color3.fromRGB(255, 255, 255),
	CAPTION_SIZE = UDim2.fromScale(0.86, 0.075),
	CAPTION_POSITION = UDim2.fromScale(0.5, 0.935),

	NAME_COLOR = Color3.fromRGB(255, 205, 90),
	NAME_SIZE = UDim2.fromScale(0.8, 0.14),
	NAME_POSITION = UDim2.fromScale(0.5, 0.72),
	-- A card that bounces in starts at this share of its size.
	NAME_POP_FROM = 0.3,
	NAME_POP_SEC = 0.35,
	TITLE_COLOR = Color3.fromRGB(255, 255, 255),
	TITLE_SIZE = UDim2.fromScale(0.6, 0.06),
	TITLE_POSITION = UDim2.fromScale(0.5, 0.82),

	TIP_COLOR = Color3.fromRGB(255, 205, 90),
	TIP_SIZE = UDim2.fromScale(0.7, 0.07),
	-- Clear of the label over the boss, which is straight ahead then.
	TIP_POSITION = UDim2.fromScale(0.5, 0.68),
}

return BossIntroConfig
