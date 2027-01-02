--!strict

----------------------------------------------------------------------
-- MusicConstants
----------------------------------------------------------------------
-- Every number the background music runs on: assets, loop points, level,
-- fades. MusicController (client) is the only reader that plays anything.
--
-- The assets are our own compositions; tools/sfx/music/approved.json holds
-- the same ids and loop regions beside each song's fingerprint. A song
-- cannot be updated in place: a changed one is a new upload and a new id.
-- Design: wiki/design/music.md.
----------------------------------------------------------------------

export type Track = {
	asset: string,
	-- Seconds. The file carries 1 s of the loop on each side so that any
	-- silence added by Roblox's re-encoding stays out of the loop. Playback
	-- starts at Min and repeats Min..Max.
	loopRegion: NumberRange,
	-- How long this track takes to reach full level when it starts.
	fadeInSec: number,
}

local MusicConstants = {}

MusicConstants.TrackName = {
	Lobby = "Lobby",
	Boss = "Boss",
	Versus = "Versus",
}

MusicConstants.TRACKS = {
	Lobby = {
		asset = "rbxassetid://111523506623685",
		loopRegion = NumberRange.new(1, 65),
		fadeInSec = 2,
	},
	-- Starts on the landing of the boss, so it comes in at full level.
	Boss = {
		asset = "rbxassetid://80893342773836",
		loopRegion = NumberRange.new(1, 75.667),
		fadeInSec = 0.05,
	},
	Versus = {
		asset = "rbxassetid://88857833155490",
		loopRegion = NumberRange.new(1, 65),
		fadeInSec = 1,
	},
} :: { [string]: Track }

-- Which track an arena mode asks for (keys are Modes/init.luau names). A
-- mode absent here is silent.
MusicConstants.MODE_TRACK = {
	PvEBoss = "Boss",
	PvEBossSolo = "Boss",
	PvPDuel = "Versus",
	PvPBotDuel = "Versus",
} :: { [string]: string }

-- Full level of a track: 8 dB under the effects when both sliders are equal,
-- the level the user listened at and kept in every audition.
MusicConstants.TRACK_VOLUME = 0.4

-- How long the outgoing track takes to go silent.
MusicConstants.FADE_OUT_SEC = 1.5

-- The dip under the word ward going up, the one effect the boss track nearly
-- covers. Volume multiplier (0.5 = -6 dB), then seconds.
MusicConstants.DIP_VOLUME = 0.5
MusicConstants.DIP_ATTACK_SEC = 0.1
MusicConstants.DIP_HOLD_SEC = 1.5
MusicConstants.DIP_RELEASE_SEC = 1

-- A track that has not loaded this long after it was wanted is logged.
MusicConstants.LOAD_WARN_SEC = 20

-- The folder under SoundService that holds the players, faders and wires.
MusicConstants.FOLDER_NAME = "Music"

return MusicConstants
