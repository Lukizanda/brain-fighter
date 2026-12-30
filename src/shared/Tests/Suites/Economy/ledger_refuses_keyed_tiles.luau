--!strict

----------------------------------------------------------------------
-- ledger_refuses_keyed_tiles — a memorize is a plain list
----------------------------------------------------------------------
-- `#` counts a string-keyed table as empty, so one slipped under the tile cap.
-- Refused in both modes, without touching the account.
----------------------------------------------------------------------

local ServerScriptService = game:GetService("ServerScriptService")

local EconomyConstants = require(ServerScriptService.Server.Economy.EconomyConstants)
local EnergyLedger     = require(ServerScriptService.Server.Economy.EnergyLedger)

local PLAYER = 1011
local WORD = "CAT"
local COLOR = "red"
-- EnergyLedger's own wording.
local REASON = "tiles are not a plain list"

local function tile(letter: string)
	return { letter = letter, color = COLOR }
end

local function wordTiles(): { [any]: any }
	local tiles = {}
	for i = 1, #WORD do
		tiles[i] = tile(string.sub(WORD, i, i))
	end
	return tiles
end

return {
	name = "ledger_refuses_keyed_tiles",

	setup = function()
		EnergyLedger.reset()
	end,

	verify = function(): (boolean, string?)
		for i = 1, #WORD do
			EnergyLedger.creditBlock(PLAYER, string.sub(WORD, i, i), COLOR)
		end

		local keyed: { [any]: any } = {}
		for i = 1, EconomyConstants.MEMORIZE_TILE_CAP + 1 do
			keyed["tile" .. i] = tile("A")
		end
		local mixed = wordTiles()
		mixed.extra = tile("S")
		local fractional = wordTiles()
		fractional[1.5] = tile("S")

		local payloads: { [string]: any } = { keyed = keyed, mixed = mixed, fractional = fractional }
		for label, payload in payloads do
			for _, creditOnFailure in { true, false } do
				local verdict = EnergyLedger.reportMemorize(PLAYER, payload :: any, creditOnFailure)
				if verdict.ok or verdict.fizzle or verdict.reason ~= REASON then
					return false, string.format("%s: ok=%s reason=%s", label, tostring(verdict.ok), tostring(verdict.reason))
				end
			end
		end
		if EnergyLedger.snapshot(PLAYER).heldCount ~= #WORD then
			return false, "a refused table changed the held letters"
		end

		local verdict = EnergyLedger.reportMemorize(PLAYER, wordTiles(), false)
		if not verdict.ok then
			return false, "a plain list was refused: " .. tostring(verdict.reason)
		end
		return true, "keyed, mixed and fractional tables refused; a plain list credited"
	end,

	teardown = function()
		EnergyLedger.reset()
	end,
}
