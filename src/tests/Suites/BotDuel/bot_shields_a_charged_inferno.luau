--!strict

----------------------------------------------------------------------
-- bot_shields_a_charged_inferno — two taps, one, or none
----------------------------------------------------------------------
-- A red charge held past a Fireball is answered just before it could land,
-- with the taps it can pay for, dropping a charge of its own that would be
-- away too late. A Fireball-length charge is not answered, nor any by a
-- frozen bot. The charge is real (`ChargeState`); the clock is ours, and
-- reads from its start. Casts are only recorded.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local brainFixture = require(ServerStorage.Tests.Helpers.botBrainFixture)

local ARENA = "BT_shields"
local MARGIN_SEC = 0.05

type Ctx = {
	player: Player?,
	opened: brainFixture.Brain?,
	problems: { string },
}

return {
	name = "bot_shields_a_charged_inferno",

	setup = function(ctx: Ctx)
		ctx.problems = {}
	end,

	run = function(ctx: Ctx)
		local player = ctx.player
		if not player then
			return
		end
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end
		local C = require(ServerScriptService.Server.BotDuel.BotDuelConstants) :: any
		local BotShield = require(ServerScriptService.Server.BotDuel.BotShield) :: any
		local ChargeState = require(ServerScriptService.Server.SpellCast.ChargeState) :: any
		local opened = brainFixture.open(ARENA, player)
		ctx.opened = opened
		local brain, body = opened.brain, opened.body
		local id = opened.duel.combatant.UserId
		local energy = brainFixture.energy()
		brainFixture.waitUnprotected(player)
		local character = player.Character
		if not character then
			check(false, "no character")
			return
		end
		brain._persona = setmetatable({ reactChance = 1 }, { __index = brain._persona })
		local taps = 0
		brain._castThrough = function(_id, _character, color, tier)
			if color == C.SHIELD_SPELL.color and tier == C.SHIELD_SPELL.tier then
				taps += 1
			end
			return true
		end

		local startedAt = 0
		-- A fresh charge from the human, with `blue` banked.
		local function charge(blue: number)
			ChargeState.finish(character, 0)
			task.wait()
			ChargeState.set(character, "red", 0)
			startedAt = ChargeState.current(character).startedAt
			energy.devSetCeiling(id, "blue", blue)
			brain._shield = BotShield.new(Random.new(1))
			taps = 0
		end
		-- An Inferno can land from 3 s.
		local due = 3 - C.SHIELD_LEAD_SEC
		-- Noticed, then looked at again `seconds` in.
		local function watch(blue: number, seconds: number, releaseAfter: number?): number
			charge(blue)
			brain._charge = if releaseAfter
				then { color = "red", tier = 2, startedAt = startedAt, releaseAt = startedAt + releaseAfter, shown = 0 }
				else nil
			brain:_watchShield(body, startedAt + C.SHIELD_NOTICE_SEC + MARGIN_SEC)
			brain:_watchShield(body, startedAt + seconds)
			return taps
		end

		check(watch(10, due - MARGIN_SEC) == 0, "tapped long before an Inferno could land")
		check(watch(10, due + MARGIN_SEC) == 2, "did not tap twice with the blue for it")
		check(watch(5, due + MARGIN_SEC) == 1, "did not tap once with the blue for one")
		check(watch(4, due + MARGIN_SEC) == 0, "tapped with no blue")

		check(watch(10, due + MARGIN_SEC, due) == 0 and brain._charge ~= nil,
			"dropped a shot that would be away in time")
		check(watch(10, due + MARGIN_SEC, 5) == 2 and brain._charge == nil,
			"kept a shot that would be away too late")
		brain._charge = nil

		-- A Fireball: let go before it was anything more.
		charge(10)
		brain:_watchShield(body, startedAt + C.SHIELD_NOTICE_SEC - MARGIN_SEC)
		ChargeState.finish(character, 2)
		brain:_watchShield(body, startedAt + due + MARGIN_SEC)
		check(taps == 0, "shielded a Fireball")

		-- Frozen, its brain does nothing.
		charge(10)
		body.model:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, true)
		brain:tick(body, startedAt + C.SHIELD_NOTICE_SEC + MARGIN_SEC)
		brain:tick(body, startedAt + due + MARGIN_SEC)
		check(taps == 0, "tapped while frozen")
		body.model:SetAttribute(SkillConstants.FROZEN_ATTRIBUTE, nil)
		brain:tick(body, startedAt + C.SHIELD_NOTICE_SEC + MARGIN_SEC)
		brain:tick(body, startedAt + due + MARGIN_SEC)
		check(taps == 2, "a running brain did not tap")
		ChargeState.finish(character, 0)
	end,

	teardown = function(ctx: Ctx)
		brainFixture.close(ctx.opened)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if not ctx.player then
			return false, "no player on the server"
		end
		if #ctx.problems > 0 then
			return false, table.concat(ctx.problems, "; ")
		end
		return true, nil
	end,
}
