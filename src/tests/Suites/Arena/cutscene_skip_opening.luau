--!strict

----------------------------------------------------------------------
-- cutscene_skip_opening — everyone asks, and the fight starts there and then
----------------------------------------------------------------------
-- The real BossService with a long entrance and a real round on PvEBoss's
-- config. The player's vote must wake the boss, let the player go, leave one
-- boss that the skipped timers never touch again, and close the ballot. Also
-- the counting: one of two is not everyone, and a leaver stops counting.
--
-- NOT covered: two real players.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local BossLocator = require(ReplicatedStorage.Shared.Boss.BossLocator)
local EntranceConstants = require(ReplicatedStorage.Shared.Boss.BossEntranceConstants)
local PvEBoss = require(ReplicatedStorage.Shared.GameMode.Modes.PvEBoss)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)
local SkipBallot = require(ServerScriptService.Server.Boss.Scripts.SkipBallot)
local SkipConstants = require(ReplicatedStorage.Shared.Boss.CutsceneSkipConstants)

local roundEndedEvent = ServerScriptService.Server.GameMode.Events.RoundEnded :: BindableEvent

local ARENA = "SkipOpeningTest"
local TYPE_NAME = "SkipOpeningTestBoss"
local ENTRANCE_SEC = 5
local AT = Vector3.new(400, 900, 0)
local PAD_AT = AT + Vector3.new(0, 0, 60)
local START_TIMEOUT_SEC = 3
local SETTLE_SEC = 0.15
local POLL_SEC = 0.05

local testMode: any = table.clone(PvEBoss)
testMode.name = "Skip opening test"
testMode.checkWinCondition = function()
	return false, nil, nil
end

local function part(ctx: any, name: string, cframe: CFrame): Part
	local made = Instance.new("Part")
	made.Name = name
	made.Anchored = true
	made.Size = Vector3.new(30, 1, 30)
	made.CFrame = cframe
	made:SetAttribute(Arena.ID_ATTRIBUTE, ARENA)
	made.Parent = workspace
	table.insert(ctx.parts, made)
	return made
end

local function held(player: Player): boolean
	return (player.Character :: Model):GetAttribute(Arena.START_HOLD_ATTRIBUTE) ~= nil
end

return {
	name = "cutscene_skip_opening",
	timeoutSec = 30,

	setup = function(ctx: any)
		ctx.parts = {}
		ctx.problems = {}
	end,

	run = function(ctx: any)
		local player: Player? = ctx.player
		local home = player and SessionRegistry.forPlayer(player)
		if not player or not home then
			return
		end
		ctx.ran = true
		ctx.homeId = home:getArenaId()
		local function check(condition: any, message: string)
			if not condition then
				table.insert(ctx.problems, message)
			end
		end

		local friend: any = {}
		local votes, isSettled = SkipBallot.count({ [player] = true }, { player, friend })
		check(votes == 1 and not isSettled, "one of two players was enough")
		votes, isSettled = SkipBallot.count({ [player] = true, [friend] = true }, { player })
		check(votes == 1 and isSettled, "a player who left still counts")
		votes, isSettled = SkipBallot.count({}, {})
		check(votes == 0 and not isSettled, "an empty arena skipped by itself")

		local spec: any = table.clone(BossConfig.BOSS_TYPES.Wizard)
		spec.name = TYPE_NAME .. os.clock()
		spec.entranceDelaySec = ENTRANCE_SEC
		spec.entranceRepeatSec = nil
		;(BossConfig.BOSS_TYPES :: any)[TYPE_NAME] = spec
		local point = part(ctx, BossLocator.POINT_NAME, CFrame.new(AT))
		point:SetAttribute("BossType", TYPE_NAME)
		CollectionService:AddTag(part(ctx, "Opening_01", CFrame.lookAt(PAD_AT, AT)), Arena.SpawnTags.BossOpening)

		local session = SessionRegistry.create(ARENA, testMode)
		session:start()
		SessionRegistry.transferPlayer(player, ARENA)
		local deadline = os.clock() + START_TIMEOUT_SEC
		while not CollectionService:HasTag(point, EntranceConstants.TAG) and os.clock() < deadline do
			task.wait(POLL_SEC)
		end
		local beganAt = os.clock()
		task.wait(SETTLE_SEC)
		check(held(player), "not held for the entrance")
		check(point:GetAttribute(SkipConstants.NEEDED_ATTRIBUTE) == 1, "the ballot does not say how many it needs")

		check(SkipBallot.vote(player), "the vote was not taken")
		task.wait(SETTLE_SEC)
		local boss = BossLocator.livingBossFor(ARENA)
		check(boss ~= nil, "no boss after the skip")
		check(not held(player), "the player is still held")
		check(not CollectionService:HasTag(point, EntranceConstants.TAG), "the entrance is still announced")
		check(point:GetAttribute(SkipConstants.VOTES_ATTRIBUTE) == nil, "the ballot is still open")
		check(not SkipBallot.vote(player), "a second vote was taken")
		local awakeAt = boss and boss:GetAttribute(EntranceConstants.AWAKE_AT_ATTRIBUTE)
		check(typeof(awakeAt) == "number"
			and awakeAt + EntranceConstants.AWAKE_BEFORE_END_SEC <= workspace:GetServerTimeNow(), "the boss is not up")

		-- Past the end it would have had.
		task.wait(math.max(0, beganAt + ENTRANCE_SEC + SETTLE_SEC - os.clock()))
		check(BossLocator.livingBossFor(ARENA) == boss, "the skipped entrance ran on and changed the boss")
		check(not held(player), "the skipped entrance held the player again")
	end,

	verify = function(ctx: any): (boolean, string?)
		if not ctx.ran then
			return false, "no player on the server"
		end
		return #ctx.problems == 0, table.concat(ctx.problems, "; ")
	end,

	teardown = function(ctx: any)
		if ctx.player and ctx.homeId then
			SessionRegistry.transferPlayer(ctx.player, ctx.homeId)
		end
		if SessionRegistry.forArena(ARENA) then
			roundEndedEvent:Fire(nil, nil, ARENA, nil)
			SessionRegistry.destroy(ARENA)
		end
		for _, made in ctx.parts do
			made:Destroy()
		end
		;(BossConfig.BOSS_TYPES :: any)[TYPE_NAME] = nil
	end,
}
