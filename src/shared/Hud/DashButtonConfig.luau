--!strict

----------------------------------------------------------------------
-- DashButtonConfig
----------------------------------------------------------------------
-- Tunable constants for the mobile dash button. All pixel values are
-- authored at HudConstants.REFERENCE_HEIGHT (1080) and scaled by the
-- HUD's UIScale at runtime.
----------------------------------------------------------------------

local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local HudTheme = require(script.Parent.HudTheme)
local SpellMenuConfig = require(script.Parent.SpellMenuConfig)

local DashButtonConfig = {
	SIZE                = UDim2.fromOffset(SpellMenuConfig.PANEL_DIAMETER, SpellMenuConfig.PANEL_DIAMETER),
	CORNER_RADIUS       = HudTheme.RADIUS_PILL,
	VARIANT             = "neutral" :: HudTheme.Variant,
	LABEL_TEXT          = L("hud.dash", "DASH"),
	LABEL_TEXT_SIZE     = HudTheme.TYPE.HEADLINE,
	-- BottomRight column slot. SpellMenu = 1 (top), DASH = 2 (below it, above native jump).
	-- The column's screen margin and SpellMenu↔DASH gap live in
	-- HudConstants.REGIONS.BottomRight (region geometry is the manager's domain).
	LAYOUT_ORDER        = 2,
}

return DashButtonConfig
