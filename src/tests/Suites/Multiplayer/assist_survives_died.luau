--!strict

----------------------------------------------------------------------
-- assist_survives_died — the assist is credited whichever signal comes first
----------------------------------------------------------------------
-- A lethal hit raises the victim's `Died` and Health's `PlayerEliminated`, both
-- deferred. The assist history must outlive `Died`, or the kill finds nothing.
--
-- Two sources hurt a stand-in victim through the real `applyDamage.process`:
-- the harness player (not lethal), then a killer with no Player (lethal).
--   1. the kill is recorded from `PlayerEliminated`, as GameModeService does,
--      in whatever order the engine delivers;
--   2. the kill is recorded only once `Died` has been delivered, which is the
--      order that used to lose the assist.
-- Each must credit the player with exactly one assist and no kill. The pass
-- message names the order seen in 1.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local DamageTypes = require(ReplicatedStorage.Shared.Health.DamageTypes)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local ScoreTracker = require(ServerScriptService.Server.GameMode.Scripts.GameModeService.ScoreTracker)
local applyDamage = require(ServerScriptService.Server.Health.Scripts.HealthService.applyDamage)

local playerEliminatedEvent = ServerScriptService.Server.Health.Events.PlayerEliminated :: BindableEvent

local TEST_LABEL = "AssistTest"
local TEST_CAUSE = "assist_survives_died"
local ASSIST_HIT = 10
-- BindableEvent delivery under deferred signal behaviour.
local SIGNAL_SETTLE_SEC = 0.1
local DEATH_TIMEOUT_SEC = 3
-- Well clear of the arenas.
local RIG_POSITION = Vector3.new(0, 600, 0)
local KILLER_USER_ID = -2000001
local VICTIM_USER_ID = -2000002

type Outcome = { assists: number, kills: number, killerKills: number, credited: number, first: string }

type Ctx = {
	player: Player?,
	assistMade: { Instance },
	assistConnections: { RBXScriptConnection },
	assistProblem: string?,
	assistNatural: Outcome?,
	assistAfterDied: Outcome?,
}

local function makeRig(ctx: Ctx): (Model, Humanoid)
	local rig = Instance.new("Model")
	rig.Name = "AssistTestRig"
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.CanCollide = false
	root.Position = RIG_POSITION
	root.Parent = rig
	local humanoid = Instance.new("Humanoid")
	humanoid.RequiresNeck = false
	humanoid.Parent = rig
	rig.Parent = workspace
	table.insert(ctx.assistMade, rig)
	return rig, humanoid
end

local function hit(source: Player?, humanoid: Humanoid, amount: number)
	applyDamage.process({
		sourcePlayer = source,
		targetHumanoid = humanoid,
		baseDamage = amount,
		damageType = DamageTypes.DamageType.Spell,
		hitZone = DamageTypes.HitZone.Torso,
		timestamp = os.clock(),
		cause = TEST_CAUSE,
	})
end

-- One kill with an assist. `waitForDied` holds the recording back until the
-- victim's `Died` has been delivered.
local function killWithAssist(ctx: Ctx, player: Player, waitForDied: boolean): (Outcome?, string?)
	local rig, humanoid = makeRig(ctx)
	-- Stand-ins for a session's combatants: the members ScoreTracker reads.
	local killer: any = { UserId = KILLER_USER_ID, Name = "AssistTestKiller" }
	local victim: any = { UserId = VICTIM_USER_ID, Name = "AssistTestVictim", Character = rig }
	local tracker = ScoreTracker.new({ player }, TEST_LABEL, false)
	tracker:addPlayer(killer)
	tracker:addPlayer(victim)

	local first: string? = nil
	local died, eliminated = false, false
	local credited: { Player }? = nil
	table.insert(ctx.assistConnections, humanoid.Died:Connect(function()
		died = true
		first = first or "Died"
	end))
	table.insert(ctx.assistConnections, playerEliminatedEvent.Event:Connect(function(_source: Player?, target: Humanoid)
		if target ~= humanoid then
			return
		end
		eliminated = true
		first = first or "PlayerEliminated"
		if not waitForDied then
			credited = tracker:recordKill(killer, victim, TEST_CAUSE)
		end
	end))

	hit(player, humanoid, ASSIST_HIT)
	-- The history (and its own Died listener) starts when this is delivered.
	task.wait(SIGNAL_SETTLE_SEC)
	hit(nil, humanoid, HealthConstants.INSTANT_KILL_DAMAGE)

	local deadline = os.clock() + DEATH_TIMEOUT_SEC
	while not (died and eliminated) and os.clock() < deadline do
		task.wait()
	end
	if not died or not eliminated then
		tracker:destroy()
		return nil, string.format("the lethal hit raised Died=%s, PlayerEliminated=%s", tostring(died), tostring(eliminated))
	end
	if waitForDied then
		credited = tracker:recordKill(killer, victim, TEST_CAUSE)
	end

	local score = tracker:getScore(player)
	local killerScore = tracker:getScore(killer)
	local outcome: Outcome = {
		assists = if score then score.assists else -1,
		kills = if score then score.kills else -1,
		killerKills = if killerScore then killerScore.kills else -1,
		credited = if credited then #credited else -1,
		first = first or "?",
	}
	tracker:destroy()
	return outcome, nil
end

local function problemWith(label: string, outcome: Outcome?): string?
	if not outcome then
		return label .. ": no outcome"
	end
	if outcome.assists ~= 1 or outcome.credited ~= 1 or outcome.kills ~= 0 or outcome.killerKills ~= 1 then
		return string.format("%s (%s first): %d assist(s), %d credited, %d kill(s), killer %d kill(s); expected 1, 1, 0, 1",
			label, outcome.first, outcome.assists, outcome.credited, outcome.kills, outcome.killerKills)
	end
	return nil
end

return {
	name = "assist_survives_died",

	setup = function(ctx: Ctx)
		ctx.assistMade = {}
		ctx.assistConnections = {}
	end,

	run = function(ctx: Ctx)
		local player = ctx.player
		if not player then
			ctx.assistProblem = "no player on the server"
			return
		end
		ctx.assistNatural, ctx.assistProblem = killWithAssist(ctx, player, false)
		if ctx.assistProblem then
			return
		end
		ctx.assistAfterDied, ctx.assistProblem = killWithAssist(ctx, player, true)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		local problem = ctx.assistProblem
			or problemWith("recorded from PlayerEliminated", ctx.assistNatural)
			or problemWith("recorded after Died", ctx.assistAfterDied)
		if problem then
			return false, problem
		end
		local natural = ctx.assistNatural :: Outcome
		return true, natural.first .. " was delivered first"
	end,

	teardown = function(ctx: Ctx)
		for _, connection in ctx.assistConnections do
			connection:Disconnect()
		end
		for _, instance in ctx.assistMade do
			instance:Destroy()
		end
	end,
}
