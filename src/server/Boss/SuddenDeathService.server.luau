--!strict

----------------------------------------------------------------------
-- SuddenDeathService
----------------------------------------------------------------------
-- The meteors of a boss fight whose clock has run out. The round says when
-- that is (`SuddenDeathStarted`, RoundManager) and who is out; this runs one
-- MeteorShower for the arena until the boss falls, the round ends or the arena
-- closes, and then has the clients take away whatever is still in the air.
--
-- Damage goes through Health, so arrival protection, shields and the quiet
-- while a boss dies all hold. Clients draw every bit of it (MeteorVisuals).
-- It also dates the start on the boss, for what he says about it.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local C = require(ReplicatedStorage.Shared.Boss.SuddenDeathConstants)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BroadcastAudience = require(ReplicatedStorage.Shared.GameMode.BroadcastAudience)
local DamageTypes = require(ReplicatedStorage.Shared.Health.DamageTypes)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local groundUnder = require(ReplicatedStorage.Shared.Skills.groundUnder)
local ArenaLifecycle = require(ServerScriptService.Server.Arena.ArenaLifecycle)
local applyDamage = require(ServerScriptService.Server.Health.Scripts.HealthService.applyDamage)

local MeteorShower = require(script.Parent.Scripts.MeteorShower)

local bossEvents = ReplicatedStorage.Shared.Boss.BossEvents
local meteorFallsRemote = bossEvents.MeteorFalls :: RemoteEvent
local meteorsClearedRemote = bossEvents.MeteorsCleared :: RemoteEvent
local bossDefeatedEvent = bossEvents.BossDefeated :: BindableEvent
local gameModeEvents = ServerScriptService.Server.GameMode.Events
local roundStartedEvent = gameModeEvents.RoundStarted :: BindableEvent
local roundEndedEvent = gameModeEvents.RoundEnded :: BindableEvent
local suddenDeathStartedEvent = gameModeEvents.SuddenDeathStarted :: BindableEvent

local log = Logger.new("SuddenDeathService")

local showers: { [string]: MeteorShower.MeteorShower } = {}
local connections: { RBXScriptConnection } = {}
local unsubscribeClosing: (() -> ())? = nil

local function rigsIn(arenaId: string): { Hittables.Hittable }
	return Hittables.collect(BroadcastAudience.forArena(arenaId), arenaId)
end

local function dateBoss(arenaId: string, startedAt: number)
	for _, boss in CollectionService:GetTagged(SkillConstants.BOSS_TAG) do
		if boss:IsDescendantOf(workspace) and Arena.idOf(boss) == arenaId then
			boss:SetAttribute(C.STARTED_AT_ATTRIBUTE, startedAt)
		end
	end
end

local function stop(arenaId: string)
	local shower = showers[arenaId]
	if not shower then
		return
	end
	showers[arenaId] = nil
	shower:stop()
	BroadcastAudience.fire(meteorsClearedRemote, BroadcastAudience.forArena(arenaId))
	log:info(string.format("[%s] no more meteors", arenaId))
end

local function start(arenaId: string, startedAt: number)
	stop(arenaId)
	dateBoss(arenaId, startedAt)
	showers[arenaId] = MeteorShower.new({
		startedAt = startedAt,
		listTargets = function(): { MeteorShower.Target }
			local targets: { MeteorShower.Target } = {}
			for _, rig in rigsIn(arenaId) do
				if rig.player and rig.hum.Health > 0 then
					table.insert(targets, { userId = rig.player.UserId, root = rig.hrp, humanoid = rig.hum })
				end
			end
			return targets
		end,
		groundUnder = function(target: MeteorShower.Target): Vector3?
			local from = target.root.Position
			local ground = groundUnder(from, rigsIn(arenaId), C.GROUND_PROBE_STUDS)
			return if ground ~= from then ground else nil
		end,
		announce = function(meteor: MeteorShower.Meteor)
			BroadcastAudience.fire(meteorFallsRemote, BroadcastAudience.forArena(arenaId), meteor)
		end,
		hurt = function(target: MeteorShower.Target, damage: number)
			applyDamage.process({
				sourcePlayer = nil,
				targetHumanoid = target.humanoid,
				baseDamage = damage,
				damageType = DamageTypes.DamageType.Explosion,
				timestamp = os.clock(),
				cause = C.CAUSE,
			})
		end,
	})
	log:info(string.format("[%s] meteors", arenaId))
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local SuddenDeathService = {}

function SuddenDeathService.enable()
	if #connections > 0 then
		return
	end
	table.insert(connections, suddenDeathStartedEvent.Event:Connect(start))
	table.insert(connections, bossDefeatedEvent.Event:Connect(stop))
	table.insert(connections, roundStartedEvent.Event:Connect(function(_roster: any, arenaId: any)
		stop(arenaId)
	end))
	table.insert(connections, roundEndedEvent.Event:Connect(function(_winnerId: any, _winnerName: any, arenaId: any)
		stop(arenaId)
	end))
	-- An instanced arena closed mid-round fires no RoundEnded.
	unsubscribeClosing = ArenaLifecycle.onClosing(stop)
	table.insert(connections, RunService.Heartbeat:Connect(function()
		local now = workspace:GetServerTimeNow()
		for _, shower in showers do
			shower:step(now)
		end
	end))
end

-- Reversible, but a sudden death under way loses its meteors.
function SuddenDeathService.disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if unsubscribeClosing then
		unsubscribeClosing()
		unsubscribeClosing = nil
	end
	for arenaId in table.clone(showers) do
		stop(arenaId)
	end
end

SuddenDeathService.enable()
game:BindToClose(SuddenDeathService.disable)

log:info("ready")
