--!strict

----------------------------------------------------------------------
-- sudden_death_no_respawn — one last way back, then out until it ends
----------------------------------------------------------------------
-- The harness player in a real PvEBoss session whose clock is a few seconds
-- long. They die just before it runs out and come back once; they die again and
-- do not, which ends the round as the loss; the intermission then sends them
-- home with a body, and the arena is open again. GameModeService does all of the respawning.
--
-- NOT covered: watching a friend, which needs a second client.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local PvEBoss = require(ReplicatedStorage.Shared.GameMode.Modes.PvEBoss)
local CharacterRefs = require(ReplicatedStorage.Shared.Skills.CharacterRefs)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local roundEndedEvent = ServerScriptService.Server.GameMode.Events.RoundEnded :: BindableEvent

local TEST_ARENA = "SuddenDeathRespawnTest"
local CLOCK_SEC = 4
local ROUND_START_TIMEOUT_SEC = GameModeConstants.PVE_COUNTDOWN_SEC + 5
local RESPAWN_TIMEOUT_SEC = GameModeConstants.RESPAWN_TIME + 5
local SETTLE_SEC = 2
local GRACE_SEC = 0.5

return {
	name = "sudden_death_no_respawn",
	timeoutSec = 60,

	setup = function(ctx: any)
		ctx.problems = {}
		ctx.outcomes = {}
		ctx.clockBefore = workspace:GetAttribute(GameModeConstants.PVE_TIME_LIMIT_ATTRIBUTE)
		workspace:SetAttribute(GameModeConstants.PVE_TIME_LIMIT_ATTRIBUTE, CLOCK_SEC)
		if ctx.player then
			ctx.home = SessionRegistry.forPlayer(ctx.player)
			ctx.stoodAt = if ctx.player.Character then ctx.player.Character:GetPivot() else nil
			ctx.session = SessionRegistry.create(TEST_ARENA, PvEBoss)
		end
		ctx.connection = roundEndedEvent.Event:Connect(function(_winnerId: any, _winnerName: any, arenaId: any, outcome: any)
			if arenaId == TEST_ARENA then
				table.insert(ctx.outcomes, outcome or "none")
			end
		end)
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		if not player then
			return
		end
		ctx.ran = true
		local session = ctx.session
		local function check(condition: any, message: string): boolean
			if not condition then
				table.insert(ctx.problems, message)
			end
			return not not condition
		end
		local function waitFor(predicate: () -> boolean, seconds: number): boolean
			local deadline = os.clock() + seconds
			while not predicate() and os.clock() < deadline do
				task.wait()
			end
			return predicate()
		end
		local function isAlive(): boolean
			return CharacterRefs.isAlive(player.Character)
		end
		local function fall()
			local humanoid = CharacterRefs.humanoidOf(player.Character)
			if humanoid then
				humanoid.Health = 0
			end
		end

		if not check(SessionRegistry.transferPlayer(player, TEST_ARENA), "not let in") then
			return
		end
		session:start()
		check(waitFor(function()
			return session:isActive()
		end, ROUND_START_TIMEOUT_SEC), "the round never started")
		task.wait(1)
		fall()
		check(waitFor(function()
			return session:isSuddenDeath()
		end, CLOCK_SEC + SETTLE_SEC), "no sudden death")
		check(not isAlive(), "back before the clock ran out: nothing tested")
		if not check(waitFor(isAlive, RESPAWN_TIMEOUT_SEC), "someone already waiting did not come back") then
			return
		end
		task.wait(SETTLE_SEC)
		check(session:isActive() and #ctx.outcomes == 0, "over while they stood")

		local body = player.Character
		fall()
		check(waitFor(function()
			return #ctx.outcomes > 0
		end, SETTLE_SEC * 2), "nobody is left and the round goes on")
		-- Past the respawn, short of the intermission's end.
		task.wait(GameModeConstants.RESPAWN_TIME + GRACE_SEC)
		check(player.Character == body and not isAlive(), "respawned in sudden death")
		check(waitFor(function()
			return SessionRegistry.forPlayer(player) == ctx.home and isAlive()
		end, GameModeConstants.INTERMISSION_DURATION + SETTLE_SEC), "not sent home with a body")
		check(waitFor(function()
			return session:freeSeats() > 0
		end, SETTLE_SEC), "the arena stays closed to the next players")
		check(table.concat(ctx.outcomes, " ") == GameModeConstants.RoundOutcome.BossSurvived,
			"ended as " .. table.concat(ctx.outcomes, " "))
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.ran then
			return false, "no player on the server"
		end
		return #ctx.problems == 0, table.concat(ctx.problems, "; ")
	end,

	teardown = function(ctx: any)
		ctx.connection:Disconnect()
		workspace:SetAttribute(GameModeConstants.PVE_TIME_LIMIT_ATTRIBUTE, ctx.clockBefore)
		local player = ctx.player
		if player and ctx.home and SessionRegistry.forPlayer(player) ~= ctx.home then
			SessionRegistry.transferPlayer(player, ctx.home:getArenaId())
		end
		SessionRegistry.destroy(TEST_ARENA)
		-- Home is any of the lobby's pads; the next test expects the same one.
		if player and player.Character and ctx.stoodAt then
			player.Character:PivotTo(ctx.stoodAt)
		end
	end,
}
