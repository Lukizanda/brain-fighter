--!strict

----------------------------------------------------------------------
-- ChargeWarningConfig
----------------------------------------------------------------------
-- How the incoming-Inferno warning looks and sounds: a red glow on the
-- screen edge facing the rival, with a small danger card inside it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudTheme = require(ReplicatedStorage.Shared.Hud.HudTheme)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)

local ChargeWarningConfig = {}

ChargeWarningConfig.GUI_NAME = "ChargeWarningGui"
ChargeWarningConfig.GLOW_NAME = "Glow"
ChargeWarningConfig.COLOR = HudTheme.COLOR.DANGER

-- The glow is many faint bands, one inside the other, so it fades with no edge
-- to see. Sizes are shares of the screen's height, width along the edge and
-- depth across it; half the depth lies past the edge.
ChargeWarningConfig.BAND_COUNT = 24
ChargeWarningConfig.BAND_OPACITY = 0.06
ChargeWarningConfig.OUTER_BAND = Vector2.new(1.4, 0.44)
ChargeWarningConfig.INNER_BAND = Vector2.new(0.2, 0.06)

-- The card that rides the glow: a mark, not a word, so there is nothing to
-- translate. It stays upright and wholly on screen, CARD_MARGIN in from the
-- edge, and grows in and out with the glow. Sizes are at the HUD's reference
-- height.
ChargeWarningConfig.CARD_NAME = "Card"
ChargeWarningConfig.CARD_SIZE = UDim2.fromOffset(64, 64 + HudTheme.EDGE.PANEL)
ChargeWarningConfig.CARD_RADIUS = HudTheme.RADIUS.MEDIUM
ChargeWarningConfig.CARD_MARGIN = 24
ChargeWarningConfig.CARD_MARK = "!"
ChargeWarningConfig.CARD_MARK_SIZE = HudTheme.TYPE.TITLE
ChargeWarningConfig.CARD_MARK_COLOR = HudTheme.COLOR.DANGER

ChargeWarningConfig.FADE_IN_SEC = 0.15
ChargeWarningConfig.FADE_OUT_SEC = 0.3

-- PLACEHOLDER: the boss laser's charge, the one rising sound already
-- uploaded. A sound of its own is still to be made.
ChargeWarningConfig.SOUND_ID = VfxConfig.SFX.bossLaserCharge
ChargeWarningConfig.SOUND_VOLUME = 0.6

return ChargeWarningConfig
