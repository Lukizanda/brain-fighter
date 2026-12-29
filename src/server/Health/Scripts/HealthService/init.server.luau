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
local damageFeedbackRemote = healthRemotes.DamageFeedback
local damageConfirmRemote = healthRemotes.DamageConfirm

local healthEvents = ServerScriptService.Server.Health.Events
local playerDamagedEvent = healthEvents.PlayerDamaged
local playerEliminatedEvent = healthEvents.PlayerEliminated

-- "May other players damage this one?" — answered from the victim's
-- session by SessionRegistry, so a duellist and a lobby player on the same
-- server get different answers. A player with no session yet gets false.
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

-- A round going Active in some arena, with its roster (Phase 6 stage 6).
local roundStartedEvent = ServerScriptService.Server.GameMode.Events.RoundStarted :: BindableEvent

-- A player was placed in an arena, fired by SessionRegistry
-- with `(player, arenaId)`.
local playerEnteredEvent = ReplicatedStorage.Shared.Arena.ArenaEvents.PlayerEntered :: BindableEvent

-- Every roster member goes Active at full health. A duellist arriving
-- from a previous round at 30 HP would otherwise fight at a disadvantage
-- nobody chose, and a boss party deserves the same start. Through
-- `applyDamage.heal`, so `Humanoid.Health` keeps its one writer. A dead
-- member is skipped: the respawn owner (GameModeService) is about to hand
-- them a fresh character anyway.
local function healRosterOnRoundStart(roster: { Player }?, arenaId: any)
	if type(roster) ~= "table" then
		return
	end
	local healed = 0
	for _, player in roster do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 and humanoid.Health < humanoid.MaxHealth then
			local result = applyDamage.heal({
				sourcePlayer = nil,
				targetHumanoid = humanoid,
				amount = humanoid.MaxHealth,
				cause = DamageTypes.Cause.RoundStart,
			})
			if result and result.healed > 0 then
				healed += 1
			end
		end
	end
	if healed > 0 then
		log:info(string.format("[%s] Round start — %d of %d roster members healed to full",
			tostring(arenaId), healed, #roster))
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

local function onPlayerAdded(player: Player)
	if player.Character then
		initializeCharacterHealth(player.Character)
	end

	player.CharacterAdded:Connect(function(character)
		initializeCharacterHealth(character)
	end)
end

local function initializeDamageable(model: Instance)
	if not model:IsA("Model") then
		log:warn(string.format(" Damageable tag on non-Model: %s (%s)", model.Name, model.ClassName))
		return
	end

	local maxHealth = model:GetAttribute(HealthConstants.MAX_HEALTH_ATTRIBUTE) or HealthConstants.DEFAULT_MAX_HEALTH
	local respawnTime = model:GetAttribute(HealthConstants.RESPAWN_TIME_ATTRIBUTE)
	if respawnTime == nil then
		model:SetAttribute(HealthConstants.RESPAWN_TIME_ATTRIBUTE, HealthConstants.NPC_RESPAWN_TIME)
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		humanoid = Instance.new("Humanoid")
		humanoid.Parent = model
	end

	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = maxHealth
	humanoid.Health = maxHealth

	log:info(string.format(" Damageable initialized: %s (%d/%d HP, respawn=%ds)",
		model.Name, humanoid.Health, humanoid.MaxHealth,
		model:GetAttribute(HealthConstants.RESPAWN_TIME_ATTRIBUTE) or 0))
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

	-- Full health on every round start, for every mode.
	roundStartedEvent.Event:Connect(healRosterOnRoundStart)

	-- Brief protection for a player who has just been placed in a live round.
	playerEnteredEvent.Event:Connect(grantArrivalProtection)

	-- Initialize players
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)

	-- No respawn path here. Player respawn has exactly one owner,
	-- GameModeService — it is the only thing that knows which session (and
	-- so which pads and which respawn delay) a dead player belongs to. See
	-- `wiki/systems/Health.md` § Respawn.

	-- Initialize Damageable tagged objects
	for _, instance in CollectionService:GetTagged(HealthConstants.DAMAGEABLE_TAG) do
		initializeDamageable(instance)
	end
	CollectionService:GetInstanceAddedSignal(HealthConstants.DAMAGEABLE_TAG):Connect(initializeDamageable)

	log:info(" Initialized")
end

initialize()
