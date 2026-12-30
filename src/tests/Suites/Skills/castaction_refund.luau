--!strict

----------------------------------------------------------------------
-- castaction_refund — handing back a cast the server refused unpaid
----------------------------------------------------------------------
-- `CastAction.refund` returns the spell's cost to its own colour only,
-- stops at the reservoir cap, and ignores a color/tier that names no spell.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CastAction       = require(ReplicatedStorage.Shared.CastAction)
local EnergyReservoirs = require(ReplicatedStorage.Shared.EnergyReservoirs)
local SpellRegistry    = require(ReplicatedStorage.Shared.SpellRegistry)

local COLOR = "red"
local TIER = 3
local START = 10
local OTHER_START = 7
local NEAR_CAP_GAP = 2
local BAD_TIER = 99

type Ctx = {
	reservoir: any,
	refunded: number,
	others: { number },
	capped: number,
	afterBad: number,
	badOk: boolean,
}

return {
	name = "castaction_refund",

	setup = function(ctx: Ctx)
		local reservoir = EnergyReservoirs.new()
		reservoir:add(COLOR, START)
		reservoir:add("blue", OTHER_START)
		ctx.reservoir = reservoir
	end,

	run = function(ctx: Ctx)
		local reservoir = ctx.reservoir
		CastAction.refund(COLOR, TIER, reservoir)
		ctx.refunded = reservoir:get(COLOR)
		ctx.others = { reservoir:get("green"), reservoir:get("blue") }

		reservoir:add(COLOR, EnergyReservoirs.CAP_PER_COLOR - NEAR_CAP_GAP - ctx.refunded)
		CastAction.refund(COLOR, TIER, reservoir)
		ctx.capped = reservoir:get(COLOR)

		ctx.badOk = pcall(function()
			CastAction.refund(COLOR, BAD_TIER, reservoir)
			CastAction.refund("purple" :: any, TIER, reservoir)
		end)
		ctx.afterBad = reservoir:get(COLOR)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		local cost = SpellRegistry.getSpell(COLOR, TIER).cost
		if ctx.refunded ~= START + cost then
			return false, string.format("refund: %d, expected %d", ctx.refunded, START + cost)
		end
		if ctx.others[1] ~= 0 or ctx.others[2] ~= OTHER_START then
			return false, "refund touched another colour"
		end
		if ctx.capped ~= EnergyReservoirs.CAP_PER_COLOR then
			return false, string.format("refund near the cap left %d, expected %d", ctx.capped, EnergyReservoirs.CAP_PER_COLOR)
		end
		if not ctx.badOk or ctx.afterBad ~= ctx.capped then
			return false, "an invalid color/tier threw or changed the reservoir"
		end
		return true, string.format("refunds %d to its colour, capped, invalid ignored", cost)
	end,

	teardown = function(ctx: Ctx)
		if ctx.reservoir then
			ctx.reservoir:destroy()
		end
	end,
}
