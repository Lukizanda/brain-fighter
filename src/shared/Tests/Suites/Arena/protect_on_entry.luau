--!strict

----------------------------------------------------------------------
-- protect_on_entry — landing in a running round opens a protection window
----------------------------------------------------------------------
-- A real `SessionRegistry.transferPlayer` into a round already Active is
-- announced on `PlayerEntered`, and Health's listener opens a window of
-- `ARRIVAL_PROTECTION_SEC`. A real hit through `applyDamage.process` is then
-- dropped. Going home to the lobby, which runs no round, opens none.
--
-- NOT covered: the client cue (the bubble drawn off `_protectedUntil`) needs
-- a client view; see vfx-sfx.md.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local DamageTypes = require(ReplicatedStorage.Shared.Health.DamageTypes)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local PvEBoss = require(ReplicatedStorage.Shared.GameMode.Modes.PvEBoss)
local Protection = require(ReplicatedStorage.Shared.Health.Protection)
local applyDamage = require(ServerScriptService.Server.Health.Scripts.HealthService.applyDamage)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local TEST_ARENA = "ProtectEntryTest"
local HIT = 5
local ACTIVE_TIMEOUT_SEC = 3
-- For the deferred event to reach HealthService.
local SETTLE_SEC = 0.1
-- Slack for the event delivery and the server clock between grant and read.
local WINDOW_TOLERANCE_SEC = 0.5

-- A round that needs nobody and never ends by itself.
local testMode: any = {
	name = "Protect entry test",
	getConfig = function()
		local config = table.clone(PvEBoss.getConfig()) :: any
		config.countdownSec = 0
		config.minPlayers = 0
		return config
	end,
	onPlayerJoin = function() end,
	onPlayerKill = function()
		return 0
	end,
	onRoundStart = function() end,
	onRoundEnd = function() end,
	checkWinCondition = function()
		return false, nil, nil
	end,
	getRoundLeader = function()
		return nil, nil
	end,
}

return {
	name = "protect_on_entry",

	run = function(ctx: any)
		local player: Player? = ctx.player
		local character = player and player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not player or not character or not humanoid then
			return
		end
		character:SetAttribute(HealthConstants.PROTECTED_UNTIL_ATTRIBUTE, nil)

		local session = SessionRegistry.create(TEST_ARENA, testMode)
		session:start()
		local deadline = os.clock() + ACTIVE_TIMEOUT_SEC
		while not session:isActive() and os.clock() < deadline do
			task.wait()
		end

		ctx.entered = session:isActive() and SessionRegistry.transferPlayer(player, TEST_ARENA)
		task.wait(SETTLE_SEC)
		local closesAt = Protection.closesAt(character)
		ctx.remaining = if closesAt then closesAt - workspace:GetServerTimeNow() else nil

		ctx.healthBefore = humanoid.Health
		ctx.result = applyDamage.process({
			sourcePlayer = nil,
			targetHumanoid = humanoid,
			baseDamage = HIT,
			damageType = DamageTypes.DamageType.Spell,
			hitZone = DamageTypes.HitZone.Torso,
			timestamp = os.clock(),
			cause = "FireballVolley",
		})
		ctx.healthAfter = humanoid.Health

		character:SetAttribute(HealthConstants.PROTECTED_UNTIL_ATTRIBUTE, nil)
		SessionRegistry.transferPlayer(player, Arena.LOBBY_ID)
		task.wait(SETTLE_SEC)
		ctx.protectedAtHome = Protection.closesAt(character) ~= nil
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.entered then
			return false, "no player on the server, or the round or transfer failed"
		end
		local expected = HealthConstants.ARRIVAL_PROTECTION_SEC
		if ctx.remaining == nil or ctx.remaining > expected or ctx.remaining < expected - WINDOW_TOLERANCE_SEC then
			return false, string.format("%s s left in the window, expected about %d", tostring(ctx.remaining), expected)
		end
		if ctx.result ~= nil or ctx.healthAfter ~= ctx.healthBefore then
			return false, string.format("a hit on the arrived player was not dropped (health %s -> %s)",
				tostring(ctx.healthBefore), tostring(ctx.healthAfter))
		end
		if ctx.protectedAtHome then
			return false, "going back to the lobby opened a protection window"
		end
		return true, nil
	end,

	teardown = function(ctx: any)
		local player: Player? = ctx.player
		if player then
			SessionRegistry.transferPlayer(player, Arena.LOBBY_ID)
			if player.Character then
				player.Character:SetAttribute(HealthConstants.PROTECTED_UNTIL_ATTRIBUTE, nil)
			end
		end
		SessionRegistry.destroy(TEST_ARENA)
	end,
}
