--!strict

----------------------------------------------------------------------
-- BoardRows — ordering, ties and the gap to the board
----------------------------------------------------------------------
-- Works on scores (bigger is better), never on values.
--
-- Equal scores share a rank. Which of them is listed first, and who keeps the
-- last row, goes to the lower user id, so every server shows the same board.
----------------------------------------------------------------------

export type Entry = { userId: number, score: number }
export type RankedEntry = { userId: number, score: number, rank: number }

local BoardRows = {}

local function isAhead(a: Entry, b: Entry): boolean
	if a.score ~= b.score then
		return a.score > b.score
	end
	return a.userId < b.userId
end

-- The best `limit` of the stored scores and this server's own, which the store
-- may not have yet. Scores outside the range are left out.
function BoardRows.build(
	stored: { Entry },
	localScores: { [number]: number },
	minScore: number,
	maxScore: number,
	limit: number
): { RankedEntry }
	local best: { [number]: number } = table.clone(localScores)
	for _, entry in stored do
		best[entry.userId] = math.max(entry.score, best[entry.userId] or entry.score)
	end

	local entries: { Entry } = {}
	for userId, score in best do
		if score >= minScore and score <= maxScore then
			table.insert(entries, { userId = userId, score = score })
		end
	end
	table.sort(entries, isAhead)

	local rows: { RankedEntry } = {}
	for index = 1, math.min(limit, #entries) do
		local entry = entries[index]
		local above = rows[index - 1]
		local rank = if above and above.score == entry.score then above.rank else index
		rows[index] = { userId = entry.userId, score = entry.score, rank = rank }
	end
	return rows
end

-- How much a score must grow to take the last row. Nil with an open row.
function BoardRows.gapTo(rows: { RankedEntry }, limit: number, userId: number, score: number): number?
	local last = rows[limit]
	if not last then
		return nil
	end
	local winsTie = userId < last.userId
	return last.score - score + (if winsTie then 0 else 1)
end

return BoardRows
