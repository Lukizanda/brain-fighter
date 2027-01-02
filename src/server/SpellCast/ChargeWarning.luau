--!strict

----------------------------------------------------------------------
-- ChargeWarning
----------------------------------------------------------------------
-- Decides, in duel arenas, whether a player is to be warned that their rival
-- is charging Inferno, and publishes it as one attribute on the caster's
-- character. Here because only the server knows the caster's mana. It reads
-- the charge from ChargeState, so a player and the duel bot are judged alike.
--
-- A warning shows while all of these hold, and is taken down when one stops:
--   * the caster is alive and has held red long enough (LEAD_SEC before the
--     release);
--   * their ledger can pay for Inferno, so a held Fireball alarms nobody;
--   * the receiver is a living player in the same duel;
--   * the caster can see the receiver, by LineOfSight's rule.
--
-- `update` is run by ChargeStateService.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modes = require(ReplicatedStorage.Shared.GameMode.Modes)
local LineOfSight = require(ReplicatedStorage.Shared.Skills.LineOfSight)
local ChargeWarningConstants = require(ReplicatedStorage.Shared.SpellCast.ChargeWarningConstants)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)

local ChargeState = require(script.Parent.ChargeState)
local EnergyLedger = require(script.Parent.Parent.Economy.EnergyLedger)
local SessionRegistry = require(script.Parent.Parent.GameMode.Scripts.SessionRegistry)

local ATTRIBUTE = ChargeWarningConstants.ATTRIBUTE
local COLOR = ChargeWarningConstants.COLOR :: any
local TIER = ChargeWarningConstants.TIER

local ChargeWarning = {}

-- The casters carrying a warning now.
local shown: { [Model]: true } = {}

local function isAlive(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

-- Is `caster`, the ledger account `casterId`, charging an Inferno?
local function isThreatening(caster: Model, casterId: number): boolean
	local charge = ChargeState.current(caster)
	if not charge or charge.color ~= COLOR or not isAlive(caster) then
		return false
	end
	if not EnergyLedger.checkCast(casterId, COLOR, SpellRegistry.getSpell(COLOR, TIER).cost) then
		-- Mana that comes mid-hold must not make an Inferno nobody was warned of.
		ChargeState.markUnpaid(caster)
		return false
	end
	local startsAfter = SpellRegistry.chargeTimeFor(TIER) - ChargeWarningConstants.LEAD_SEC
	return os.clock() - charge.startedAt >= startsAfter
end

-- Brings every duel's warnings up to date.
function ChargeWarning.update()
	local wanted: { [Model]: number } = {}
	for arenaId, session in SessionRegistry.all() do
		if not Modes.isDuelArena(arenaId) then
			continue
		end
		local combatants = session:getCombatants() :: { any }
		for _, caster in combatants do
			local character: Model? = caster.Character
			if not character or not isThreatening(character, caster.UserId) then
				continue
			end
			for _, other in combatants do
				-- Only a player has a screen; the bot reads the shroud.
				if other == caster or typeof(other) ~= "Instance" then
					continue
				end
				local receiver: Model? = (other :: Player).Character
				if receiver and isAlive(receiver) and LineOfSight.canSee(character, receiver) then
					wanted[character] = (other :: Player).UserId
				end
			end
		end
	end

	-- Also the casters of an arena that has closed, or who left it.
	for character in shown do
		if wanted[character] == nil then
			character:SetAttribute(ATTRIBUTE, nil)
			shown[character] = nil
		end
	end
	for character, userId in wanted do
		character:SetAttribute(ATTRIBUTE, userId)
		shown[character] = true
	end
end

return ChargeWarning
