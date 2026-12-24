--!strict

----------------------------------------------------------------------
-- BossFights
----------------------------------------------------------------------
-- The live fights, one per arena, and the game events that feed them.
-- BossService starts and stops a fight; anything else may only ask `get`
-- for a fight's scale and fighters.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local BossScaleConstants = require(ReplicatedStorage.Shared.Boss.BossScaleConstants)
local BossScaleRules = require(script.Parent.BossScaleRules)
local BossScaling = require(script.Parent.BossScaling)

local log = Logger.new("BossFights")

local server = ServerScriptService.Server
local blockConsumedEvent = server.BlockShoot.Events.BlockConsumed :: BindableEvent
local playerDamagedEvent = server.Health.Events.PlayerDamaged :: BindableEvent
local spellCastEvent = server.SpellCast.Events.SpellCast :: BindableEvent
local wordMemorizedEvent = server.Economy.Events.WordMemorized :: BindableEvent
-- Server-side fact for analytics: (player, secondsAdded, fighters, reason, healthBand)
local bossScaledEvent = server.Boss.Events.BossScaled :: BindableEvent

type Fight = { scaling: BossScaling.BossScaling, humanoid: Humanoid }

local fights: { [string]: Fight } = {}

local BossFights = {}

-- A boss has appeared in this arena. Call before anything reads its max
-- health as final: the roster's share is applied here.
function BossFights.start(arenaId: string, humanoid: Humanoid, onScaled: (report: BossScaling.Report) -> ())
	local scaling = BossScaling.new({
		humanoid = humanoid,
		now = os.clock,
		isPresent = function(player: Player): boolean
			local session = SessionRegistry.forPlayer(player)
			return player.Parent ~= nil and session ~= nil and session:getArenaId() == arenaId
		end,
		extendTime = function(seconds: number): number
			local session = SessionRegistry.forArena(arenaId)
			return if session then session:extendTime(seconds, BossScaleConstants.MAX_ROUND_SEC_LEFT) else 0
		end,
		onScaled = function(report: BossScaling.Report)
			log:info(string.format("[%s] boss scaled to %d fighters (%s)", arenaId, report.fighters, report.reason))
			bossScaledEvent:Fire(report.player, report.addedSec, report.fighters, report.reason,
				BossScaleRules.healthBand(report.healthFraction))
			onScaled(report)
		end,
	})
	fights[arenaId] = { scaling = scaling, humanoid = humanoid }
	scaling:start(SessionRegistry.rosterOf(arenaId) or {})
end

-- The round is over. A dead boss's fight stays readable until then.
function BossFights.stop(arenaId: string)
	fights[arenaId] = nil
end

-- The arena's fight as it stands, or nil when it has none.
function BossFights.get(arenaId: string): BossScaling.Snapshot?
	local fight = fights[arenaId]
	return if fight then fight.scaling:snapshot() else nil
end

local function fightOf(player: Player): Fight?
	local session = SessionRegistry.forPlayer(player)
	return if session then fights[session:getArenaId()] else nil
end

blockConsumedEvent.Event:Connect(function(player: Player)
	local fight = fightOf(player)
	if fight then
		fight.scaling:recordFighterAction(player)
	end
end)

playerDamagedEvent.Event:Connect(function(sourcePlayer: Player?, targetHumanoid: Humanoid)
	if not sourcePlayer then
		return
	end
	local fight = fightOf(sourcePlayer)
	if fight and fight.humanoid == targetHumanoid then
		fight.scaling:recordFighterAction(sourcePlayer)
	end
end)

local function onActivity(player: Player)
	local fight = fightOf(player)
	if fight then
		fight.scaling:recordActivity(player)
	end
end

spellCastEvent.Event:Connect(onActivity)
wordMemorizedEvent.Event:Connect(onActivity)

return BossFights
