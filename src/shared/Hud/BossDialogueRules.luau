--!strict

----------------------------------------------------------------------
-- BossDialogueRules
----------------------------------------------------------------------
-- Which line the boss says and when: pure rules over the moments
-- BossDialogueGui notices, on a clock it is handed.
--
-- Whether he speaks and which line he picks come from the moment's `stamp`, a
-- number the server replicated, and not from this machine's own dice. Clients
-- that saw the same fight therefore say the same thing. One that joined late
-- can differ until the next line, since it does not know what was said before.
----------------------------------------------------------------------

local BossDialogueConfig = require(script.Parent.BossDialogueConfig)
local Locale = require(script.Parent.Parent.Localization.Locale)

export type Line = {
	trigger: string,
	text: string,
	priority: number,
	startsAt: number,
	-- All of it is on show.
	typedAt: number,
	endsAt: number,
	-- 0 to 1, the same on every client: which mumble, and how high.
	mumbleRoll: number,
}

type Waiting = {
	trigger: string,
	spec: BossDialogueConfig.Trigger,
	dueAt: number,
	index: number,
	mumbleRoll: number,
}

export type State = {
	current: Line?,
	waiting: { Waiting },
	quietSince: number,
	lastIndex: { [string]: number },
}

-- A thing on the screen the bubble should not cover, in pixels.
export type Obstacle = { at: Vector2, half: Vector2, weight: number }

local C = BossDialogueConfig
local STAMP_STEPS_PER_SEC = 1000
local HASH_BASE = 31
local HASH_LIMIT = 2 ^ 31

local BossDialogueRules = {}

function BossDialogueRules.new(): State
	return { current = nil, waiting = {}, quietSince = -math.huge, lastIndex = {} }
end

local function diceFor(trigger: string, stamp: number): Random
	local hash = math.floor(stamp * STAMP_STEPS_PER_SEC) % HASH_LIMIT
	for _, byte in { string.byte(trigger, 1, -1) } do
		hash = (hash * HASH_BASE + byte) % HASH_LIMIT
	end
	return Random.new(hash)
end

-- Something happened at `at`. He may have something to say about it.
function BossDialogueRules.offer(state: State, trigger: string, at: number, stamp: number)
	local spec = C.TRIGGERS[trigger]
	if not spec or #spec.lines == 0 then
		return
	end
	local dice = diceFor(trigger, stamp)
	if dice:NextNumber() >= spec.chance then
		return
	end
	table.insert(state.waiting, {
		trigger = trigger,
		spec = spec,
		dueAt = at + spec.delaySec,
		index = dice:NextInteger(1, #spec.lines),
		mumbleRoll = dice:NextNumber(),
	})
end

function BossDialogueRules.durationOf(text: string): (number, number)
	local chars = utf8.len(text) or #text
	local typing = chars / C.TYPE_CHARS_PER_SEC
	return typing, typing + C.HOLD_SEC + chars * C.HOLD_SEC_PER_CHAR
end

local function quiet(state: State, now: number)
	local current = state.current
	if current then
		state.current = nil
		state.quietSince = math.min(now, current.endsAt)
	end
end

local function begin(state: State, chosen: Waiting, now: number): Line
	local lines = chosen.spec.lines
	local index = chosen.index
	if index == state.lastIndex[chosen.trigger] then
		index = index % #lines + 1
	end
	state.lastIndex[chosen.trigger] = index
	local text = Locale.text(lines[index])
	local typing, total = BossDialogueRules.durationOf(text)
	local startsAt = if now - chosen.dueAt <= C.SYNC_GRACE_SEC then chosen.dueAt else now
	return {
		trigger = chosen.trigger,
		text = text,
		priority = chosen.spec.priority,
		startsAt = startsAt,
		typedAt = startsAt + typing,
		endsAt = startsAt + total,
		mumbleRoll = chosen.mumbleRoll,
	}
end

-- The line to show now. While `hushed` (an attack warning is up) there is
-- none: one being said is dropped, and those waiting may outlast it.
function BossDialogueRules.step(state: State, now: number, hushed: boolean): Line?
	local current = state.current
	if current and (hushed or now >= current.endsAt) then
		quiet(state, now)
		current = nil
	end

	local best: number? = nil
	for i = #state.waiting, 1, -1 do
		local entry = state.waiting[i]
		if now > entry.dueAt + entry.spec.waitSec then
			table.remove(state.waiting, i)
			if best then
				best -= 1
			end
		elseif now >= entry.dueAt and (not best or entry.spec.priority >= state.waiting[best].spec.priority) then
			best = i
		end
	end
	if hushed or not best then
		return current
	end

	local chosen = state.waiting[best]
	local priority = chosen.spec.priority
	local isBig = priority >= C.BIG_PRIORITY
	if current then
		if not isBig or priority <= current.priority then
			return current
		end
	elseif now - state.quietSince < (if isBig then C.BIG_GAP_SEC else C.GAP_SEC) then
		return nil
	end
	table.remove(state.waiting, best)
	local line = begin(state, chosen, now)
	state.current = line
	return line
end

-- How much of what matters a bubble there would cover.
function BossDialogueRules.costOf(topLeft: Vector2, size: Vector2, obstacles: { Obstacle }): number
	local half = size / 2
	local centre = topLeft + half
	local cost = 0
	for _, obstacle in obstacles do
		local apart = (obstacle.at - centre):Abs()
		if apart.X < half.X + obstacle.half.X and apart.Y < half.Y + obstacle.half.Y then
			cost += obstacle.weight
		end
	end
	return cost
end

return BossDialogueRules
