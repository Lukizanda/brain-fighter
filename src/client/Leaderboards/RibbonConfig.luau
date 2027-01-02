--!strict

----------------------------------------------------------------------
-- RibbonConfig — the ribbon beside the name of a player on this week's boards
----------------------------------------------------------------------
-- Ribbon 1 of wiki/design/leaderboards.md § The look: the medal colours of the
-- noticeboard for ranks 1 to 3, navy for 4 to 10. Everything is a share of the
-- nameplate's badge slot (NameplateConfig), so it shrinks with the plate.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudTheme = require(ReplicatedStorage.Shared.Hud.HudTheme)

local NoticeboardConfig = require(script.Parent.NoticeboardConfig)

return table.freeze({
	MEDALS = NoticeboardConfig.MEDALS,
	NAVY = {
		face = Color3.fromRGB(44, 68, 120),
		edge = Color3.fromRGB(150, 176, 220),
	} :: NoticeboardConfig.MedalColors,

	FONT = HudTheme.FONT.DISPLAY,
	NUMBER_COLOR = HudTheme.COLOR.TEXT,
	INK = HudTheme.COLOR.INK,

	-- Shares of the slot's width and height. The slot is taller than wide, and
	-- the disc is as wide as the slot.
	RIM_SHARE = 0.84, -- the coloured face inside its rim
	NUMBER_SHARE = 0.72, -- of the face
	INK_RATIO = 0.07, -- outline, of the disc and of the tails' width
	TAIL_SIZE = Vector2.new(0.3, 0.42),
	TAIL_X = 0.2, -- from the middle, each way
	TAIL_Y = 0.76,
	TAIL_TILT = 14,
})
