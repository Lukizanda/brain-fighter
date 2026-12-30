--!strict

----------------------------------------------------------------------
-- transfer_places_dead_player — no living body to pivot
----------------------------------------------------------------------
-- The harness player is killed and transferred before their respawn timer
-- runs. They must get a new, living character standing on a pad of the target
-- arena, and the old body's respawn must not replace it afterwards.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local NoOpMode = require(ReplicatedStorage.Shared.GameMode.Modes.NoOpMode)
local SpawnManager = require(ServerScriptService.Server.GameMode.Scripts.GameModeService.SpawnManager)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local TEST_ARENA = "DeadTransferTest"
-- For Died to be delivered before the transfer looks at the body.
local DEATH_SETTLE_SEC = 0.2
-- Past the respawn the old body's death scheduled.
local PAST_RESPAWN_SEC = GameModeConstants.RESPAWN_TIME + 1
-- From a pad to a character put on it, with a frame or two of falling.
local ON_PAD_STUDS = 12

type Ctx = {
	player: Player?,
	deadHomeId: string?,
	deadProblem: string?,
}

local function nearestPadStuds(position: Vector3): number
	local nearest = math.huge
	for _, pad in SpawnManager.getSpawnPoints(TEST_ARENA) do
		nearest = math.min(nearest, (pad.Position - position).Magnitude)
	end
	return nearest
end

local function transferDead(player: Player): string?
	local oldBody = player.Character
	local humanoid = oldBody and oldBody:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return "the player has no character to kill"
	end
	humanoid.Health = 0
	task.wait(DEATH_SETTLE_SEC)

	if not SessionRegistry.transferPlayer(player, TEST_ARENA) then
		return "transferPlayer returned false"
	end
	local newBody = player.Character
	local newHumanoid = newBody and newBody:FindFirstChildOfClass("Humanoid")
	if not newBody or newBody == oldBody or not newHumanoid or newHumanoid.Health <= 0 then
		return "no new living character after the transfer"
	end
	local studs = nearestPadStuds(newBody:GetPivot().Position)
	if studs > ON_PAD_STUDS then
		return string.format("%.0f studs from the nearest pad of the arena", studs)
	end

	task.wait(PAST_RESPAWN_SEC)
	if player.Character ~= newBody then
		return "the old body's respawn replaced the character the transfer gave"
	end
	return nil
end

return {
	name = "transfer_places_dead_player",

	setup = function(ctx: Ctx)
		local home = ctx.player and SessionRegistry.forPlayer(ctx.player)
		ctx.deadHomeId = if home then home:getArenaId() else nil
		SessionRegistry.create(TEST_ARENA, NoOpMode)
	end,

	run = function(ctx: Ctx)
		local player = ctx.player
		ctx.deadProblem = if player then transferDead(player) else "no player on the server"
	end,

	teardown = function(ctx: Ctx)
		if ctx.player and ctx.deadHomeId then
			SessionRegistry.transferPlayer(ctx.player, ctx.deadHomeId)
		end
		SessionRegistry.destroy(TEST_ARENA)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		return ctx.deadProblem == nil, ctx.deadProblem
	end,
}
