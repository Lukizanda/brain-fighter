--!strict

----------------------------------------------------------------------
-- round_cut_short_tells_mode — RoundManager.disable during an active round
----------------------------------------------------------------------
-- An arena closed mid-round never reaches the post-round state, so `disable`
-- itself gives the mode its `onRoundEnd`, once, with the arena's id. Without it
-- PvPDuel kept a kill limit for every duel closed that way.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameModeConstants = require(ReplicatedStorage.Shared.GameMode.GameModeConstants)
local RoundManager = require(ServerScriptService.Server.GameMode.Scripts.GameModeService.RoundManager)

local TEST_ARENA = "CutShortArena"
local ACTIVE_TIMEOUT_SEC = 5

type Ctx = {
	cutSession: RoundManager.RoundManager?,
	cutInstances: { Instance },
	cutEnds: { string },
	cutProblem: string?,
}

local function run(ctx: Ctx): string?
	local remote = Instance.new("RemoteEvent")
	local started = Instance.new("BindableEvent")
	local ended = Instance.new("BindableEvent")
	ctx.cutInstances = { remote, started, ended }

	local session = RoundManager.new({
		arenaId = TEST_ARENA,
		gameStateChangedRemote = remote,
		roundStartedEvent = started,
		roundEndedEvent = ended,
		modeDefinition = {
			name = TEST_ARENA,
			getConfig = function()
				return { scoreLimit = math.huge, minPlayers = 0, respawnTime = GameModeConstants.RESPAWN_TIME }
			end,
			onRoundStart = function() end,
			checkWinCondition = function()
				return false, nil, nil
			end,
			getRoundLeader = function()
				return nil, nil
			end,
			onRoundEnd = function(arenaId: string)
				table.insert(ctx.cutEnds, arenaId)
			end,
		},
	})
	ctx.cutSession = session
	session:start()

	local deadline = os.clock() + ACTIVE_TIMEOUT_SEC
	while not session:isActive() and os.clock() < deadline do
		task.wait()
	end
	if not session:isActive() then
		return "the round never became active"
	end

	session:disable()
	if #ctx.cutEnds ~= 1 or ctx.cutEnds[1] ~= TEST_ARENA then
		return string.format("onRoundEnd ran %d time(s) for a round cut short, expected 1", #ctx.cutEnds)
	end
	session:destroy()
	if #ctx.cutEnds ~= 1 then
		return "onRoundEnd ran again for a round already over"
	end
	return nil
end

return {
	name = "round_cut_short_tells_mode",

	setup = function(ctx: Ctx)
		ctx.cutInstances = {}
		ctx.cutEnds = {}
	end,

	run = function(ctx: Ctx)
		ctx.cutProblem = run(ctx)
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		return ctx.cutProblem == nil, ctx.cutProblem
	end,

	teardown = function(ctx: Ctx)
		if ctx.cutSession then
			ctx.cutSession:destroy()
		end
		for _, instance in ctx.cutInstances do
			instance:Destroy()
		end
	end,
}
