--!strict

----------------------------------------------------------------------
-- FightTally — what each player did in one boss fight
----------------------------------------------------------------------
-- By user id, so somebody who leaves and comes back keeps their deaths.
--
-- `close` is the boss's death: deaths and words after it do not count. Damage
-- still does: nothing can hurt a dead boss, so a hit reported late is the one
-- that killed it.
----------------------------------------------------------------------

export type Deeds = { deaths: number, words: number, damage: number }

type Entry = { deaths: number, damage: number, words: { [string]: boolean }, wordCount: number }

local FightTally = {}
FightTally.__index = FightTally

export type FightTally = typeof(setmetatable(
	{} :: { _entries: { [number]: Entry }, _isClosed: boolean },
	FightTally
))

function FightTally.new(): FightTally
	return setmetatable({ _entries = {}, _isClosed = false }, FightTally)
end

function FightTally._entry(self: FightTally, userId: number): Entry
	local entry = self._entries[userId]
	if not entry then
		entry = { deaths = 0, damage = 0, words = {}, wordCount = 0 }
		self._entries[userId] = entry
	end
	return entry
end

function FightTally.addDeath(self: FightTally, userId: number)
	if not self._isClosed then
		self:_entry(userId).deaths += 1
	end
end

function FightTally.addWord(self: FightTally, userId: number, word: string)
	local key = string.upper(word)
	if self._isClosed or key == "" then
		return
	end
	local entry = self:_entry(userId)
	if not entry.words[key] then
		entry.words[key] = true
		entry.wordCount += 1
	end
end

function FightTally.addDamage(self: FightTally, userId: number, amount: number)
	self:_entry(userId).damage += amount
end

function FightTally.close(self: FightTally)
	self._isClosed = true
end

-- A copy. All zero for somebody who did nothing.
function FightTally.of(self: FightTally, userId: number): Deeds
	local entry = self._entries[userId]
	return {
		deaths = if entry then entry.deaths else 0,
		words = if entry then entry.wordCount else 0,
		damage = if entry then entry.damage else 0,
	}
end

return FightTally
