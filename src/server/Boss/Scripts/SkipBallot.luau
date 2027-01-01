--!strict

----------------------------------------------------------------------
-- SkipBallot
----------------------------------------------------------------------
-- Who in an arena has asked to skip the cutscene that is playing. Once
-- everyone there has, whoever opened the ballot is told, once. Someone who
-- leaves no longer counts, so a friend's exit can settle it.
--
-- One ballot an arena. CutsceneSkipService brings the votes; BossService opens
-- one for the entrance and BossDeath one for the death.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local C = require(ReplicatedStorage.Shared.Boss.CutsceneSkipConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local log = Logger.new("SkipBallot")

-- How often the roster is looked at again, for arrivals and exits.
local RECOUNT_SEC = 0.25

export type Ballot = {
	arenaId: string,
	point: BasePart,
	voted: { [Player]: true },
	onEveryone: () -> (),
}

local SkipBallot = {}

local ballots: { [string]: Ballot } = {}

-- Safe to call on one that is over, or replaced by a newer one.
function SkipBallot.close(ballot: Ballot)
	if ballots[ballot.arenaId] ~= ballot then
		return
	end
	ballots[ballot.arenaId] = nil
	ballot.point:SetAttribute(C.VOTES_ATTRIBUTE, nil)
	ballot.point:SetAttribute(C.NEEDED_ATTRIBUTE, nil)
end

-- How many of `players` have voted, and whether that settles it.
function SkipBallot.count(voted: { [Player]: true }, players: { Player }): (number, boolean)
	local votes = 0
	for _, player in players do
		if voted[player] then
			votes += 1
		end
	end
	return votes, votes > 0 and votes == #players
end

local function recount(ballot: Ballot)
	local session = SessionRegistry.forArena(ballot.arenaId)
	local players: { Player } = if session then session:getPlayers() else {}
	local votes, isSettled = SkipBallot.count(ballot.voted, players)
	ballot.point:SetAttribute(C.VOTES_ATTRIBUTE, votes)
	ballot.point:SetAttribute(C.NEEDED_ATTRIBUTE, #players)
	if isSettled then
		SkipBallot.close(ballot)
		log:info(string.format("[%s] Cutscene skipped by all %d", ballot.arenaId, votes))
		ballot.onEveryone()
	end
end

-- Takes votes for `seconds`, or until it is closed or everyone has voted.
function SkipBallot.open(arenaId: string, point: BasePart, seconds: number, onEveryone: () -> ()): Ballot
	local before = ballots[arenaId]
	if before then
		SkipBallot.close(before)
	end
	local ballot: Ballot = { arenaId = arenaId, point = point, voted = {}, onEveryone = onEveryone }
	ballots[arenaId] = ballot
	local endsAt = os.clock() + seconds
	task.spawn(function()
		while ballots[arenaId] == ballot and os.clock() < endsAt do
			recount(ballot)
			task.wait(RECOUNT_SEC)
		end
		SkipBallot.close(ballot)
	end)
	return ballot
end

-- False when nothing in the player's arena can be skipped.
function SkipBallot.vote(player: Player): boolean
	local ballot = ballots[SessionRegistry.arenaIdFor(player)]
	if not ballot then
		return false
	end
	if not ballot.voted[player] then
		ballot.voted[player] = true
		recount(ballot)
	end
	return true
end

return SkipBallot
