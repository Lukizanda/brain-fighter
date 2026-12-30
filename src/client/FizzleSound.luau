--!strict

----------------------------------------------------------------------
-- FizzleSound
----------------------------------------------------------------------
-- The "no" sound: a refused pop, memorize, puzzle tap or cast. One Sound for
-- every script that refuses something, so a refusal sounds the same wherever
-- it comes from.
--
-- Under SoundService, where SettingsController routes it to the SFX volume.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)

local sound = Instance.new("Sound")
sound.Name = "FizzleSound"
sound.SoundId = VfxConfig.SFX.fizzle
sound.Volume = VfxConfig.SFX.FIZZLE_VOLUME
sound.PlaybackSpeed = VfxConfig.SFX.FIZZLE_PLAYBACK_SPEED
sound.Parent = SoundService

local FizzleSound = {}

function FizzleSound.play()
	sound:Play()
end

return FizzleSound
