--!strict

----------------------------------------------------------------------
-- RoundOutcomeCopy
----------------------------------------------------------------------
-- What a finished round is called on screen. The server sends an outcome
-- id (`GameModeConstants.RoundOutcome`) on the PostRound payload; the
-- round-over card and the timer strip both turn it into words here, so a
-- boss kill reads "BOSS DEFEATED" on both rather than "No winner" on one
-- and "Round Over" on the other.
--
-- A single module rather than a table in each Config because two surfaces
-- share the vocabulary, and copy that drifts between them is the kind of
-- bug a screenshot finds and a log never does.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local Locale = require(script.Parent.Parent.Localization.Locale)

local L = Locale.line

local RoundOutcome = GameModeConstants.RoundOutcome

local RoundOutcomeCopy = {}

-- Titles and sub-lines that more than one outcome shares.
local ROUND_OVER = L("outcome.round_over", "ROUND OVER")
local TIMES_UP = L("outcome.times_up", "TIME'S UP")
local TIE = L("outcome.tie", "It's a tie!")

-- What the card says when the payload carries no outcome (an older
-- server, or a mode that returned none).
RoundOutcomeCopy.DEFAULT_TITLE = ROUND_OVER
RoundOutcomeCopy.DEFAULT_NO_WINNER = L("outcome.no_winner", "No winner")
RoundOutcomeCopy.WINNER_FORMAT = L("outcome.winner", "{1} wins!")
RoundOutcomeCopy.NEXT_ROUND_FORMAT = L("outcome.next_round", "Next round in {1:int}...")
RoundOutcomeCopy.RETURN_TO_HUB_FORMAT = L("outcome.return_to_hub", "Back to the lobby in {1:int}...")

local TITLES: { [string]: Locale.Line } = {
	[RoundOutcome.BossDefeated] = L("outcome.boss_defeated", "BOSS DEFEATED"),
	[RoundOutcome.BossSurvived] = L("outcome.boss_survived", "THE BRAIN WINS"),
	[RoundOutcome.ScoreLimit] = L("outcome.duel_over", "DUEL OVER"),
	[RoundOutcome.Forfeit] = L("outcome.rival_left", "RIVAL LEFT"),
	[RoundOutcome.TimeUp] = TIMES_UP,
	[RoundOutcome.Draw] = TIMES_UP,
	[RoundOutcome.Abandoned] = ROUND_OVER,
}

-- The winner line when nobody is credited. A co-op objective has no
-- winner by design, so "No winner" would be the wrong word for it.
local NO_WINNER: { [string]: Locale.Line } = {
	[RoundOutcome.BossDefeated] = L("outcome.boss_defeated_line", "You out-spelled the professor!"),
	[RoundOutcome.BossSurvived] = L("outcome.boss_survived_line", "He's still hungry. Try again!"),
	-- Both sides of a duel reached the limit at once.
	[RoundOutcome.ScoreLimit] = TIE,
	[RoundOutcome.Draw] = TIE,
	[RoundOutcome.Abandoned] = L("outcome.everyone_left", "Everyone left"),
}

RoundOutcomeCopy.TITLES = TITLES
RoundOutcomeCopy.NO_WINNER = NO_WINNER

function RoundOutcomeCopy.titleFor(outcome: string?): string
	return Locale.text((outcome and TITLES[outcome]) or RoundOutcomeCopy.DEFAULT_TITLE)
end

-- The intermission countdown under the result.
function RoundOutcomeCopy.countdownLineFor(returnsToHub: boolean?, seconds: number): string
	local line = if returnsToHub
		then RoundOutcomeCopy.RETURN_TO_HUB_FORMAT
		else RoundOutcomeCopy.NEXT_ROUND_FORMAT
	return Locale.format(line, { math.ceil(seconds) })
end

function RoundOutcomeCopy.winnerLineFor(outcome: string?, winnerName: string?): string
	if winnerName then
		return Locale.format(RoundOutcomeCopy.WINNER_FORMAT, { winnerName })
	end
	return Locale.text((outcome and NO_WINNER[outcome]) or RoundOutcomeCopy.DEFAULT_NO_WINNER)
end

return RoundOutcomeCopy
