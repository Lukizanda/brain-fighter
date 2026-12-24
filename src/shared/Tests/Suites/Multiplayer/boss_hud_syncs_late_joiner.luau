--!strict

----------------------------------------------------------------------
-- boss_hud_syncs_late_joiner — joining mid-fight sends the boss state
----------------------------------------------------------------------
-- BossHudSync with a stand-in lookup and a recording `send`, driven by real
-- transfers of the harness player: entering an arena with a live boss sends
-- its current health and phase once; entering one without sends nothing.
-- The server cannot see what a client received, so BossService's own wiring
-- of the module is not covered here.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local NoOpMode = require(ReplicatedStorage.Shared.GameMode.Modes.NoOpMode)
local BossHudSync = require(ServerScriptService.Server.Boss.Scripts.BossHudSync)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local TEST_ARENA = "BossHudSyncTest"
local HEALTH, MAX_HEALTH, PHASE, FIGHTERS = 40, 100, 2, 3
-- Attribute signals are delivered at the next resumption point.
local SIGNAL_SETTLE_SEC = 0.1

type Ctx = {
	player: Player?,
	syncSent: { BossHudSync.State },
	syncWatcher: BossHudSync.Watcher?,
}

return {
	name = "boss_hud_syncs_late_joiner",

	run = function(ctx: Ctx)
		ctx.syncSent = {}
		local player = ctx.player
		if not player then
			return
		end

		local watcher = BossHudSync.new(function(arenaId: string)
			if arenaId ~= TEST_ARENA then
				return nil
			end
			return { health = HEALTH, maxHealth = MAX_HEALTH, phaseIndex = PHASE, fighters = FIGHTERS }
		end, function(_player: Player, state: BossHudSync.State)
			table.insert(ctx.syncSent, state)
		end)
		ctx.syncWatcher = watcher
		watcher:watch(player)

		SessionRegistry.create(TEST_ARENA, NoOpMode)
		SessionRegistry.transferPlayer(player, TEST_ARENA)
		task.wait(SIGNAL_SETTLE_SEC)
		SessionRegistry.transferPlayer(player, Arena.LOBBY_ID)
		task.wait(SIGNAL_SETTLE_SEC)
	end,

	teardown = function(ctx: Ctx)
		if ctx.syncWatcher then
			ctx.syncWatcher:destroy()
		end
		if ctx.player then
			SessionRegistry.transferPlayer(ctx.player, Arena.LOBBY_ID)
		end
		SessionRegistry.destroy(TEST_ARENA)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if not ctx.player then
			return false, "no player on the server — nobody to join"
		end
		if #ctx.syncSent ~= 1 then
			return false, string.format("sent %d times, expected 1 (on entering the boss arena)", #ctx.syncSent)
		end
		local state = ctx.syncSent[1]
		if state.health ~= HEALTH or state.maxHealth ~= MAX_HEALTH or state.phaseIndex ~= PHASE
			or state.fighters ~= FIGHTERS then
			return false, "sent a state other than the live one"
		end
		return true, nil
	end,
}
