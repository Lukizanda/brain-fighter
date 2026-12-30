--!strict

----------------------------------------------------------------------
-- instancer_enter_revalidates — the player moved while the arena streamed
----------------------------------------------------------------------
-- A player who leaves the lobby while `enter` is waiting on the stream is not
-- transferred: the arena is closed and they stay where they are. The wait is
-- stubbed so the move certainly happens during it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local NoOpMode = require(ReplicatedStorage.Shared.GameMode.Modes.NoOpMode)
local arenaTemplateFixture = require(ServerStorage.Tests.Helpers.arenaTemplateFixture)
local oneSeatMode = require(ServerStorage.Tests.Helpers.oneSeatMode)
local ArenaInstancer = require(ServerScriptService.Server.Arena.ArenaInstancer)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local ELSEWHERE = "EnterRevalidateTest"
local ENTER_TIMEOUT_SEC = 2

return {
	name = "instancer_enter_revalidates",

	setup = function(ctx: any)
		ctx.template = arenaTemplateFixture.build()
		local session = ctx.player and SessionRegistry.forPlayer(ctx.player)
		ctx.homeId = session and session:getArenaId()
		SessionRegistry.create(ELSEWHERE, NoOpMode)
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		if not player then
			return
		end
		local arenaId = ArenaInstancer.open(oneSeatMode, player, ctx.template)
		if not arenaId then
			return
		end
		ctx.arenaId = arenaId
		task.spawn(function()
			ctx.entered = ArenaInstancer.enter(arenaId, function()
				ctx.waiting = true
				while not ctx.release do
					task.wait()
				end
			end)
			ctx.done = true
		end)
		ctx.movedWhileWaiting = ctx.waiting == true and not ctx.done
		SessionRegistry.transferPlayer(player, ELSEWHERE)
		ctx.release = true
		local deadline = os.clock() + ENTER_TIMEOUT_SEC
		while not ctx.done and os.clock() < deadline do
			task.wait()
		end
		ctx.closed = ArenaInstancer.stateOf(arenaId) == nil
		local session = SessionRegistry.forPlayer(player)
		ctx.stayedIn = session and session:getArenaId()
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.arenaId then
			return false, "no player on the server, or open refused (see the log)"
		end
		if not ctx.movedWhileWaiting or not ctx.done then
			return false, string.format("fixture: moved during the wait=%s, enter returned=%s",
				tostring(ctx.movedWhileWaiting), tostring(ctx.done))
		end
		if ctx.entered or not ctx.closed or ctx.stayedIn ~= ELSEWHERE then
			return false, string.format("entered=%s closed=%s now in %s",
				tostring(ctx.entered), tostring(ctx.closed), tostring(ctx.stayedIn))
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		ctx.release = true
		if ctx.arenaId then
			ArenaInstancer.close(ctx.arenaId, "test teardown")
		end
		if ctx.player and ctx.homeId then
			SessionRegistry.transferPlayer(ctx.player, ctx.homeId)
		end
		SessionRegistry.destroy(ELSEWHERE)
		if ctx.template then
			ctx.template:Destroy()
		end
	end,
}
