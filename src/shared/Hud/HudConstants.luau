--!strict

----------------------------------------------------------------------
-- HudConstants
----------------------------------------------------------------------
-- Central configuration for the entire HUD layout system.
-- All screen regions, sizes, and responsive scaling are defined here.
----------------------------------------------------------------------

local BossHudConfig = require(script.Parent.BossHudConfig)
local SpellMenuConfig = require(script.Parent.SpellMenuConfig)

-- Gap between the boss bar's lower edge and what the TopCenter region holds.
local TOP_CENTER_GAP = 8
local BELOW_BOSS_BAR = BossHudConfig.CONTAINER_POSITION.Y.Offset
	+ BossHudConfig.CONTAINER_SIZE.Y.Offset
	+ TOP_CENTER_GAP

-- Every region keeps this far off the screen's sides.
local SCREEN_MARGIN = 20
-- Between the TopRight stack and the touch column beside it.
local COLUMN_GAP = 24

local HudConstants = {
	REGIONS = {
		BottomLeft = {
			Position = UDim2.new(0, 20, 1, -20),
			AnchorPoint = Vector2.new(0, 1),
			Size = UDim2.new(0, 300, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = 1,
		},
		BottomRight = {
			-- Mobile vertical column (SpellMenu top, DASH below, above native jump).
			-- The -260 Y offset lifts the column off the screen edge to clear the
			-- native Roblox jump button; stackPadding is the SpellMenu↔DASH gap.
			-- Both are authored at REFERENCE_HEIGHT and scaled by the HUD UIScale.
			Position = UDim2.new(1, -20, 1, -260),
			AnchorPoint = Vector2.new(1, 1),
			Size = UDim2.new(0, 640, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = 1,
			stackVertical = true,
			stackPadding = 36,
		},
		BottomCenter = {
			Position = UDim2.new(0.5, 0, 1, -20),
			AnchorPoint = Vector2.new(0.5, 1),
			Size = UDim2.new(0, 400, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = 1,
			stackVertical = true,
			stackHorizontalAlign = Enum.HorizontalAlignment.Center,
		},
		TopCenter = {
			-- Under the round timer and the boss bar, which have their own
			-- ScreenGuis at the top edge.
			Position = UDim2.new(0.5, 0, 0, BELOW_BOSS_BAR),
			AnchorPoint = Vector2.new(0.5, 0),
			Size = UDim2.new(0.4, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = 1,
		},
		TopRight = {
			-- A stack: the kill feed (grows downward as entries arrive, at the
			-- default LayoutOrder 0) under the settings gear in the hub or the
			-- Leave button in an arena. Without it they would draw on top of
			-- each other at the region's top-right corner.
			Position = UDim2.new(1, -SCREEN_MARGIN, 0, 20),
			-- On touch the BottomRight column (spell circles and DASH) reaches
			-- nearly to the top of a short phone, so the stack moves to its left.
			touchPosition = UDim2.new(1, -(SCREEN_MARGIN + SpellMenuConfig.PANEL_DIAMETER + COLUMN_GAP), 0, 20),
			AnchorPoint = Vector2.new(1, 0),
			Size = UDim2.new(0, 400, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = 1,
			stackVertical = true,
			stackPadding = 8,
		},
		Center = {
			Position = UDim2.new(0.5, 0, 0.5, 0),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.new(1, 0, 1, 0),
			AutomaticSize = Enum.AutomaticSize.None,
			ZIndex = 2,
		},
	},
	-- UIScale reference height: all pixel values in HUD configs are authored at this height.
	-- _updateScale() in HudLayoutManager derives Scale = viewportY / REFERENCE_HEIGHT.
	REFERENCE_HEIGHT = 1080,
	MIN_SCALE = 0.35,
	-- Corner icon buttons (the gear, Leave) grow by this on touch: at
	-- MIN_SCALE they would be under 20 real pixels, too small for a thumb.
	TOUCH_ICON_SCALE = 1.7,
	-- DisplayOrder tiers for every ScreenGui in the HUD, named for what sits
	-- there rather than the number itself. The shared HudGui (regions) sits
	-- at Hud; own-ScreenGui elements pick the tier that matches their place
	-- in the stack — refactor chunk 12 replaced the per-file literals with
	-- these.
	LAYERS = {
		Hud = 10,        -- HudLayoutManager's shared HudGui (regions)
		Overlay = 15,    -- BossHudGui, RoundTimerGui
		Feedback = 20,   -- DamageFeedbackGui
		Scoreboard = 25, -- ScoreboardGui
		Cutscene = 28,   -- BossIntroGui
		CutsceneSkip = 29, -- CutsceneSkipGui, over the cutscene's bars
		Modal = 30,      -- GameStateGui, DeathScreenGui, BotDuelTipGui
	},
}

return HudConstants
