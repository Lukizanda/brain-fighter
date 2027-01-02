--!strict

----------------------------------------------------------------------
-- BossScaling
----------------------------------------------------------------------
-- One boss fight's fighters, and the health they are worth.
--
-- A player becomes a fighter on their first letter pop or hit on the boss,
-- so somebody who stands by makes it no harder for the others.
-- The scale is the PEAK number of counted fighters who were present and
-- not idle at the same moment, so health only ever rises: a leaver changes
-- nothing.
--
-- Everything outside the boss's Humanoid is injected (clock, presence), so
-- a test can drive a fight with no boss, round or second player. BossFights
-- owns the live instances and feeds them events.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local DamageBasis = require(ReplicatedStorage.Shared.Health.DamageBasis)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local applyDamage = require(ServerScriptService.Server.Health.Scripts.HealthService.applyDamage)

local BossScaleRules = require(script.Parent.BossScaleRules)

local log = Logger.new("BossScaling")

local RESCALE_CAUSE = "boss_scale"

export type Report = {
	fighters: number,
	addedHealth: number,
	healthFraction: number,
	-- Who caused it.
	player: Player,
}

export type Fighter = {
	player: Player,
	-- Boss health share when they became a fighter.
	joinedFraction: number,
	-- False for somebody who first acted with the boss nearly dead: never part
	-- of the scale.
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
	},
	BossScaling
))

function BossScaling.new(dependencies: Dependencies): BossScaling
	return setmetatable({
		_deps = dependencies,
		_unscaled = DamageBasis.of(dependencies.humanoid),
		_fighters = {},
		_peak = 1,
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

function BossScaling._raiseFor(self: BossScaling, player: Player)
	local fraction = self:_fraction()
	local added = self:_raise()
	if added > 0 then
		self._deps.onScaled({
			fighters = self._peak,
			addedHealth = added,
			healthFraction = fraction,
			player = player,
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
	local late = BossScaleRules.isLateStart(fraction)
	self._fighters[player.UserId] = {
		player = player,
		joinedFraction = fraction,
		counts = not late,
		lastActionAt = self._deps.now(),
	}
	if late then
		log:info(string.format("%s first acted with the boss at %.0f%% — no health added",
			player.Name, fraction * 100))
		return
	end
	self:_raiseFor(player)
end

function BossScaling._act(self: BossScaling, fighter: Fighter, player: Player)
	-- A rejoin is a new Player object for the same user.
	fighter.player = player
	fighter.lastActionAt = self._deps.now()
	if self._deps.humanoid.Health > 0 then
		self:_raiseFor(player)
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
