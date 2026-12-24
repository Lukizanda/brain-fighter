--!strict

----------------------------------------------------------------------
-- BossScaling
----------------------------------------------------------------------
-- One boss fight's fighters, and the health and time they are worth.
--
-- A player on the roster when the boss appears is a fighter at once;
-- anybody else becomes one on their first letter pop or hit on the boss.
-- The scale is the PEAK number of counted fighters who were present and
-- not idle at the same moment, so health only ever rises: a leaver changes
-- nothing, and a replacement raises it only past that peak.
--
-- Time is per new fighter, not per rise in scale, and once per player.
--
-- Everything outside the boss's Humanoid is injected (clock, presence,
-- round clock), so a test can drive a fight with no boss, round or second
-- player. BossFights owns the live instances and feeds them events.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local DamageBasis = require(ReplicatedStorage.Shared.Health.DamageBasis)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local applyDamage = require(ServerScriptService.Server.Health.Scripts.HealthService.applyDamage)

local BossScaleRules = require(script.Parent.BossScaleRules)

local log = Logger.new("BossScaling")

local RESCALE_CAUSE = "boss_scale"

export type Reason = "start" | "join"

export type Report = {
	fighters: number,
	addedHealth: number,
	addedSec: number,
	reason: Reason,
	healthFraction: number,
	-- Who caused it; the first of the roster at the start.
	player: Player,
}

export type Fighter = {
	player: Player,
	-- Boss health share when they became a fighter.
	joinedFraction: number,
	-- False for a late joiner: never part of the scale.
	counts: boolean,
	lastActionAt: number,
}

export type FighterView = {
	userId: number,
	player: Player,
	joinedFraction: number,
	counts: boolean,
	active: boolean,
}

export type Snapshot = {
	-- The scale: the peak number of fighters.
	fighters: number,
	activeCount: number,
	list: { FighterView },
}

export type Dependencies = {
	humanoid: Humanoid,
	now: () -> number,
	-- Is this player in the fight's arena right now?
	isPresent: (player: Player) -> boolean,
	-- Put time on the round clock; returns the seconds actually added.
	extendTime: (seconds: number) -> number,
	onScaled: (report: Report) -> (),
}

local BossScaling = {}
BossScaling.__index = BossScaling

export type BossScaling = typeof(setmetatable(
	{} :: {
		_deps: Dependencies,
		-- Max health before any scaling, read once: a rescale moves max.
		_unscaled: number,
		_fighters: { [number]: Fighter },
		_peak: number,
		_addedSec: number,
	},
	BossScaling
))

function BossScaling.new(dependencies: Dependencies): BossScaling
	return setmetatable({
		_deps = dependencies,
		_unscaled = DamageBasis.of(dependencies.humanoid),
		_fighters = {},
		_peak = 1,
		_addedSec = 0,
	}, BossScaling)
end

function BossScaling._fraction(self: BossScaling): number
	local humanoid = self._deps.humanoid
	return humanoid.Health / math.max(humanoid.MaxHealth, 1)
end

function BossScaling._isActive(self: BossScaling, fighter: Fighter): boolean
	return self._deps.isPresent(fighter.player)
		and not BossScaleRules.isIdle(self._deps.now(), fighter.lastActionAt)
end

-- Raise the peak to the counted fighters here now, and the boss with it.
-- Returns the max health added.
function BossScaling._raise(self: BossScaling): number
	local count = 0
	for _, fighter in self._fighters do
		if fighter.counts and self:_isActive(fighter) then
			count += 1
		end
	end
	if count <= self._peak then
		return 0
	end
	self._peak = count

	local humanoid = self._deps.humanoid
	local before = humanoid.MaxHealth
	local target = BossScaleRules.maxHealth(self._unscaled, count)
	local result = applyDamage.rescale({ targetHumanoid = humanoid, maxHealth = target, cause = RESCALE_CAUSE })
	return if result then result.maxHealth - before else 0
end

-- The boss has appeared: the roster counts at once, with the normal time.
function BossScaling.start(self: BossScaling, roster: { Player })
	local now = self._deps.now()
	local fraction = self:_fraction()
	for _, player in roster do
		self._fighters[player.UserId] = { player = player, joinedFraction = fraction, counts = true, lastActionAt = now }
	end
	local added = self:_raise()
	if added > 0 then
		self._deps.onScaled({
			fighters = self._peak,
			addedHealth = added,
			addedSec = 0,
			reason = "start",
			healthFraction = fraction,
			player = roster[1],
		})
	end
end

-- A sign of life that does not make anybody a fighter (a word, a cast).
function BossScaling.recordActivity(self: BossScaling, player: Player)
	local fighter = self._fighters[player.UserId]
	if not fighter then
		return
	end
	-- Coming back from idle, or rejoining, can be what raises the peak.
	self:_act(fighter, player)
end

-- A letter pop or a hit on the boss.
function BossScaling.recordFighterAction(self: BossScaling, player: Player)
	local humanoid = self._deps.humanoid
	if humanoid.Health <= 0 then
		return
	end
	local fighter = self._fighters[player.UserId]
	if fighter then
		self:_act(fighter, player)
		return
	end

	local fraction = self:_fraction()
	local late = BossScaleRules.isLateJoin(fraction)
	self._fighters[player.UserId] = {
		player = player,
		joinedFraction = fraction,
		counts = not late,
		lastActionAt = self._deps.now(),
	}
	if late then
		log:info(string.format("%s joined with the boss at %.0f%% — no health or time added",
			player.Name, fraction * 100))
		return
	end

	local addedHealth = self:_raise()
	local addedSec = self._deps.extendTime(BossScaleRules.timeForJoiner(fraction, self._addedSec))
	self._addedSec += addedSec
	log:info(string.format("%s joined the fight — scale %d, +%d health, +%d s",
		player.Name, self._peak, addedHealth, addedSec))
	if addedHealth > 0 or addedSec > 0 then
		self._deps.onScaled({
			fighters = self._peak,
			addedHealth = addedHealth,
			addedSec = addedSec,
			reason = "join",
			healthFraction = fraction,
			player = player,
		})
	end
end

function BossScaling._act(self: BossScaling, fighter: Fighter, player: Player)
	-- A rejoin is a new Player object for the same user.
	fighter.player = player
	fighter.lastActionAt = self._deps.now()
	if self._deps.humanoid.Health <= 0 then
		return
	end
	local fraction = self:_fraction()
	local added = self:_raise()
	if added > 0 then
		self._deps.onScaled({
			fighters = self._peak,
			addedHealth = added,
			addedSec = 0,
			reason = "join",
			healthFraction = fraction,
			player = player,
		})
	end
end

function BossScaling.fighters(self: BossScaling): number
	return self._peak
end

function BossScaling.snapshot(self: BossScaling): Snapshot
	local list: { FighterView } = {}
	local activeCount = 0
	for userId, fighter in self._fighters do
		local active = self:_isActive(fighter)
		if active then
			activeCount += 1
		end
		table.insert(list, {
			userId = userId,
			player = fighter.player,
			joinedFraction = fighter.joinedFraction,
			counts = fighter.counts,
			active = active,
		})
	end
	return { fighters = self._peak, activeCount = activeCount, list = list }
end

return BossScaling
