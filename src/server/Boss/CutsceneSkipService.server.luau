--!strict

----------------------------------------------------------------------
-- CutsceneSkipService
----------------------------------------------------------------------
-- Server handler for the SkipCutscene remote. It carries no payload: who sent
-- it is all there is, and SkipBallot works out their arena and whether
-- anything there can be skipped. Anything else is dropped; a press that lands
-- just after a cutscene ended is ordinary.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RateLimiter = require(script.Parent.Parent.Utility.RateLimiter)
local SkipBallot = require(script.Parent.Scripts.SkipBallot)

local skipRemote = ReplicatedStorage.Shared.Boss.BossEvents.SkipCutscene :: RemoteEvent

local BURST_CAPACITY = 5
local REFILL_PER_SEC = 2

local limiter = RateLimiter.new(BURST_CAPACITY, REFILL_PER_SEC)

skipRemote.OnServerEvent:Connect(function(player: Player)
	if limiter:consume(player) then
		SkipBallot.vote(player)
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	limiter:forget(player)
end)
