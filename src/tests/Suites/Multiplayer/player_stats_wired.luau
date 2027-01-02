--!strict

----------------------------------------------------------------------
-- player_stats_wired — the real events reach the harness player's stats
----------------------------------------------------------------------
-- Fires the domain events by hand and reads PlayerData and StatsChanged.
-- Studio's store is a mock, so nothing is saved. The rules themselves are in
-- Unit/player_stats_rules; here it is the wiring, the real BossFights clock
-- and fighter list, and which mode counts as a duel.
----------------------------------------------------------------------

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local NoOpMode = require(ReplicatedStorage.Shared.GameMode.Modes.NoOpMode)
local PvPBotDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPBotDuel)
local PvPDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPDuel)

local server = ServerScriptService.Server
local BossFights = require(server.Boss.Scripts.BossFights)
local PlayerData = require(server.PlayerData.PlayerData)
local SessionRegistry = require(server.GameMode.Scripts.SessionRegistry)
local StatsCalendar = require(server.PlayerStats.StatsCalendar)

local wordMemorizedEvent = server.Economy.Events.WordMemorized :: BindableEvent
local wordGrantedEvent = server.Economy.Events.WordGranted :: BindableEvent
local roundStartedEvent = server.GameMode.Events.RoundStarted :: BindableEvent
local roundEndedEvent = server.GameMode.Events.RoundEnded :: BindableEvent
local statsChangedEvent = server.PlayerStats.Events.StatsChanged :: BindableEvent
local bossDefeatedEvent = ReplicatedStorage.Shared.Boss.BossEvents.BossDefeated :: BindableEvent

local BOSS_ARENA = "StatsWiredBoss"
local DUEL_ARENA = "StatsWiredDuel"
local BOT_ARENA = "StatsWiredBot"
local LOAD_WAIT_SEC = 5
-- BindableEvent handlers run deferred.
local SETTLE_SEC = 0.2
local FIGHT_SEC = 0.5
local FIGHT_SLACK_SEC = 0.3
local MS_PER_SEC = 1000

type Ctx = { player: Player?, failures: { string }, connection: RBXScriptConnection?, model: Model? }

return {
	name = "player_stats_wired",

	run = function(ctx: Ctx)
		ctx.failures = {}
		local function expect(label: string, ok: boolean, detail: any?)
			if not ok then
				table.insert(ctx.failures, `{label} ({detail})`)
			end
		end
		local player = ctx.player
		assert(player, "no player on the server")
		assert(PlayerData.waitForLoaded(player, LOAD_WAIT_SEC), "the player's data did not load")

		local function stats(): any
			return PlayerData.getStats(player, StatsCalendar.weekNumber(os.time()))
		end
		local kinds: { string } = {}
		ctx.connection = statsChangedEvent.Event:Connect(function(who: Player, kind: string)
			if who == player then
				table.insert(kinds, kind)
			end
		end)

		-- Words: no real word, so an earlier test cannot have spelled it.
		local word = "TEST" .. string.gsub(HttpService:GenerateGUID(false), "-", "")
		local before = stats()
		wordGrantedEvent:Fire(player, word, { red = 4 }, "bomb")
		task.wait(SETTLE_SEC)
		expect("a granted word counted", stats().wordCount == before.wordCount, stats().wordCount)
		wordMemorizedEvent:Fire(player, word, { red = 4 })
		wordMemorizedEvent:Fire(player, word, { red = 4 })
		task.wait(SETTLE_SEC)
		expect("a word spelled twice", stats().wordCount == before.wordCount + 1, stats().wordCount)

		-- A solo fight on the real BossFights.
		local model = Instance.new("Model")
		model.Name = "StatsWired_Rig"
		local humanoid = Instance.new("Humanoid")
		humanoid.Parent = model
		model.Parent = workspace
		ctx.model = model
		SessionRegistry.create(BOSS_ARENA, NoOpMode):addPlayer(player)
		BossFights.start(BOSS_ARENA, humanoid, function() end)
		task.wait(FIGHT_SEC) -- the head start: not part of the length
		BossFights.markActing(BOSS_ARENA)
		task.wait(FIGHT_SEC)
		local live = BossFights.get(BOSS_ARENA)
		expect("a living boss has a length", live ~= nil and live.lengthSec == nil)
		expect("one fighter is not solo", live ~= nil and live.isSolo)
		BossFights.markDead(BOSS_ARENA)
		bossDefeatedEvent:Fire(BOSS_ARENA)
		task.wait(SETTLE_SEC)
		local dead = BossFights.get(BOSS_ARENA)
		local length = if dead then dead.lengthSec else nil
		expect("the fight's length", length ~= nil and math.abs(length - FIGHT_SEC) < FIGHT_SLACK_SEC, length)
		expect("the boss kill", stats().bossKills == before.bossKills + 1, stats().bossKills)
		expect("the solo time", length ~= nil and stats().week.bestSoloMs ~= nil
			and stats().week.bestSoloMs <= math.round(length * MS_PER_SEC), stats().week.bestSoloMs)

		-- Duels: the sessions never start, so only these events speak for them.
		local rival: any = { UserId = -player.UserId - 1, Name = "Rival" }
		SessionRegistry.create(BOT_ARENA, PvPBotDuel)
		SessionRegistry.create(DUEL_ARENA, PvPDuel)
		for _, arenaId in { BOT_ARENA, DUEL_ARENA } do
			roundStartedEvent:Fire({ player, rival }, arenaId)
			task.wait(SETTLE_SEC)
			roundEndedEvent:Fire(player.UserId, player.Name, arenaId, "Forfeit")
			task.wait(SETTLE_SEC)
			local want = before.duelsWon + (if arenaId == DUEL_ARENA then 1 else 0)
			expect(`duels won after {arenaId}`, stats().duelsWon == want, stats().duelsWon)
		end

		local heard = table.concat(kinds, " ")
		expect("StatsChanged", heard == "word bossKill duelWin", heard)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		return #ctx.failures == 0, table.concat(ctx.failures, "; ")
	end,

	teardown = function(ctx: Ctx)
		if ctx.connection then
			ctx.connection:Disconnect()
		end
		BossFights.stop(BOSS_ARENA)
		for _, arenaId in { BOSS_ARENA, DUEL_ARENA, BOT_ARENA } do
			SessionRegistry.destroy(arenaId)
		end
		if ctx.model then
			ctx.model:Destroy()
		end
	end,
}
