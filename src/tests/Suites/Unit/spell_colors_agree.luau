--!strict

----------------------------------------------------------------------
-- spell_colors_agree — one list of spell colours
----------------------------------------------------------------------
-- Everything keyed by a spell colour covers exactly `Colors.SPELL_COLORS`, and
-- a tile takes those plus the wildcard's.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local Colors = require(ReplicatedStorage.Shared.Core.Colors)
local EnergyReservoirs = require(ReplicatedStorage.Shared.EnergyReservoirs)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)
local Wildcard = require(ReplicatedStorage.Shared.Wildcard)

local FIRST_TIER = 1
local NOT_A_COLOR = "yellow"

return {
	name = "spell_colors_agree",

	verify = function(): (boolean, string?)
		local reservoirs: { [string]: any } = EnergyReservoirs.new():snapshot() :: any
		for _, color in Colors.SPELL_COLORS do
			if not Colors.isSpellColor(color) or not Colors.isTileColor(color) then
				return false, color .. " is refused as a spell or tile colour"
			end
			if not pcall(SpellRegistry.getSpell, color :: any, FIRST_TIER) then
				return false, color .. " has no spell"
			end
			if (VfxConfig.COLORS :: any)[color] == nil then
				return false, color .. " has no VFX palette"
			end
			if reservoirs[color] == nil then
				return false, color .. " has no energy reservoir"
			end
		end

		if Colors.isSpellColor(Wildcard.COLOR) or not Colors.isTileColor(Wildcard.COLOR) then
			return false, "the wildcard must be a tile colour and not a spell colour"
		end
		if #Colors.TILE_COLORS ~= #Colors.SPELL_COLORS + 1 then
			return false, string.format("%d tile colours for %d spell colours", #Colors.TILE_COLORS, #Colors.SPELL_COLORS)
		end
		if Colors.isTileColor(NOT_A_COLOR) or pcall(SpellRegistry.getSpell, NOT_A_COLOR :: any, FIRST_TIER) then
			return false, NOT_A_COLOR .. " passed as a colour"
		end

		for name, spec in BossConfig.BOSS_TYPES do
			for _, color in (spec.wardColors or {}) :: { string } do
				if not Colors.isSpellColor(color) then
					return false, string.format("boss %s wards with %s, no spell colour", name, color)
				end
			end
		end
		return true, nil
	end,
}
