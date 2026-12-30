--!strict

----------------------------------------------------------------------
-- chargestate_tier_validation — what a charge message may call a tier
----------------------------------------------------------------------
-- `SpellCastValidation.chargeTier`, which every ChargeState phase uses. "end"
-- names no colour. NaN and infinity once reached a replicated attribute that
-- every client loops on. The remote handler itself is a Script, not covered.
----------------------------------------------------------------------

local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local SpellRegistry       = require(ReplicatedStorage.Shared.SpellRegistry)
local SpellCastValidation = require(ServerScriptService.Server.SpellCast.SpellCastValidation)

-- Stands for the "end" phase, which names no colour.
local NO_COLOR = "none"
local FRACTION = 1.5

return {
	name = "chargestate_tier_validation",

	verify = function(): (boolean, string?)
		for _, named in { NO_COLOR, "red", "green", "blue" } do
			local color: any = if named == NO_COLOR then nil else named
			local top = if color then SpellRegistry.tierCount(color) else SpellRegistry.NUM_TIERS
			local bad: { any } = { math.huge, -math.huge, 0 / 0, -1, top + 1, FRACTION, "1", {}, true }
			for _, tier in bad do
				if SpellCastValidation.chargeTier(color, tier) ~= nil then
					return false, string.format("accepted tier %s for %s", tostring(tier), tostring(color))
				end
			end
			if SpellCastValidation.chargeTier(color, nil) ~= nil then
				return false, "accepted a missing tier"
			end
			for tier = 0, top do
				if SpellCastValidation.chargeTier(color, tier) ~= tier then
					return false, string.format("refused tier %d for %s", tier, tostring(color))
				end
			end
		end
		return true, "0 to the top tier pass; NaN, infinity, fractions and wrong types do not"
	end,
}
