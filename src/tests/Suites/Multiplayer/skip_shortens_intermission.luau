--!strict

----------------------------------------------------------------------
-- skip_shortens_intermission — RoundManager.shortenIntermission
----------------------------------------------------------------------
-- A boss's death can be skipped just before the round loop has noticed it or
-- after. Either way the PostRound wait is cut to what was asked, never made
-- longer, and the next round has its full length again.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local RoundManager = require(ServerScriptService.Server.GameMode.Scripts.GameModeService.RoundManager)

local TEST_ARENA = "SkipIntermissionArena"
local OUTCOME = "SkipTest"
local FULL_SEC = 10
local SHORT_SEC = 3
local ROUNDS = 4
local TIMEOUT_SEC = 15

return {
	name = "skip_shortens_intermission",
	timeoutSec = 25,

	setup = function(ctx: any)
		ctx.instances = {}
		ctx.waits = {}
	end,

	run = function(ctx: any)
		local function make(className: string): any
			local made = Instance.new(className :: any)
			table.insert(ctx.instances, made)
			return made
		end
		local started, ended = make("BindableEvent"), make("BindableEvent")
		local session: any
		session = RoundManager.new({
			arenaId = TEST_ARENA,
			gameStateChangedRemote = make("RemoteEvent"),
			roundStartedEvent = started,
			roundEndedEvent = ended,
			modeDefinition = {
				name = TEST_ARENA,
				getConfig = function()
					return {
						scoreLimit = math.huge,
						minPlayers = 0,
						respawnTime = GameModeConstants.RESPAWN_TIME,
						intermissionSecByOutcome = { [OUTCOME] = FULL_SEC },
					}
				end,
				onRoundStart = function() end,
				checkWinCondition = function()
					-- Round 1: skipped before the round is over.
					if #ctx.waits == 0 then
						session:shortenIntermission(SHORT_SEC)
					end
					return true, nil, OUTCOME
				end,
				getRoundLeader = function()
					return nil, nil
				end,
				-- Runs in PostRound, before its wait.
				onRoundEnd = function()
					local round = #ctx.waits + 1
					if round == 3 then
						session:shortenIntermission(SHORT_SEC)
					elseif round == 4 then
						session:shortenIntermission(FULL_SEC * 2)
					end
					table.insert(ctx.waits, session._timeRemaining)
				end,
			},
		})
		ctx.session = session
		session:start()
		local deadline = os.clock() + TIMEOUT_SEC
		while #ctx.waits < ROUNDS and os.clock() < deadline do
			task.wait()
		end
	end,

	verify = function(ctx: any): (boolean, string?)
		local got = table.concat(ctx.waits, ", ")
		local want = table.concat({ SHORT_SEC, FULL_SEC, SHORT_SEC, FULL_SEC }, ", ")
		return string.sub(got, 1, #want) == want, string.format("waits were %s, expected %s", got, want)
	end,

	teardown = function(ctx: any)
		if ctx.session then
			ctx.session:destroy()
		end
		for _, made in ctx.instances do
			made:Destroy()
		end
	end,
}
