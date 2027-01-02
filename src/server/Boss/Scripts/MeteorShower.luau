--!strict

----------------------------------------------------------------------
-- MeteorShower
----------------------------------------------------------------------
-- The meteors of one arena's sudden death: whom the next one falls on, where
-- it lands and whom it hits. SuddenDeathService steps it and stops it; what it
-- reaches in the game comes in through `Dependencies`.
--
-- Each living player has a turn of their own. A meteor takes the ground under
-- them as its circle appears and never follows them. Nothing overhead stops
-- it: the hit is only a distance.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local C = require(ReplicatedStorage.Shared.Boss.SuddenDeathConstants)
local SuddenDeathRules = require(ReplicatedStorage.Shared.Boss.SuddenDeathRules)

-- Someone alive in the arena.
export type Target = { userId: number, root: BasePart, humanoid: Humanoid }

-- What the clients are told, once, as the circle appears.
export type Meteor = {
	id: number,
	ground: Vector3,
	radius: number,
	-- `workspace:GetServerTimeNow()` time.
	lockedAt: number,
	landsAt: number,
}

export type Dependencies = {
	startedAt: number,
	listTargets: () -> { Target },
	-- The ground under a player, or nil.
	groundUnder: (target: Target) -> Vector3?,
	announce: (meteor: Meteor) -> (),
	hurt: (target: Target, damage: number) -> (),
}

type Falling = { meteor: Meteor, damage: number }

local MeteorShower = {}
MeteorShower.__index = MeteorShower

export type MeteorShower = typeof(setmetatable(
	{} :: {
		_refs: Dependencies,
		-- When each player's next one is due, by UserId.
		_dueAt: { [number]: number },
		_falling: { Falling },
		_count: number,
		_isStopped: boolean,
	},
	MeteorShower
))

function MeteorShower.new(dependencies: Dependencies): MeteorShower
	local dueAt: { [number]: number } = {}
	-- Spread over the first interval, so a team's do not come all at once.
	local targets = dependencies.listTargets()
	for index, target in targets do
		dueAt[target.userId] = dependencies.startedAt + C.FIRST_METEOR_SEC
			+ (index - 1) / #targets * C.START_INTERVAL_SEC
	end
	return setmetatable({
		_refs = dependencies,
		_dueAt = dueAt,
		_falling = {},
		_count = 0,
		_isStopped = false,
	}, MeteorShower)
end

function MeteorShower._land(self: MeteorShower, now: number)
	for index = #self._falling, 1, -1 do
		local falling = self._falling[index]
		if now >= falling.meteor.landsAt then
			table.remove(self._falling, index)
			for _, target in self._refs.listTargets() do
				if SuddenDeathRules.hits(falling.meteor.ground, falling.meteor.radius, target.root.Position) then
					self._refs.hurt(target, falling.damage)
				end
			end
		end
	end
end

function MeteorShower._launch(self: MeteorShower, now: number)
	local due: { Target } = {}
	for _, target in self._refs.listTargets() do
		local dueAt = self._dueAt[target.userId]
		if not dueAt then
			self._dueAt[target.userId] = now + C.NEW_TARGET_SEC
		elseif now >= dueAt then
			table.insert(due, target)
		end
	end
	-- Whoever has waited longest first: at the cap it goes round.
	table.sort(due, function(a: Target, b: Target): boolean
		return self._dueAt[a.userId] < self._dueAt[b.userId]
	end)
	local pace = SuddenDeathRules.paceAt(now - self._refs.startedAt)
	for _, target in due do
		if #self._falling >= C.MAX_LIVE then
			return
		end
		local ground = self._refs.groundUnder(target)
		if not ground then
			self._dueAt[target.userId] = now + C.NO_GROUND_RETRY_SEC
			continue
		end
		self._dueAt[target.userId] = now + pace.intervalSec
		self._count += 1
		local meteor: Meteor = {
			id = self._count,
			ground = ground,
			radius = pace.radius,
			lockedAt = now,
			landsAt = now + C.WARNING_SEC,
		}
		table.insert(self._falling, { meteor = meteor, damage = pace.damage })
		self._refs.announce(meteor)
	end
end

-- `now` in `workspace:GetServerTimeNow()` time.
function MeteorShower.step(self: MeteorShower, now: number)
	if self._isStopped then
		return
	end
	self:_land(now)
	self:_launch(now)
end

function MeteorShower.liveCount(self: MeteorShower): number
	return #self._falling
end

-- For good: whatever is still in the air hits nobody.
function MeteorShower.stop(self: MeteorShower)
	self._isStopped = true
	table.clear(self._falling)
	table.clear(self._dueAt)
end

return MeteorShower
