--!strict

----------------------------------------------------------------------
-- sudden_death_round — the round after its clock has run out
----------------------------------------------------------------------
-- RoundManager with PvEBoss's own rules, a clock of a second, and stand-ins for
-- players: bodies that are alive or not. Sudden death starts at zero, closed
-- and without respawns; whoever was down has one way back; the round ends once,
-- with the right result, however it ends: the boss falls, everyone falls, both
-- at once, the last one leaves. A win in the clock's last second is a win, and
-- a mode without sudden death stops at zero as it always did.
--
-- NOT covered: the respawn itself (sudden_death_no_respawn), and two real
-- clients.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local PvPBotDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPBotDuel)
local PvEBoss = require(ReplicatedStorage.Shared.GameMode.Modes.PvEBoss)
local PvPDuel = require(ReplicatedStorage.Shared.GameMode.Modes.PvPDuel)
local RoundManager = require(ServerScriptService.Server.GameMode.Scripts.GameModeService.RoundManager)

local bossDefeatedEvent = ReplicatedStorage.Shared.Boss.BossEvents.BossDefeated :: BindableEvent

local RoundOutcome = GameModeConstants.RoundOutcome

local CLOCK_SEC = 1
-- A tick is a second and a little.
local TICKS_SEC = 2.5
local RESPAWN_SEC = 1

