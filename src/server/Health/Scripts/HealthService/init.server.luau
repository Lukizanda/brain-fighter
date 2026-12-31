--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local DamageTypes = require(ReplicatedStorage.Shared.Health.DamageTypes)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Protection = require(ReplicatedStorage.Shared.Health.Protection)
local SkillEffects = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local applyDamage = require(script.applyDamage)

local log = Logger.new("HealthService")

local healthRemotes = ReplicatedStorage.Shared.Health.Remotes
local damageFeedbackRemote = healthRemotes.DamageFeedback :: RemoteEvent
local damageConfirmRemote = healthRemotes.DamageConfirm :: RemoteEvent

local healthEvents = ServerScriptService.Server.Health.Events
local playerDamagedEvent = healthEvents.PlayerDamaged :: BindableEvent
local playerEliminatedEvent = healthEvents.PlayerEliminated :: BindableEvent

-- "May other players damage this one?" — answered from the victim's
-- session by SessionRegistry, so a duellist and a lobby player on the same
-- server get different answers. A player with no session yet gets false.
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

-- A round going Active in some arena, with its roster (Phase 6 stage 6).
local roundStartedEvent = ServerScriptService.Server.GameMode.Events.RoundStarted :: BindableEvent

-- A player was placed in an arena, fired by SessionRegistry
-- with `(player, arenaId)`.
local playerEnteredEvent = ReplicatedStorage.Shared.Arena.ArenaEvents.PlayerEntered :: BindableEvent

local connections: { RBXScriptConnection } = {}
-- Each player's CharacterAdded listener.
local characterConnections: { [Player]: RBXScriptConnection } = {}
-- Characters and rigs that were in the game when the service was disabled.
-- enable() leaves these alone, so a pause does not refill anyone's health.
local presentAtDisable: { [Instance]: true } = {}
local enabled = false
local destroyed = false

