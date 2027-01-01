--!strict

----------------------------------------------------------------------
-- ChargeWarningConfig
----------------------------------------------------------------------
-- How the incoming-Inferno warning looks and sounds: a red glow on the
-- screen edge facing the rival.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)

local ChargeWarningConfig = {}

ChargeWarningConfig.GUI_NAME = "ChargeWarningGui"
ChargeWarningConfig.GLOW_NAME = "Glow"
ChargeWarningConfig.COLOR = Color3.fromRGB(255, 45, 25)

-- The glow is many faint bands, one inside the other, so it fades with no edge
-- to see. Sizes are shares of the screen's height, width along the edge and
-- depth across it; half the depth lies past the edge.
ChargeWarningConfig.BAND_COUNT = 24
ChargeWarningConfig.BAND_OPACITY = 0.06
ChargeWarningConfig.OUTER_BAND = Vector2.new(1.4, 0.44)
ChargeWarningConfig.INNER_BAND = Vector2.new(0.2, 0.06)

ChargeWarningConfig.FADE_IN_SEC = 0.15
ChargeWarningConfig.FADE_OUT_SEC = 0.3

-- PLACEHOLDER: the boss laser's charge, the one rising sound already
-- uploaded. A sound of its own is still to be made.
ChargeWarningConfig.SOUND_ID = VfxConfig.SFX.bossLaserCharge
ChargeWarningConfig.SOUND_VOLUME = 0.6

return ChargeWarningConfig
