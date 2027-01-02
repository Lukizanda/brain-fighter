--!strict

----------------------------------------------------------------------
-- ChampionText — what a trophy plate says
----------------------------------------------------------------------
-- Turns one ranking's board into the plate's second line, with no instances,
-- so every state can be tested. ChampionBuilder draws the result.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LeaderboardTypes = require(ReplicatedStorage.Shared.Leaderboards.LeaderboardTypes)
local Locale = require(ReplicatedStorage.Shared.Localization.Locale)

local Config = require(script.Parent.ChampionConfig)

export type Champion = { kind: "champion", name: string, value: string }
-- Nobody to name: still loading, or nobody has a score.
export type Note = { kind: "note", text: string }
export type Line = Champion | Note

local ChampionText = {}

local function valueOf(ranking: LeaderboardTypes.RankingId, value: number): string
	if ranking ~= "duelsWon" then
		return Locale.format(Config.POINTS, { value })
	end
	return if value == 1 then Locale.text(Config.WIN) else Locale.format(Config.WINS, { value })
end

function ChampionText.line(ranking: LeaderboardTypes.RankingId, board: LeaderboardTypes.Board?): Line
	-- Until the all-time board is read, the best player here is not the best ever.
	if not (board and board.isAllTimeLoaded) then
		return { kind = "note", text = Locale.text(Config.LOADING) }
	end
	local champion = board.champion
	if not champion then
		return { kind = "note", text = Locale.text(Config.EMPTY) }
	end
	return { kind = "champion", name = champion.displayName, value = valueOf(ranking, champion.value) }
end

return ChampionText
