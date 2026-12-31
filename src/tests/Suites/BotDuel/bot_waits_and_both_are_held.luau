--!strict

----------------------------------------------------------------------
-- bot_waits_and_both_are_held — the seconds before a bot duel starts
----------------------------------------------------------------------
-- The arena opens with a countdown. The bot has to be on its pad before the
-- human arrives and cannot be hurt; the human is held on their mark, at full
-- health whatever they arrived with; at the start the same bot is fair game and the human is free. Leaving during a
-- countdown frees the human too.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local Protection = require(ReplicatedStorage.Shared.Health.Protection)
local fixture = require(ServerStorage.Tests.Helpers.botDuelFixture)

local ARENA = "BotDuelTestHold"
local LEFT_ARENA = "BotDuelTestHoldLeft"
local COUNTDOWN_SEC = 3
local START_TIMEOUT_SEC = 10
local STILL_STUDS = 0.5
local HURT_HEALTH = 10
local LEVEL = Vector3.new(1, 0, 1)

type Ctx = {
	player: Player?,
	duel: fixture.Duel?,
	left: fixture.Duel?,
	problems: { string },
}

local function rootOf(player: Player): BasePart
	return (player.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
end

local function isHeld(player: Player): boolean
	return rootOf(player).Anchored
		and (player.Character :: Model):GetAttribute(Arena.START_HOLD_ATTRIBUTE) ~= nil
end

local function isFree(player: Player): boolean
	return not rootOf(player).Anchored
		and (player.Character :: Model):GetAttribute(Arena.START_HOLD_ATTRIBUTE) == nil
end

return {
	name = "bot_waits_and_both_are_held",
	timeoutSec = 60,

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

		-- Hurt in an earlier fight.
		local humanoid = (player.Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
		humanoid.Health = HURT_HEALTH

		local duel = fixture.open(ARENA, player, { arenaModel = true, opensWithCountdown = COUNTDOWN_SEC })
		ctx.duel = duel
		local rig: Model = duel.combatant.Character
		if not rig then
			check(false, "no bot before the round")
			return
		end
		check(not duel.session:isActive(), "the round was already running")
		check(Protection.isActive(rig), "the waiting bot can be hurt")
		check(isHeld(player), "the human is not held")
		task.wait()
		check(humanoid.Health == humanoid.MaxHealth, "the human waits at " .. tostring(humanoid.Health) .. " health")

		local botAt, humanAt = rig:GetPivot().Position, rootOf(player).Position
		fixture.waitUntil(function()
			return duel.session:getState() == GameModeConstants.RoundState.Countdown
				and duel.session:getTimeRemaining() <= 1
		end, START_TIMEOUT_SEC)
		-- Level only: it is still settling onto its pad when first seen.
		local moved = rig:GetPivot().Position - botAt
		check((moved * LEVEL).Magnitude < STILL_STUDS, "the bot moved before the start: " .. tostring(moved))
		check((rootOf(player).Position - humanAt).Magnitude < STILL_STUDS, "the human moved before the start")

		fixture.waitUntil(function()
			return duel.session:isActive()
		end, START_TIMEOUT_SEC)
		task.wait()
		check(duel.session:isActive(), "the round never started")
		check(duel.combatant.Character == rig, "the bot was replaced at the start")
		check(not Protection.isActive(rig), "the bot is still protected in the round")
		check(isFree(player), "the human is still held in the round")

		fixture.close(duel)
		ctx.duel = nil
		check(rig.Parent == nil, "the bot outlived its arena")

		local left = fixture.open(LEFT_ARENA, player, { arenaModel = true, opensWithCountdown = COUNTDOWN_SEC })
		ctx.left = left
		local waiting: Model? = left.combatant.Character
		check(isHeld(player), "the human is not held the second time")
		fixture.close(left)
		ctx.left = nil
		check(isFree(player), "leaving during the countdown left the human held")
		check(waiting and waiting.Parent == nil, "the waiting bot outlived its arena")
	end,

	teardown = function(ctx: Ctx)
		fixture.close(ctx.duel)
		fixture.close(ctx.left)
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
