--!strict

----------------------------------------------------------------------
-- boss_scale_mid_round_join — a real join into a running boss round
----------------------------------------------------------------------
-- The harness player is transferred into a round already Active: banked
-- energy is emptied where the mode asks and kept where it does not, the
-- first pop makes them a fighter and puts time on the clock, and the clock
-- never takes more than its cap or moves outside a round.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local PvEBoss = require(ReplicatedStorage.Shared.GameMode.Modes.PvEBoss)
local EnergyLedger = require(ServerScriptService.Server.Economy.EnergyLedger)
local BossFights = require(ServerScriptService.Server.Boss.Scripts.BossFights)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local BOSS_ARENA = "ScaleJoinTest"
local PLAIN_ARENA = "ScaleJoinPlainTest"
local TIME_LIMIT = 100
local BASE = 1500
local BANKED = 20
local COLOR = "red"
local SETTLE_SEC = 0.2
local ACTIVE_TIMEOUT_SEC = 3

-- A round that needs nobody and never ends by itself.
local function testMode(clearsEnergy: boolean): any
	return {
		name = "Scale join test",
		getConfig = function()
			local config = table.clone(PvEBoss.getConfig()) :: any
			config.timeLimit = TIME_LIMIT
			config.countdownSec = 0
			config.minPlayers = 0
			config.clearsEnergyOnLateJoin = clearsEnergy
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
end

type Ctx = { player: Player?, model: Model?, failures: { string } }

local function waitActive(session: any)
	local deadline = os.clock() + ACTIVE_TIMEOUT_SEC
	while not session:isActive() and os.clock() < deadline do
		task.wait()
	end
end

local function banked(player: Player): number
	return EnergyLedger.snapshot(player.UserId).ceiling[COLOR] or 0
end

return {
	name = "boss_scale_mid_round_join",

	run = function(ctx: Ctx)
		ctx.failures = {}
		local function expect(label: string, ok: boolean, detail: any?)
			if not ok then
				table.insert(ctx.failures, label .. " (" .. tostring(detail) .. ")")
			end
		end
		local player = ctx.player
		assert(player, "no player on the server")

		local plain = SessionRegistry.create(PLAIN_ARENA, testMode(false))
		local session = SessionRegistry.create(BOSS_ARENA, testMode(true))
		expect("time moved outside a round", session:extendTime(30, 300) == 0)
		plain:start()
		session:start()
		waitActive(plain)
		waitActive(session)

		local model = Instance.new("Model")
		model.Name = "ScaleJoin_Rig"
		local humanoid = Instance.new("Humanoid")
		humanoid.MaxHealth = BASE
		humanoid.Health = BASE
		humanoid.Parent = model
		model.Parent = workspace
		ctx.model = model
		BossFights.start(BOSS_ARENA, humanoid, function() end)

		EnergyLedger.devSetCeiling(player.UserId, COLOR, BANKED)
		SessionRegistry.transferPlayer(player, PLAIN_ARENA)
		task.wait(SETTLE_SEC)
		expect("energy cleared by a mode that does not ask", banked(player) == BANKED, banked(player))
		SessionRegistry.transferPlayer(player, BOSS_ARENA)
		task.wait(SETTLE_SEC)
		expect("energy kept on a mid-round join", banked(player) == 0, banked(player))

		local joined = BossFights.get(BOSS_ARENA)
		expect("a joiner who has not acted is listed", joined ~= nil and #joined.list == 0)

		local before = session:getTimeRemaining()
		local popped = ServerScriptService.Server.BlockShoot.Events.BlockConsumed :: BindableEvent
		popped:Fire(player, "a", COLOR, BOSS_ARENA, false)
		task.wait(SETTLE_SEC)
		local fight = BossFights.get(BOSS_ARENA)
		expect("first pop did not make a fighter", fight ~= nil and #fight.list == 1 and fight.activeCount == 1)
		expect("a lone fighter scaled the boss", humanoid.MaxHealth == BASE, humanoid.MaxHealth)
		local gained = session:getTimeRemaining() - before
		-- One clock tick may land between the two readings.
		expect("first pop added no time", gained >= 44 and gained <= 45, gained)

		session:extendTime(1000, 300)
		expect("clock passed its cap", session:getTimeRemaining() == 300, session:getTimeRemaining())
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		return #ctx.failures == 0, table.concat(ctx.failures, "; ")
	end,

	teardown = function(ctx: Ctx)
		BossFights.stop(BOSS_ARENA)
		if ctx.player then
			SessionRegistry.transferPlayer(ctx.player, Arena.LOBBY_ID)
		end
		SessionRegistry.destroy(BOSS_ARENA)
		SessionRegistry.destroy(PLAIN_ARENA)
		if ctx.model then
			ctx.model:Destroy()
		end
	end,
}