return {
	name = "sudden_death_round",
	timeoutSec = 60,

	setup = function(ctx: any)
		ctx.problems = {}
		ctx.instances = {}
		ctx.sessions = {}
	end,

	run = function(ctx: any)
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end
		local function make(className: string, parent: Instance?): any
			local made = Instance.new(className :: any)
			made.Parent = parent
			table.insert(ctx.instances, made)
			return made
		end
		local function standIn(userId: number): any
			local body = make("Model", workspace)
			Instance.new("Humanoid").Parent = body
			return { UserId = userId, Name = "StandIn" .. userId, Character = body }
		end
		local function setAlive(player: any, isAlive: boolean)
			local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
			humanoid.Health = if isAlive then humanoid.MaxHealth else 0
		end
		local function waitFor(predicate: () -> boolean, seconds: number): boolean
			local deadline = os.clock() + seconds
			while not predicate() and os.clock() < deadline do
				task.wait()
			end
			return predicate()
		end

		-- A round of its own arena with its stand-ins in it, on its way.
		local function newRound(name: string, players: { any }, overrides: any): any
			local round: any = { outcomes = {}, starts = 0 }
			local ended, suddenDeath = make("BindableEvent"), make("BindableEvent")
			ended.Event:Connect(function(_winnerId: any, _winnerName: any, _arenaId: any, outcome: any)
				table.insert(round.outcomes, outcome or "none")
			end)
			suddenDeath.Event:Connect(function()
				round.starts += 1
			end)
			local mode: any = table.clone(PvEBoss)
			mode.getConfig = function()
				local config: any = PvEBoss.getConfig()
				config.timeLimit = CLOCK_SEC
				config.countdownSec = 0
				config.respawnTime = RESPAWN_SEC
				for key, value in overrides do
					config[key] = value
				end
				return config
			end
			round.arenaId = "SuddenDeath" .. name
			round.session = RoundManager.new({
				arenaId = round.arenaId,
				gameStateChangedRemote = make("RemoteEvent"),
				roundStartedEvent = make("BindableEvent"),
				roundEndedEvent = ended,
				suddenDeathStartedEvent = suddenDeath,
				modeDefinition = mode,
			})
			table.insert(ctx.sessions, round.session)
			for _, player in players do
				round.session:addPlayer(player)
			end
			round.session:start()
			return round
		end
		local function reaches(round: any, name: string): boolean
			local didStart = waitFor(function()
				return round.session:isSuddenDeath()
			end, TICKS_SEC)
			check(didStart, name .. ": no sudden death at zero")
			return didStart
		end
		local function endsAs(round: any, name: string, outcome: string)
			waitFor(function()
				return #round.outcomes > 0
			end, TICKS_SEC)
			-- Long enough for a second ending to show itself.
			task.wait(1)
			check(table.concat(round.outcomes, " ") == outcome,
				`{name}: ended as "{table.concat(round.outcomes, " ")}", expected {outcome} once`)
			round.session:destroy()
		end

		-- Closed, no respawns, no more time; then the boss falls: a win.
		local a, b = standIn(1), standIn(2)
		local win = newRound("Win", { a, b }, {})
		check(win.session:freeSeats() > 0 and win.session:allowsRespawn(a), "closed before the clock ran out")
		if reaches(win, "win") then
			check(win.starts == 1, `announced {win.starts} times`)
			check(win.session:isActive() and win.session:freeSeats() == 0, "still open to newcomers")
			check(not win.session:allowsRespawn(a), "a death in sudden death still respawns")
			check(win.session:extendTime(60, 330) == 0 and win.session:getTimeRemaining() == 0, "time was added")
			check(win.session:standingCount() == 2, "not everybody is standing")
			setAlive(a, false)
			check(win.session:standingCount() == 1, "somebody who is out is counted")
			task.wait(TICKS_SEC)
			check(win.session:isActive() and #win.outcomes == 0, "one of two out ended it")
			bossDefeatedEvent:Fire(win.arenaId)
		end
		endsAs(win, "win", RoundOutcome.BossDefeated)

		-- Everyone out: the loss.
		local c = standIn(3)
		local loss = newRound("Loss", { c }, {})
		if reaches(loss, "loss") then
			setAlive(c, false)
		end
		endsAs(loss, "loss", RoundOutcome.BossSurvived)

		-- The boss and the last player in one moment, whichever is heard first.
		for _, isBossFirst in { true, false } do
			local d = standIn(4)
			local both = newRound("Both" .. tostring(isBossFirst), { d }, {})
			if reaches(both, "both") then
				if isBossFirst then
					bossDefeatedEvent:Fire(both.arenaId)
					setAlive(d, false)
				else
					setAlive(d, false)
					task.delay(GameModeConstants.LAST_STAND_SETTLE_SEC / 2, function()
						bossDefeatedEvent:Fire(both.arenaId)
					end)
				end
			end
			endsAs(both, "both at once", RoundOutcome.BossDefeated)
		end

		-- The last one standing leaves: with a friend who is out, and alone.
		local e, f = standIn(5), standIn(6)
		local left = newRound("Left", { e, f }, {})
		if reaches(left, "left") then
			setAlive(e, false)
			left.session:removePlayer(f)
		end
		endsAs(left, "the last one standing left", RoundOutcome.BossSurvived)
		local g = standIn(7)
		local empty = newRound("Empty", { g }, {})
		if reaches(empty, "empty") then
			empty.session:removePlayer(g)
		end
		endsAs(empty, "everyone left", RoundOutcome.Abandoned)

		-- Down as it starts: still counted, and back once.
		local h = standIn(8)
		setAlive(h, false)
		local back = newRound("Back", { h }, {})
		if reaches(back, "back") then
			check(back.session:allowsRespawn(h) and back.session:standingCount() == 1, "no last way back")
			task.wait(TICKS_SEC)
			check(back.session:isActive(), "ended before they were back")
			setAlive(h, true)
			back.session:onPlaced(h)
			check(not back.session:allowsRespawn(h), "a second way back")
			setAlive(h, false)
		end
		endsAs(back, "back once", RoundOutcome.BossSurvived)

		-- Beaten in the clock's last second: no sudden death.
		local i = standIn(9)
		local photo = newRound("Photo", { i }, {})
		waitFor(function()
			return photo.session:isActive()
		end, TICKS_SEC)
		bossDefeatedEvent:Fire(photo.arenaId)
		endsAs(photo, "in the last second", RoundOutcome.BossDefeated)
		check(photo.starts == 0, "sudden death with the boss already down")

		-- Without it, a round stops at zero. The duels are without it.
		local j = standIn(10)
		local plain = newRound("Plain", { j }, { suddenDeath = false })
		endsAs(plain, "a mode without it", RoundOutcome.BossSurvived)
		check(plain.starts == 0, "sudden death in a mode without it")
		check((PvEBoss.getConfig() :: any).suddenDeath == true, "the boss fight is without it")
		for name, mode in { PvPDuel = PvPDuel, PvPBotDuel = PvPBotDuel } :: { [string]: any } do
			check(not mode.getConfig().suddenDeath and mode.getConfig().timeLimit ~= nil, name .. " has changed")
		end
	end,

	verify = function(ctx: any): (boolean, string?)
		return #ctx.problems == 0, table.concat(ctx.problems, "; ")
	end,

	teardown = function(ctx: any)
		for _, session in ctx.sessions do
			session:destroy()
		end
		for _, made in ctx.instances do
			made:Destroy()
		end
	end,
}