-- Every roster member goes Active at full health. A duellist arriving
-- from a previous round at 30 HP would otherwise fight at a disadvantage
-- nobody chose, and a boss party deserves the same start. Through
-- `applyDamage.heal`, so `Humanoid.Health` keeps its one writer. A dead
-- member is skipped: the respawn owner (GameModeService) is about to hand
-- them a fresh character anyway.
local function healToFull(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or humanoid.Health >= humanoid.MaxHealth then
		return false
	end
	local result = applyDamage.heal({
		sourcePlayer = nil,
		targetHumanoid = humanoid,
		amount = humanoid.MaxHealth,
		cause = DamageTypes.Cause.RoundStart,
	})
	return result ~= nil and result.healed > 0
end

local function healRosterOnRoundStart(roster: { Player }?, arenaId: any)
	if type(roster) ~= "table" then
		return
	end
	local healed = 0
	for _, player in roster do
		if healToFull(player) then
			healed += 1
		end
	end
	if healed > 0 then
		log:info(string.format("[%s] Round start — %d of %d roster members healed to full",
			tostring(arenaId), healed, #roster))
	end
end

-- Placed in an arena whose round has not begun: full health already, so the
-- bar does not show the last fight's damage through the countdown.
local function healBeforeRound(player: Player, arenaId: any)
	local session = SessionRegistry.forPlayer(player)
	if not session or session:isActive() or not SessionRegistry.runsRounds(session:getMode()) then
		return
	end
	if healToFull(player) then
		log:info(string.format("[%s] %s healed to full on arrival", tostring(arenaId), player.Name))
	end
end

-- A player was placed in an arena (SessionRegistry announces, it does not
-- know about health). While that arena's round is running they get a short
-- protection window: they have respawned, or joined, in the middle of a
-- fight. Before the round there is nothing to protect from. The window is a character attribute `applyDamage.process`
-- consults, so this writes no Humanoid.Health.
local function grantArrivalProtection(player: Player, arenaId: any)
	local character = player.Character
	if not character or not SessionRegistry.isRoundActiveFor(player) then
		return
	end
	Protection.grant(character, HealthConstants.ARRIVAL_PROTECTION_SEC)
	log:info(string.format("[%s] %s arrived — protected for %ds",
		tostring(arenaId), player.Name, HealthConstants.ARRIVAL_PROTECTION_SEC))
end

local function initializeCharacterHealth(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	humanoid.MaxHealth = HealthConstants.DEFAULT_MAX_HEALTH
	humanoid.Health = HealthConstants.DEFAULT_MAX_HEALTH
	log:info(string.format(" Initialized health for %s: %d/%d", character.Name, humanoid.Health, humanoid.MaxHealth))
end

local function watchPlayer(player: Player)
	if characterConnections[player] then
		return
	end
	local character = player.Character
	if character and not presentAtDisable[character] then
		initializeCharacterHealth(character)
	end
	characterConnections[player] = player.CharacterAdded:Connect(initializeCharacterHealth)
end

local function unwatchPlayer(player: Player)
	local connection = characterConnections[player]
	if connection then
		connection:Disconnect()
		characterConnections[player] = nil
	end
end

local function numberAttribute(instance: Instance, name: string): number?
	local value = instance:GetAttribute(name)
	return if type(value) == "number" then value else nil
end

local function findOrCreateHumanoid(model: Model): Humanoid
	local existing = model:FindFirstChildOfClass("Humanoid")
	if existing then
		return existing
	end
	local created = Instance.new("Humanoid")
	created.Parent = model
	return created
end

local function initializeDamageable(model: Instance)
	if not model:IsA("Model") then
		log:warn(string.format(" Damageable tag on non-Model: %s (%s)", model.Name, model.ClassName))
		return
	end

	local maxHealth = numberAttribute(model, HealthConstants.MAX_HEALTH_ATTRIBUTE)
		or HealthConstants.DEFAULT_MAX_HEALTH
	if model:GetAttribute(HealthConstants.RESPAWN_TIME_ATTRIBUTE) == nil then
		model:SetAttribute(HealthConstants.RESPAWN_TIME_ATTRIBUTE, HealthConstants.NPC_RESPAWN_TIME)
	end

	local humanoid = findOrCreateHumanoid(model)
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = maxHealth
	humanoid.Health = maxHealth

	log:info(string.format(" Damageable initialized: %s (%d/%d HP, respawn=%ds)",
		model.Name, humanoid.Health, humanoid.MaxHealth,
		numberAttribute(model, HealthConstants.RESPAWN_TIME_ATTRIBUTE) or 0))
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local HealthService = {}

-- Reversible: listeners off. The damage sink stays, so hits still land.
function HealthService.disable()
	if not enabled then
		return
	end
	enabled = false
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for _, connection in characterConnections do
		connection:Disconnect()
	end
	table.clear(characterConnections)

	for _, player in Players:GetPlayers() do
		if player.Character then
			presentAtDisable[player.Character] = true
		end
	end
	for _, instance in CollectionService:GetTagged(HealthConstants.DAMAGEABLE_TAG) do
		presentAtDisable[instance] = true
	end
end

function HealthService.enable()
	if enabled or destroyed then
		return
	end
	enabled = true

	-- Full health on every round start, for every mode.
	table.insert(connections, roundStartedEvent.Event:Connect(healRosterOnRoundStart))

	table.insert(connections, playerEnteredEvent.Event:Connect(healBeforeRound))

	-- Brief protection for a player who has just been placed in a live round.
	table.insert(connections, playerEnteredEvent.Event:Connect(grantArrivalProtection))

	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	table.insert(connections, Players.PlayerAdded:Connect(watchPlayer))
	table.insert(connections, Players.PlayerRemoving:Connect(unwatchPlayer))

	-- No respawn path here. Player respawn has exactly one owner,
	-- GameModeService — it is the only thing that knows which session (and
	-- so which pads and which respawn delay) a dead player belongs to. See
	-- `wiki/systems/Health.md` § Respawn.

	for _, instance in CollectionService:GetTagged(HealthConstants.DAMAGEABLE_TAG) do
		if not presentAtDisable[instance] then
			initializeDamageable(instance)
		end
	end
	table.insert(connections,
		CollectionService:GetInstanceAddedSignal(HealthConstants.DAMAGEABLE_TAG):Connect(initializeDamageable))

	table.clear(presentAtDisable)
end

function HealthService.destroy()
	HealthService.disable()
	destroyed = true
	table.clear(presentAtDisable)
	SkillEffects.setDamageSink(nil)
end

local function initialize()
	log:info(" Initializing...")

	applyDamage.initialize({
		damageFeedbackRemote = damageFeedbackRemote,
		damageConfirmRemote = damageConfirmRemote,
		playerDamagedEvent = playerDamagedEvent,
		playerEliminatedEvent = playerEliminatedEvent,
		allowsPvPFor = SessionRegistry.allowsPvPFor,
	})

	-- Every spell's damage and heal lands here. Injected downward rather
	-- than required upward from SkillEffects, so ReplicatedStorage never
	-- reaches into ServerScriptService and the client build has no sink.
	SkillEffects.setDamageSink(applyDamage)

	HealthService.enable()
	game:BindToClose(HealthService.destroy)

	log:info(" Initialized")
end

initialize()
