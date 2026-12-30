--!strict

----------------------------------------------------------------------
-- EconomyService
----------------------------------------------------------------------
-- Owns the ReportMemorize remote and the EnergyLedger's lifecycle.
--
-- The credit and debit hooks live in the two handlers that already own
-- their remotes (BlockShootService, SpellCastService) rather than here,
-- because both need to run on the exact branch that accepted the fire —
-- a credit for a consume the server refused would put the ledger out of
-- step with the client's buffer.
--
-- See wiki/systems/SpellCastService.md § Validated memorize.
----------------------------------------------------------------------

local Players             = game:GetService("Players")
local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local RunService          = game:GetService("RunService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local Colors = require(ReplicatedStorage.Shared.Core.Colors)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)

local EconomyConstants = require(script.Parent.EconomyConstants)
local EnergyLedger     = require(script.Parent.EnergyLedger)
local RateLimiter      = require(script.Parent.Parent.Utility.RateLimiter)
local RejectionLog     = require(script.Parent.Parent.Utility.RejectionLog)

local log = Logger.new("EconomyService")

local reportRemote = ReplicatedStorage.Shared.MemorizeAction.Remotes.ReportMemorize :: RemoteEvent
local devGrantRemote = ReplicatedStorage.Shared.Economy.Remotes.DevGrantEnergy :: RemoteEvent
local devCreditRemote = ReplicatedStorage.Shared.Economy.Remotes.DevCreditLetter :: RemoteEvent

-- Server-side round signal. A sibling folder under Server, so it is in
-- the tree by the time this Script runs, same as the Utility require.
local roundStartedEvent = script.Parent.Parent.GameMode.Events.RoundStarted :: BindableEvent

-- Domain signals for listeners that must not be in the accept path
-- (AnalyticsReporter): a word the ledger credited, and a fizzle.
local wordMemorizedEvent = script.Parent.Events.WordMemorized :: BindableEvent
local memorizeFizzledEvent = script.Parent.Events.MemorizeFizzled :: BindableEvent

-- Separate from WordMemorized on purpose: its listeners (AnalyticsReporter's
-- first_memorize funnel step and word_memorized event, PlaytestRecorder's
-- memorize count) mean "the player spelled and memorized this", which a
-- bomb defuse is not. Fired as (player, word, energyByColor, source).
local wordGrantedEvent = script.Parent.Events.WordGranted :: BindableEvent
-- server -> client: FireClient(player, energyByColor: { [color]: number }, word: string)
local wordGrantedRemote = ReplicatedStorage.Shared.Economy.Remotes.WordGranted :: RemoteEvent
-- Fired by the Boss system's BossBombs (read only from here).
local bombDefusedEvent = script.Parent.Parent.Boss.Events.BombDefused :: BindableEvent

-- server -> client: empty your reservoirs and word buffer (arena change).
local energyClearedRemote = ReplicatedStorage.Shared.Economy.Remotes.EnergyCleared :: RemoteEvent

local reportLimiter = RateLimiter.new(
	EconomyConstants.REPORT_BURST_CAPACITY,
	EconomyConstants.REPORT_REFILL_PER_SEC
)

local rejectionLog = RejectionLog.new()

local connections: { RBXScriptConnection } = {}

-- Shadow-mode findings are the entire product of this phase, so they log
-- as warnings even though nothing is refused — a line nobody reads is
-- the same as not having shipped the mode.
local function noteFailure(player: Player, reason: string)
	if not rejectionLog:allows(player.UserId, reason) then
		return
	end
	local verb = if EconomyConstants.ENFORCE then "rejected" else "would reject"
	log:warn(string.format("%s memorize from %s — %s", verb, player.Name, reason))
end

local function onReportMemorize(player: Player, tiles: any)
	if not reportLimiter:consume(player) then
		noteFailure(player, "rate limit")
		return
	end

	local verdict = EnergyLedger.reportMemorize(player.UserId, tiles, not EconomyConstants.ENFORCE)
	if verdict.fizzle then
		-- The player spelled nothing. Their letters are gone on both
		-- sides and nothing was earned; that is the game working.
		memorizeFizzledEvent:Fire(player)
		return
	end
	if not verdict.ok then
		noteFailure(player, verdict.reason or "unknown")
		return
	end

	log:info(string.format("%s memorized %s", player.Name, verdict.word or "?"))
	wordMemorizedEvent:Fire(player, verdict.word or "", verdict.energyByColor)
end

----------------------------------------------------------------------
-- Word grant: the scramble bomb's defuse
----------------------------------------------------------------------
-- BombDefused carries the solving boss type's `bombEnergyScale`, the share of
-- the word's energy credited. An event without one credits nothing.
-- ORDER IS THE SAFETY PROPERTY. The ledger ceiling is raised first, in this
-- same synchronous handler, and only then is the client told. The client
-- cannot spend energy it has not been told about, so by the time a cast
-- that needs the grant reaches SpellCastService the server ceiling already
-- holds it, and checkCast accepts under ENFORCE. Reversed (tell, then
-- credit) a fast cast could arrive between the two and be refused.
-- Both sides apply the SAME numbers (the server's, sent over the wire),
-- each clamped at EnergyReservoirs.CAP_PER_COLOR, so energy lost to the cap
-- is lost identically. Residual race: a cast that leaves the client before
-- the grant arrives is debited on the server before the credit but on the
-- client possibly after it; near the cap that can leave the server up to
-- the clipped amount richer or poorer than the client (see the report).
local function onBombDefused(player: Player?, word: string, color: string, _arenaId: string, _letterCount: number, scale: number?)
	if not player or not player.Parent then
		return
	end

	if type(scale) ~= "number" then
		log:warn(string.format("bomb grant for %s refused — BombDefused carried no energy scale", player.Name))
		return
	end
	local verdict = EnergyLedger.creditWordGrant(player.UserId, word, color, scale)
	if not verdict.ok or not verdict.energyByColor then
		log:warn(string.format("bomb grant for %s refused — %s", player.Name, verdict.reason or "unknown"))
		return
	end

	local granted: { string } = {}
	local ceiling = EnergyLedger.snapshot(player.UserId).ceiling
	for grantColor, amount in verdict.energyByColor do
		table.insert(granted, string.format("%s +%d, ceiling now %d", grantColor, amount, ceiling[grantColor] or 0))
	end
	log:info(string.format("%s defused a bomb — granted share of %s (%s)", player.Name, verdict.word or "?", table.concat(granted, "; ")))
	wordGrantedRemote:FireClient(player, verdict.energyByColor, verdict.word)
	wordGrantedEvent:Fire(player, verdict.word, verdict.energyByColor, EconomyConstants.GRANT_SOURCE_BOMB)
end

-- The ledger's ceiling has to zero where the client's reservoirs zero,
-- and the client zeroes them on the transition into Active
-- (client/EnergyRoundReset). Without this the server accumulates across
-- rounds and lobby banking while the client does not, ending up
-- permanently richer than the thing it is pricing — an affordability
-- check that can never refuse anything. Held letters stay on both sides:
-- they were popped in this arena, since arriving cleared the rest.
--
-- The roster comes in on the event rather than being looked up here,
-- because a round belongs to one arena session and not to the server.
-- Until SessionRegistry exists (chunk 8) a missing payload means an
-- older caller, and every player on the server is the honest guess.
local function onRoundStarted(roster: { Player }?)
	local members = roster or Players:GetPlayers()

	local userIds: { number } = {}
	for _, player in members do
		table.insert(userIds, player.UserId)
	end

	local cleared = EnergyLedger.resetRound(userIds)
	log:info(string.format(
		"round start — reset %d of %d roster accounts%s",
		cleared, #userIds,
		if roster then "" else " (no roster on the event, fell back to all players)"
	))
end

----------------------------------------------------------------------
-- Changing arena
----------------------------------------------------------------------
-- Every arena starts from nothing: mana and letters picked up in the hub do
-- not go into a fight, and a fight's do not come home. Both sides are
-- emptied here together, so the client never shows a letter the ledger has
-- dropped (a word spelled from one would be refused).
local function onArenaChanged(player: Player)
	EnergyLedger.forget(player.UserId)
	energyClearedRemote:FireClient(player)
	log:info(string.format("%s changed arena to %s — energy and letters cleared",
		player.Name, tostring(player:GetAttribute(Arena.ID_ATTRIBUTE))))
end

local arenaConnections: { [Player]: RBXScriptConnection } = {}

local function watchArena(player: Player)
	arenaConnections[player] = player:GetAttributeChangedSignal(Arena.ID_ATTRIBUTE):Connect(function()
		onArenaChanged(player)
	end)
end

----------------------------------------------------------------------
-- Dev mana cheat
----------------------------------------------------------------------
-- DevDebug's 1-4 keys fill the client's reservoirs. Under ENFORCE those
-- casts then die at `checkCast`, because the ledger never saw the
-- letters — the cheat conjures energy and the ledger only credits
-- energy that was spelled for. The server half of the same cheat lives
-- here so the two agree.
--
-- The wire carries a **tier**, not an amount: the client cannot name a
-- number, so the worst a forged fire can ask for is the T4 fill the
-- keyboard already gives.
--
-- Studio only, and that is the real guard rather than the config flag it
-- could have been — a granted-energy remote that ships live is a hole
-- whatever a constant says. `RunService:IsStudio()` is false on a
-- Roblox server, so the handler cannot fire there even if the client
-- half survives to production.
local DEV_CHEAT_ALLOWED = RunService:IsStudio()

local function onDevGrant(player: Player, tier: any)
	if not DEV_CHEAT_ALLOWED then
		log:warn(string.format("dev mana grant from %s refused — not a Studio session", player.Name))
		return
	end

	local costs = SpellRegistry.TIER_COSTS
	if typeof(tier) ~= "number" or tier ~= math.floor(tier) or tier < 1 or tier > #costs then
		log:warn(string.format("dev mana grant from %s ignored — want an integer tier 1-%d, got %s",
			player.Name, #costs, tostring(tier)))
		return
	end

	local amount = costs[tier]
	for _, color in Colors.SPELL_COLORS do
		EnergyLedger.devSetCeiling(player.UserId, color, amount)
	end

	log:info(string.format("dev mana grant — %s ledger set to T%d (%d per colour)",
		player.Name, tier, amount))
end

-- DevDebug's `[` key conjures a letter into the buffer without popping a
-- block, so the ledger never saw it arrive and the `]` memorize that
-- follows fails coverage ("claimed 2 x A/blue, holds 0"). Under ENFORCE
-- that is not just a noisy log: the memorize credits the client's
-- reservoirs and nothing on the server, so the dev word earns energy
-- that no cast can spend.
--
-- Crediting the held set is the honest repair, and a better one than the
-- tier grant above: the `]` that follows goes through the real
-- ReportMemorize path, the real coverage check and the real
-- EnergyEconomy split, so the dev word earns exactly what a spelled word
-- earns. The cheat is in where the letter came from, not in what it is
-- worth.
--
-- Same Studio-only guard, for the same reason.
local function onDevCredit(player: Player, letter: any, color: any)
	if not DEV_CHEAT_ALLOWED then
		log:warn(string.format("dev letter credit from %s refused — not a Studio session", player.Name))
		return
	end

	if typeof(letter) ~= "string" or typeof(color) ~= "string" then
		log:warn(string.format("dev letter credit from %s ignored — want (letter, color) strings", player.Name))
		return
	end

	-- creditBlock normalizes and refuses anything that could not have
	-- come from a real block, so a malformed pair costs a warn and not a
	-- corrupt held set.
	EnergyLedger.creditBlock(player.UserId, letter, color)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local function forgetPlayer(player: Player)
	EnergyLedger.forget(player.UserId)
	reportLimiter:forget(player)
	rejectionLog:forget(player.UserId)
	local connection = arenaConnections[player]
	if connection then
		connection:Disconnect()
		arenaConnections[player] = nil
	end
end

local EconomyService = {}
local destroyed = false

function EconomyService.enable()
	if destroyed or #connections > 0 then
		return
	end
	-- Who left while this was disabled.
	for player in table.clone(arenaConnections) do
		if not player.Parent then
			forgetPlayer(player)
		end
	end

	table.insert(connections, reportRemote.OnServerEvent:Connect(onReportMemorize))
	table.insert(connections, bombDefusedEvent.Event:Connect(onBombDefused))
	table.insert(connections, roundStartedEvent.Event:Connect(onRoundStarted))
	table.insert(connections, devGrantRemote.OnServerEvent:Connect(onDevGrant))
	table.insert(connections, devCreditRemote.OnServerEvent:Connect(onDevCredit))
	table.insert(connections, Players.PlayerAdded:Connect(watchArena))
	table.insert(connections, Players.PlayerRemoving:Connect(forgetPlayer))
	for _, player in Players:GetPlayers() do
		watchArena(player)
	end
end

-- Reversible: nothing is credited, granted or reset, and the ledger keeps what
-- it holds. `arenaConnections` keeps its players so `enable` can tell who left.
function EconomyService.disable()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for _, connection in arenaConnections do
		connection:Disconnect()
	end
end

function EconomyService.destroy()
	EconomyService.disable()
	destroyed = true
	for player in table.clone(arenaConnections) do
		forgetPlayer(player)
	end
end

EconomyService.enable()
game:BindToClose(EconomyService.destroy)

log:info(string.format(
	"ready — validated memorize active (%s), dev mana grant %s",
	if EconomyConstants.ENFORCE then "ENFORCING" else "shadow mode, refusing nothing",
	if DEV_CHEAT_ALLOWED then "enabled (Studio)" else "refused (live server)"
))
