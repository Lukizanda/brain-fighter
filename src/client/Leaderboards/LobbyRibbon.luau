--!strict

----------------------------------------------------------------------
-- LobbyRibbon — which ribbon a player wears, and when
----------------------------------------------------------------------
-- The best rank a player holds on any of this week's boards, while they are in
-- the lobby. `NameplateGui` follows one player for each plate it makes:
--
--   local stop = LobbyRibbon.follow(player, player.UserId, function(rank) ... end)
--
-- Works only when the boards change or the player enters or leaves an arena.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)

local LeaderboardFeed = require(script.Parent.LeaderboardFeed)

local LobbyRibbon = {}

-- Nil when the player is on no board. A board the server has not read yet does
-- not count: the players on it so far are only the ones in this server.
function LobbyRibbon.bestRank(boards: LeaderboardTypes.Boards?, userId: number): number?
	local best: number? = nil
	for _, board in boards or {} :: LeaderboardTypes.Boards do
		if board.isLoaded then
			for _, row in board.weekly do
				if row.userId == userId and (best == nil or row.rank < best) then
					best = row.rank
				end
			end
		end
	end
	return best
end

-- Calls `show` at once, then whenever the answer changes. `player` carries the
-- PlayerState attribute. Returns the function that stops it.
function LobbyRibbon.follow(player: Instance, userId: number, show: (rank: number?) -> ()): () -> ()
	local shown: number? = nil
	local isStopped = false

	local function refresh()
		if isStopped then
			return
		end
		local isHere = player:GetAttribute(Arena.STATE_ATTRIBUTE) ~= Arena.PlayerState.InArena
		local rank = if isHere then LobbyRibbon.bestRank(LeaderboardFeed.get().boards, userId) else nil
		if rank ~= shown then
			shown = rank
			show(rank)
		end
	end

	show(nil)
	local connection = player:GetAttributeChangedSignal(Arena.STATE_ATTRIBUTE):Connect(refresh)
	local unsubscribe = LeaderboardFeed.subscribe(refresh)

	return function()
		isStopped = true
		connection:Disconnect()
		unsubscribe()
	end
end

return LobbyRibbon
