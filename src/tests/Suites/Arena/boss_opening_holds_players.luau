--!strict

----------------------------------------------------------------------
-- boss_opening_holds_players — in the open, held until the boss is up
----------------------------------------------------------------------
-- A real session on PvEBoss's own config, with a BossPoint and one opening
-- pad. A player who enters stands on that pad, not a spawn behind cover, and
-- is held through the round's start until the boss wakes. They have now seen
-- it: the next round's entrance is the short one. In an arena with no boss,
-- nobody is left held.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BossConfig = require(ReplicatedStorage.Shared.Boss.BossConfig)
local C = require(ReplicatedStorage.Shared.Boss.BossEntranceConstants)
local PvEBoss = require(ReplicatedStorage.Shared.GameMode.Modes.PvEBoss)
local SessionRegistry = require(ServerScriptService.Server.GameMode.Scripts.SessionRegistry)

local roundEndedEvent = ServerScriptService.Server.GameMode.Events.RoundEnded :: BindableEvent

local ARENA = "BossOpeningTest"
local EMPTY_ARENA = "BossOpeningTestEmpty"
local TYPE_NAME = "OpeningTestBoss"
local FULL_SEC = 1.5
local REPEAT_SEC = 0.75
local AT = Vector3.new(400, 900, 0)
local PAD_OFFSET = Vector3.new(0, 0, 60)
local PAD_SIZE = Vector3.new(10, 1, 10)
local ON_PAD_STUDS = 6
-- Up to a second for the round loop to notice the player.
local START_TIMEOUT_SEC = 3
local POLL_SEC = 0.05

local testMode: any = table.clone(PvEBoss)
testMode.name = "Boss opening test"
testMode.checkWinCondition = function()
	return false, nil, nil
end

local function waitFor(predicate: () -> any, timeoutSec: number): boolean
	local deadline = os.clock() + timeoutSec
	while os.clock() < deadline do
		if predicate() then
			return true
		end
		task.wait(POLL_SEC)
	end
	return false
end

local function part(ctx: any, name: string, position: Vector3, size: Vector3): Part
	local made = Instance.new("Part")
	made.Name = name
	made.Anchored = true
	made.Size = size
	made.CFrame = CFrame.new(position)
	made:SetAttribute(Arena.ID_ATTRIBUTE, ARENA)
	made.Parent = workspace
	table.insert(ctx.parts, made)
	return made
end

local function held(player: Player): boolean
	local character = player.Character :: Model
	return character:GetAttribute(Arena.START_HOLD_ATTRIBUTE) ~= nil
end

local function close(player: Player, arenaId: string, homeId: string)
	SessionRegistry.transferPlayer(player, homeId)
	roundEndedEvent:Fire(nil, nil, arenaId, nil)
	SessionRegistry.destroy(arenaId)
	task.wait()
end

return {
	name = "boss_opening_holds_players",
	timeoutSec = 40,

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

		local spec: any = table.clone(BossConfig.BOSS_TYPES.Wizard)
		-- A name of its own each run: who has seen it is kept by name.
		spec.name = TYPE_NAME .. os.clock()
		spec.entranceDelaySec = FULL_SEC
		spec.entranceRepeatSec = REPEAT_SEC
		;(BossConfig.BOSS_TYPES :: any)[TYPE_NAME] = spec
		local point = part(ctx, "BossPoint", AT, Vector3.new(30, 1, 30))
		point:SetAttribute("BossType", TYPE_NAME)
		local pad = part(ctx, "Opening_01", AT + PAD_OFFSET, PAD_SIZE)
		pad.CFrame = CFrame.lookAt(pad.Position, AT)
		CollectionService:AddTag(pad, Arena.SpawnTags.BossOpening)

		for round, wantRepeat in { false, true } do
			local label = "round " .. round .. ": "
			local session = SessionRegistry.create(ARENA, testMode)
			session:start()
			check(SessionRegistry.transferPlayer(player, ARENA), label .. "the player did not get in")
			local root = (player.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
			check((root.Position - pad.Position).Magnitude < ON_PAD_STUDS, label .. "not on the opening pad")
			check(held(player), label .. "not held on arrival")

			local told = waitFor(function()
				return CollectionService:HasTag(point, C.TAG)
			end, START_TIMEOUT_SEC)
			check(told, label .. "no entrance began")
			check(held(player), label .. "let go when the round started")
			check(point:GetAttribute(C.REPEAT_ATTRIBUTE) == wantRepeat, label .. "repeat is not " .. tostring(wantRepeat))

			local startedAt = os.clock()
			check(waitFor(function()
				return not held(player)
			end, START_TIMEOUT_SEC), label .. "never let go")
			local want = if wantRepeat then REPEAT_SEC else FULL_SEC
			local took = os.clock() - startedAt
			check(math.abs(took - want) < 0.4, string.format("%sheld for %.2f s, not %.2f", label, took, want))
			check(not CollectionService:HasTag(point, C.TAG), label .. "let go before the entrance was over")
			close(player, ARENA, ctx.homeId)
		end

		local empty = SessionRegistry.create(EMPTY_ARENA, testMode)
		empty:start()
		SessionRegistry.transferPlayer(player, EMPTY_ARENA)
		check(waitFor(function()
			return empty:isActive() and not held(player)
		end, START_TIMEOUT_SEC), "an arena with no boss left the player held")
		close(player, EMPTY_ARENA, ctx.homeId)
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
		for _, arenaId in { ARENA, EMPTY_ARENA } do
			if SessionRegistry.forArena(arenaId) then
				roundEndedEvent:Fire(nil, nil, arenaId, nil)
				SessionRegistry.destroy(arenaId)
			end
		end
		for _, made in ctx.parts do
			made:Destroy()
		end
		;(BossConfig.BOSS_TYPES :: any)[TYPE_NAME] = nil
	end,
}
