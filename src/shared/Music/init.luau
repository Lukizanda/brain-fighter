--!strict

----------------------------------------------------------------------
-- Music
----------------------------------------------------------------------
-- Which background track a player should be hearing. Pure: the caller
-- (MusicController) reads the attributes and plays the answer.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local MusicConstants = require(script.MusicConstants)

local Music = {}

export type Situation = {
	-- The player's PlayerState attribute; nil until the server has set it.
	state: string?,
	arenaId: string,
	-- `Arena.slotModeOf(arenaId)`; nil for an arena with no slot part.
	mode: string?,
	-- A living boss is in this player's arena.
	bossAlive: boolean,
}

-- A key of MusicConstants.TRACKS, or nil for silence.
--
-- The boss track needs a living boss: silence before it leaves the entrance
-- rumble clear and lets the music land with the Brain, and silence after it
-- leaves the defeat clear.
function Music.trackFor(situation: Situation): string?
	local state = situation.state
	if state == nil then
		return nil
	end
	if state ~= Arena.PlayerState.InArena or situation.arenaId == Arena.LOBBY_ID then
		return MusicConstants.TrackName.Lobby
	end

	local track: string?
	if situation.arenaId == Arena.DEFAULT_ID then
		-- Created in code, so there is no slot part to name its mode.
		track = MusicConstants.TrackName.Boss
	elseif situation.mode then
		track = MusicConstants.MODE_TRACK[situation.mode]
	end
	if track == MusicConstants.TrackName.Boss and not situation.bossAlive then
		return nil
	end
	return track
end

return Music
