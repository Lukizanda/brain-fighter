--!strict

----------------------------------------------------------------------
-- bot_duel_reports_analytics_and_tip — a lost duel, end to end
----------------------------------------------------------------------
-- The real service, with a recording analytics backend and tip sender: the
-- start event, then the bot kills the human and wins, giving the end event
-- and a tip about that blow.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local BotDuelTips = require(ReplicatedStorage.Shared.BotDuel.BotDuelTips)
local DamageTypes = require(ReplicatedStorage.Shared.Health.DamageTypes)
local Protection = require(ReplicatedStorage.Shared.Health.Protection)
local SkillEffects = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local brainFixture = require(ServerStorage.Tests.Helpers.botBrainFixture)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ARENA = "BT_reports"
local TIMEOUT_SEC = 8
-- BindableEvent handlers run deferred.
local SETTLE_SEC = 0.3

type Event = { name: string, fields: { [string]: string } }

type Ctx = {
	player: Player?,
	duel: fixture.Duel?,
	events: { Event },
	tips: { string },
}

local function modules(): (any, any, any)
	local server = ServerScriptService.Server
	return require(server.BotDuel.BotDuelAnalytics),
		require(server.BotDuel.BotDuelLossTip),
		require(server.Analytics.AnalyticsSink)
end

-- The latest: an earlier test's duel can end late, into this recorder.
local function eventNamed(ctx: Ctx, name: string): Event?
	for index = #ctx.events, 1, -1 do
		if ctx.events[index].name == name then
			return ctx.events[index]
		end
	end
	return nil
end

return {
	name = "bot_duel_reports_analytics_and_tip",

	setup = function(ctx: Ctx)
		ctx.events = {}
		ctx.tips = {}
		local Analytics, LossTip, AnalyticsSink = modules()
		Analytics.setSink(AnalyticsSink.new({
			onboardingStep = function() end,
			custom = function(_player, name, _value, fields)
				table.insert(ctx.events, { name = name, fields = fields or {} })
			end,
		}))
		LossTip.setSender(function(_player, cause)
			table.insert(ctx.tips, cause)
		end)
	end,

	run = function(ctx: Ctx)
		local player = ctx.player
		if not player then
			return
		end
		local duel = fixture.open(ARENA, player)
		ctx.duel = duel
		local rig: Model? = duel.combatant.Character
		brainFixture.waitUnprotected(player)
		local character = player.Character
		if not rig or not character or Protection.isActive(character) then
			return
		end
		SkillEffects.apply({ kind = "damage", fractionOfMaxHP = 1 }, character, rig, "Inferno")
		task.wait(SETTLE_SEC)
		duel.winnerId = duel.combatant.UserId
		duel.endRound = true
		fixture.waitUntil(function()
			return rig.Parent == nil
		end, TIMEOUT_SEC)
		task.wait(SETTLE_SEC)
	end,

	teardown = function(ctx: Ctx)
		fixture.close(ctx.duel)
		local Analytics, LossTip = modules()
		Analytics.setSink(nil)
		LossTip.setSender(nil)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if not ctx.player then
			return false, "no player on the server"
		end
		local started = eventNamed(ctx, "bot_duel_start")
		local ended = eventNamed(ctx, "bot_duel_end")
		if not started or not ended then
			return false, "missing a start or end event"
		end
		local outcome = false
		for _, value in ended.fields do
			outcome = outcome or value == "loss"
		end
		if not outcome then
			return false, "the end event does not say loss"
		end
		if #ctx.tips ~= 1 then
			return false, string.format("%d tips sent, expected 1", #ctx.tips)
		end
		if BotDuelTips.forCause(ctx.tips[1]) == BotDuelTips.forCause(tostring(DamageTypes.Cause.Unknown)) then
			return false, "the tip is not about the killing blow: " .. ctx.tips[1]
		end
		return true, nil
	end,
}
