--!strict

----------------------------------------------------------------------
-- round_loop_survives_throws — a thrown callback does not end the rounds
----------------------------------------------------------------------
-- A real RoundManager, outside the registry, with an empty roster and a mode
-- that needs nobody:
--
--   round 1   every mode callback and onIntermissionEnd throw once; the round
--             still ends and round 2 starts, and each throw is logged
--   round 2   getConfig throws, which no callback guard covers: the loop is
--             restarted, RoundEnded is fired and round 3 starts
----------------------------------------------------------------------

local LogService = game:GetService("LogService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local RoundManager = require(ServerScriptService.Server.GameMode.Scripts.GameModeService.RoundManager)

local TEST_ARENA = "RoundThrowTest"
local ERROR_TEXT = "deliberate round fault"
local POLL_SEC = 0.1
-- The win check runs once a second and the first one throws.
local SECOND_ROUND_TIMEOUT_SEC = 6
local THIRD_ROUND_TIMEOUT_SEC = GameModeConstants.ROUND_LOOP_RESTART_DELAY_SEC + 4
-- For deferred events and log messages.
local SETTLE_SEC = 0.2

local LOGGED_CALLBACKS = { "onRoundStart", "checkWinCondition", "mode onRoundEnd", "onIntermissionEnd" }

type Ctx = {
	throwProblems: { string },
	throwLog: { string },
	throwConnections: { RBXScriptConnection },
	throwInstances: { Instance },
	throwSession: RoundManager.RoundManager?,
}

local function waitFor(timeoutSec: number, predicate: () -> boolean): boolean
	local deadline = os.clock() + timeoutSec
	while not predicate() and os.clock() < deadline do
		task.wait(POLL_SEC)
	end
	return predicate()
end

return {
	name = "round_loop_survives_throws",

	setup = function(ctx: Ctx)
		ctx.throwProblems = {}
		ctx.throwLog = {}
		ctx.throwInstances = {}
		ctx.throwConnections = {
			LogService.MessageOut:Connect(function(message: string)
				if string.find(message, TEST_ARENA, 1, true) then
					table.insert(ctx.throwLog, message)
				end
			end),
		}
	end,

	run = function(ctx: Ctx)
		local thrown: { [string]: true } = {}
		local function throwOnce(name: string)
			if not thrown[name] then
				thrown[name] = true
				error(ERROR_TEXT, 0)
			end
		end

		local starts = 0
		local roundsEnded = 0
		local breakConfig = false
		local mode = {
			name = TEST_ARENA,
			getConfig = function()
				if breakConfig then
					breakConfig = false
					error(ERROR_TEXT, 0)
				end
				return { scoreLimit = math.huge, minPlayers = 0, respawnTime = GameModeConstants.RESPAWN_TIME }
			end,
			onRoundStart = function()
				starts += 1
				throwOnce("onRoundStart")
			end,
			checkWinCondition = function()
				throwOnce("checkWinCondition")
				-- Only round 1 ends by itself.
				return starts == 1, nil, nil
			end,
			getRoundLeader = function()
				return nil, nil
			end,
			onRoundEnd = function()
				throwOnce("onRoundEnd")
			end,
		}

		local remote = Instance.new("RemoteEvent")
		local started = Instance.new("BindableEvent")
		local ended = Instance.new("BindableEvent")
		ctx.throwInstances = { remote, started, ended }
		table.insert(ctx.throwConnections, ended.Event:Connect(function()
			roundsEnded += 1
		end))

		local session = RoundManager.new({
			arenaId = TEST_ARENA,
			gameStateChangedRemote = remote,
			roundStartedEvent = started,
			roundEndedEvent = ended,
			modeDefinition = mode,
			onIntermissionEnd = function()
				throwOnce("onIntermissionEnd")
			end,
		})
		ctx.throwSession = session
		session:start()

		if not waitFor(SECOND_ROUND_TIMEOUT_SEC, function()
			return starts == 2
		end) then
			table.insert(ctx.throwProblems, string.format("no second round (state %s)", session:getState()))
			return
		end
		task.wait(SETTLE_SEC)
		for _, name in LOGGED_CALLBACKS do
			local found = false
			for _, message in ctx.throwLog do
				if string.find(message, name .. " failed: " .. ERROR_TEXT, 1, true) then
					found = true
				end
			end
			if not found then
				table.insert(ctx.throwProblems, name .. " threw and was not logged")
			end
		end

		breakConfig = true
		if not waitFor(THIRD_ROUND_TIMEOUT_SEC, function()
			return starts == 3
		end) then
			table.insert(ctx.throwProblems, string.format("no third round after the loop itself threw (state %s)",
				session:getState()))
			return
		end
		if roundsEnded ~= 2 then
			table.insert(ctx.throwProblems, string.format("RoundEnded fired %d times for 2 ended rounds", roundsEnded))
		end
	end,

	teardown = function(ctx: Ctx)
		if ctx.throwSession then
			ctx.throwSession:destroy()
		end
		for _, connection in ctx.throwConnections do
			connection:Disconnect()
		end
		for _, instance in ctx.throwInstances do
			instance:Destroy()
		end
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		if #ctx.throwProblems > 0 then
			return false, table.concat(ctx.throwProblems, "; ")
		end
		return true, nil
	end,
}
