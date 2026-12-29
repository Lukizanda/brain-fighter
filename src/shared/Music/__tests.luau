--!strict

----------------------------------------------------------------------
-- Music smoke tests
----------------------------------------------------------------------
--   require(ReplicatedStorage.Shared.Music.__tests).run()
--
-- Which track each situation asks for, and that every track named by a mode
-- exists with a usable loop.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)
local Music = require(script.Parent)
local MusicConstants = require(script.Parent.MusicConstants)

local log = Logger.new("Music.tests")

local S = Arena.PlayerState
local T = MusicConstants.TrackName

local function expect(label: string, state: string?, arenaId: string, mode: string?, bossAlive: boolean, want: string?)
	local got = Music.trackFor({ state = state, arenaId = arenaId, mode = mode, bossAlive = bossAlive })
	assert(got == want, string.format("%s: expected %s, got %s", label, tostring(want), tostring(got)))
end

local function runTests()
	expect("before the server sets a state", nil, Arena.DEFAULT_ID, nil, false, nil)
	expect("lobby", S.InLobby, Arena.LOBBY_ID, nil, false, T.Lobby)
	expect("queued", S.Queued, Arena.LOBBY_ID, nil, false, T.Lobby)
	expect("a boss left behind does not follow to the lobby", S.InLobby, Arena.LOBBY_ID, nil, true, T.Lobby)
	expect("boss entrance is quiet", S.InArena, "IslandReview", "PvEBoss", false, nil)
	expect("boss alive", S.InArena, "IslandReview", "PvEBoss", true, T.Boss)
	expect("default arena", S.InArena, Arena.DEFAULT_ID, nil, true, T.Boss)
	expect("default arena entrance", S.InArena, Arena.DEFAULT_ID, nil, false, nil)
	expect("duel", S.InArena, "Duel1", "PvPDuel", false, T.Versus)
	expect("bot duel", S.InArena, "Bot1", "PvPBotDuel", false, T.Versus)
	expect("slot not streamed in yet", S.InArena, "Duel1", nil, false, nil)
	expect("a mode without music", S.InArena, "X", "NoOp", false, nil)

	for mode, trackName in MusicConstants.MODE_TRACK do
		assert(Modes.find(mode) ~= nil, "MODE_TRACK names an unknown mode " .. mode)
		assert(MusicConstants.TRACKS[trackName] ~= nil, "MODE_TRACK names an unknown track " .. trackName)
	end
	for _, trackName in T do
		local track = MusicConstants.TRACKS[trackName]
		assert(track ~= nil, "no track " .. trackName)
		assert(track.loopRegion.Max > track.loopRegion.Min, trackName .. ": empty loop region")
	end
end

local M = {}

function M.run(): boolean
	local ok, err = pcall(runTests)
	if not ok then
		log:warn("FAILED: " .. tostring(err))
		error(err)
	end
	log:info("all tests passed")
	return true
end

return M
