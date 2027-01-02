--!strict

----------------------------------------------------------------------
-- BossFights
----------------------------------------------------------------------
-- The live fights, one per arena, and the game events that feed them.
-- BossService starts and stops a fight; anything else may only ask `get`
-- for a fight's scale, fighters and length, and what each player did in it.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local BossScaleConstants = require(ReplicatedStorage.Shared.Boss.BossScaleConstants)
local DamageTypes = require(ReplicatedStorage.Shared.Health.DamageTypes)
local BossScaleRules = require(script.Parent.BossScaleRules)
local BossScaling = require(script.Parent.BossScaling)
local FightTally = require(script.Parent.FightTally)

local log = Logger.new("BossFights")

local HUMANOID_WAIT_SEC = 10
-- Places in a player's list of body connections.
local SPAWN_SLOT = 1
local DIED_SLOT = 2

local server = ServerScriptService.Server
local blockConsumedEvent = server.BlockShoot.Events.BlockConsumed :: BindableEvent
local playerDamagedEvent = server.Health.Events.PlayerDamaged :: BindableEvent
local spellCastEvent = server.SpellCast.Events.SpellCast :: BindableEvent
local wordMemorizedEvent = server.Economy.Events.WordMemorized :: BindableEvent
-- Server-side fact for analytics: (player, secondsAdded, fighters, reason, healthBand)
local bossScaledEvent = server.Boss.Events.BossScaled :: BindableEvent

type Fight = {
	scaling: BossScaling.BossScaling,
	tally: FightTally.FightTally,
	humanoid: Humanoid,
	-- os.clock when the boss began to act, and when it died.
	actedAt: number?,
	diedAt: number?,
}

export type View = BossScaling.Snapshot & {
	-- Exactly one player ever became a fighter, late joiners included. Not the
	-- same as a scale of 1, which a late joiner does not raise.
	isSolo: boolean,
	-- From the boss starting to act to its death. Nil while it lives, and for a
	-- boss killed before it acted.
	lengthSec: number?,
	-- What a player did in this fight, fighter or not. Final once the boss is
	-- dead and BossDefeated has fired.
	deedsOf: (userId: number) -> FightTally.Deeds,
}

local fights: { [string]: Fight } = {}
local connections: { RBXScriptConnection } = {}
-- Each player's CharacterAdded, and their living body's Died.
local bodyConnections: { [Player]: { RBXScriptConnection } } = {}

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
	fights[arenaId] = { scaling = scaling, tally = FightTally.new(), humanoid = humanoid }
	scaling:start(SessionRegistry.rosterOf(arenaId) or {})
end

-- The boss has begun to act: its head start, if it had one, is over.
function BossFights.markActing(arenaId: string)
	local fight = fights[arenaId]
	if fight and not fight.actedAt then
		fight.actedAt = os.clock()
	end
end

-- The boss died. Call before BossDefeated, whose listeners read the result.
function BossFights.markDead(arenaId: string)
	local fight = fights[arenaId]
	if fight and not fight.diedAt then
		fight.diedAt = os.clock()
		fight.tally:close()
	end
end

-- The round is over. A dead boss's fight stays readable until then.
function BossFights.stop(arenaId: string)
	fights[arenaId] = nil
end

-- The arena's fight as it stands, or nil when it has none.
function BossFights.get(arenaId: string): View?
	local fight = fights[arenaId]
	if not fight then
		return nil
	end
	local snapshot = fight.scaling:snapshot()
	local actedAt, diedAt = fight.actedAt, fight.diedAt
	return {
		fighters = snapshot.fighters,
		activeCount = snapshot.activeCount,
		list = snapshot.list,
		isSolo = #snapshot.list == 1,
		lengthSec = if actedAt and diedAt then diedAt - actedAt else nil,
		deedsOf = function(userId: number): FightTally.Deeds
			return fight.tally:of(userId)
		end,
	}
end

local function fightOf(player: Player): Fight?
	local session = SessionRegistry.forPlayer(player)
	return if session then fights[session:getArenaId()] else nil
end

local function onBlockConsumed(player: Player)
	local fight = fightOf(player)
	if fight then
		fight.scaling:recordFighterAction(player)
	end
end

local function onPlayerDamaged(sourcePlayer: Player?, targetHumanoid: Humanoid, result: DamageTypes.DamageResult?)
	if not sourcePlayer then
		return
	end
	local fight = fightOf(sourcePlayer)
	if fight and fight.humanoid == targetHumanoid then
		fight.scaling:recordFighterAction(sourcePlayer)
		if result then
			fight.tally:addDamage(sourcePlayer.UserId, result.finalDamage)
		end
	end
end

local function onActivity(player: Player)
	local fight = fightOf(player)
	if fight then
		fight.scaling:recordActivity(player)
	end
end

local function onWordMemorized(player: Player, word: string)
	onActivity(player)
	local fight = fightOf(player)
	if fight then
		fight.tally:addWord(player.UserId, word)
	end
end

local function onDied(player: Player)
	local fight = fightOf(player)
	if fight then
		fight.tally:addDeath(player.UserId)
	end
end

-- The body's own Died, not Health's PlayerEliminated: a player who resets their
-- character was eliminated by nobody, and that must not be a free way to heal.
local function watchBodies(player: Player)
	if bodyConnections[player] then
		return
	end
	local watched: { RBXScriptConnection } = {}
	bodyConnections[player] = watched
	local function watch(character: Model)
		local humanoid = character:WaitForChild("Humanoid", HUMANOID_WAIT_SEC)
		if humanoid and humanoid:IsA("Humanoid") and bodyConnections[player] == watched then
			if watched[DIED_SLOT] then
				watched[DIED_SLOT]:Disconnect()
			end
			watched[DIED_SLOT] = humanoid.Died:Once(function()
				onDied(player)
			end)
		end
	end
	watched[SPAWN_SLOT] = player.CharacterAdded:Connect(watch)
	if player.Character then
		task.spawn(watch, player.Character)
	end
end

local function unwatchBodies(player: Player)
	local watched = bodyConnections[player]
	if watched then
		bodyConnections[player] = nil
		for _, connection in watched do
			connection:Disconnect()
		end
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

function BossFights.enable()
	if #connections > 0 then
		return
	end
	table.insert(connections, blockConsumedEvent.Event:Connect(onBlockConsumed))
	table.insert(connections, playerDamagedEvent.Event:Connect(onPlayerDamaged))
	table.insert(connections, spellCastEvent.Event:Connect(onActivity))
	table.insert(connections, wordMemorizedEvent.Event:Connect(onWordMemorized))
	table.insert(connections, Players.PlayerAdded:Connect(watchBodies))
	table.insert(connections, Players.PlayerRemoving:Connect(unwatchBodies))
	for _, player in Players:GetPlayers() do
		watchBodies(player)
	end
end

-- Reversible: the fights stay readable but nobody new joins their scale and
-- nothing more is tallied.
function BossFights.disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for player in table.clone(bodyConnections) do
		unwatchBodies(player)
	end
end

function BossFights.destroy()
	BossFights.disable()
	table.clear(fights)
end

BossFights.enable()
game:BindToClose(BossFights.destroy)

return BossFights
