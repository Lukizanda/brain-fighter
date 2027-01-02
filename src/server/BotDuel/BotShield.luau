--!strict

----------------------------------------------------------------------
-- BotShield
----------------------------------------------------------------------
-- When the bot answers the human's Inferno with Shield taps
-- (wiki/design/pvp-spells.md § The bot). It decides; `DuelBot` casts.
--
-- It knows only what a watching player does: a red charge that has run past a
-- Fireball, in sight, and the tier its shroud has reached. Never the human's
-- mana. The persona's reaction chance is rolled once for each charge.
--
-- A tap runs out, and the human may hold a full charge as long as they like,
-- so it taps just before an Inferno could land, not on noticing, and again as
-- those taps run out while the charge is still up.
--
-- One per bot. Reads no clock: every wait is against the `now` it is given.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local PlaytestPersonas = require(ReplicatedStorage.Shared.Playtest.PlaytestPersonas)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)

local ChargeState = require(ServerScriptService.Server.SpellCast.ChargeState)

local C = require(script.Parent.BotDuelConstants)

export type Look = {
	now: number,
	persona: PlaytestPersonas.Persona,
	human: Model?,
	-- Asked only while there is a threat to look for.
	seesHuman: () -> boolean,
	-- Its own absorb pool and banked blue.
	pool: number,
	blue: number,
	-- What one tap absorbs and costs.
	tapAbsorb: number,
	tapCost: number,
	-- When its own charge in progress releases; nil when it holds none.
	releaseAt: number?,
}

local BotShield = {}
BotShield.__index = BotShield

export type BotShield = typeof(setmetatable(
	{} :: {
		_rng: Random,
		-- The start of the charge already rolled for, and from when it may
		-- answer it: nil when it did not notice.
		_rolledFor: number?,
		_answerAt: number?,
		-- When the oldest of its live taps runs out.
		_upUntil: number,
	},
	BotShield
))

function BotShield.new(rng: Random): BotShield
	return setmetatable({
		_rng = rng,
		_rolledFor = nil :: number?,
		_answerAt = nil :: number?,
		_upUntil = -math.huge,
	}, BotShield)
end

-- How many taps to cast now; 0 is none.
function BotShield.taps(self: BotShield, look: Look): number
	local charge = look.human and (ChargeState :: any).current(look.human)
	if not charge or charge.color ~= C.SHIELD_AGAINST.color then
		return 0
	end
	local now = look.now
	if now - charge.startedAt < C.SHIELD_NOTICE_SEC or not look.seesHuman() then
		return 0
	end
	if self._rolledFor ~= charge.startedAt then
		self._rolledFor = charge.startedAt
		self._answerAt = if self._rng:NextNumber() < look.persona.reactChance
			then now + look.persona.reactDelaySec
			else nil
	end
	local answerAt = self._answerAt
	if not answerAt then
		return 0
	end
	local landsFrom = charge.startedAt + SpellRegistry.chargeTimeFor(C.SHIELD_AGAINST.tier)
	if now < math.max(answerAt, landsFrom - C.SHIELD_LEAD_SEC) then
		return 0
	end
	-- A shroud that has not grown by now is not going to be an Inferno.
	if now >= landsFrom + C.SHIELD_TIER_GRACE_SEC and charge.tier < C.SHIELD_AGAINST.tier then
		return 0
	end
	-- Taps about to run out count for nothing.
	local left = if now < self._upUntil - C.SHIELD_RENEW_LEAD_SEC then look.pool else 0
	local missing = math.ceil((C.SHIELD_TAPS * look.tapAbsorb - left) / look.tapAbsorb)
	local taps = math.min(missing, math.floor(look.blue / look.tapCost))
	if taps <= 0 then
		return 0
	end
	-- Its own shot goes first if it is away before theirs can land; else it
	-- drops it, which costs nothing, as a player must to tap another colour.
	local releaseAt = look.releaseAt
	if releaseAt and releaseAt < landsFrom - C.BRAIN_TICK_SEC then
		return 0
	end
	return taps
end

-- Taps went up at `now`, each lasting `durationSec`.
function BotShield.raised(self: BotShield, now: number, durationSec: number)
	if now >= self._upUntil - C.SHIELD_RENEW_LEAD_SEC then
		self._upUntil = now + durationSec
	end
end

return BotShield
