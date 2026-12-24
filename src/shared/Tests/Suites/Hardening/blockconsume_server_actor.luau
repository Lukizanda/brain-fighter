--!strict

----------------------------------------------------------------------
-- blockconsume_server_actor — BlockConsume.consume without a Player
----------------------------------------------------------------------
-- A server-owned actor (negative id, stub character, `player = nil`)
-- pops through the same module the ConsumeBlock remote uses: the block
-- goes, the ledger is credited under the actor's id and BlockConsumed
-- stays silent (its listeners take a Player). An out-of-range pop and an
-- other-arena pop are refused, leaving the block and the ledger alone.
--
-- Positive control: the same pop with a `player` set does fire
-- BlockConsumed, so "nothing fired" above is not a dead listener.
----------------------------------------------------------------------

local Players             = game:GetService("Players")
local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Arena               = require(ReplicatedStorage.Shared.GameMode.Arena)
local LetterBlocks        = require(ReplicatedStorage.Shared.LetterBlocks)
local BlockConsume        = require(ServerScriptService.Server.BlockShoot.BlockConsume)
local BlockShootConstants = require(ServerScriptService.Server.BlockShoot.BlockShootConstants)
local EnergyLedger        = require(ServerScriptService.Server.Economy.EnergyLedger)

local ACTOR_ID = -2000001
local TEST_ARENA_ID = "HardeningConsumeArena"
local OTHER_ARENA_ID = "HardeningConsumeOtherArena"
local LETTER = "A"
local COLOR = "red"
-- Its own spot, well above the shipped arenas.
local ORIGIN = Vector3.new(0, 700, 0)
local NEAR_OFFSET = Vector3.new(0, 0, 20)
local FAR_OFFSET = Vector3.new(0, 0, BlockShootConstants.MAX_CONSUME_DISTANCE_STUDS + 100)
-- Long enough for the BindableEvent to be delivered.
local SETTLE_SEC = 0.15

type Pop = {
	ok: boolean,
	reason: string?,
	blockRemains: boolean,
	held: number,
}

type Ctx = {
	player: Player?,
	created: { Instance },
	conn: RBXScriptConnection?,
	fired: { Player? },
	far: Pop,
	otherArena: Pop,
	accepted: Pop,
	firedByActor: number,
	control: Pop,
}

local function makeCharacter(ctx: Ctx): Model
	local model = Instance.new("Model")
	model.Name = "HardeningConsumeActor"
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.CanCollide = false
	root.Position = ORIGIN
	root.Parent = model
	model.PrimaryPart = root
	model.Parent = workspace
	table.insert(ctx.created, model)
	return model
end

local function makeBlock(ctx: Ctx, offset: Vector3, arenaId: string): Model
	local block = LetterBlocks.spawn(LETTER, COLOR, CFrame.new(ORIGIN + offset), workspace)
	block:SetAttribute(Arena.ID_ATTRIBUTE, arenaId)
	table.insert(ctx.created, block)
	return block
end

local function pop(character: Model, block: Model, player: Player?): Pop
	-- Each attempt starts with a full rate budget: the rules under test
	-- here are arena and range, not the throttle.
	BlockConsume.forget(ACTOR_ID)
	local ok, reason = BlockConsume.consume({
		id = ACTOR_ID,
		arenaId = TEST_ARENA_ID,
		character = character,
		player = player,
	}, block)
	return {
		ok = ok,
		reason = reason,
		blockRemains = block.Parent ~= nil,
		held = EnergyLedger.snapshot(ACTOR_ID).heldCount,
	}
end

return {
	name = "blockconsume_server_actor",

	setup = function(ctx: Ctx)
		ctx.created = {}
		ctx.fired = {}
		EnergyLedger.forget(ACTOR_ID)
		local blockConsumed = ServerScriptService.Server.BlockShoot.Events.BlockConsumed :: BindableEvent
		ctx.conn = blockConsumed.Event:Connect(function(player: Player?, _letter, _color, arenaId: string)
			if arenaId == TEST_ARENA_ID then
				table.insert(ctx.fired, player or (false :: any))
			end
		end)
	end,

	run = function(ctx: Ctx)
		local character = makeCharacter(ctx)
		ctx.far = pop(character, makeBlock(ctx, FAR_OFFSET, TEST_ARENA_ID), nil)
		ctx.otherArena = pop(character, makeBlock(ctx, NEAR_OFFSET, OTHER_ARENA_ID), nil)
		ctx.accepted = pop(character, makeBlock(ctx, -NEAR_OFFSET, TEST_ARENA_ID), nil)
		task.wait(SETTLE_SEC)
		ctx.firedByActor = #ctx.fired

		local player = Players:GetPlayers()[1]
		ctx.player = player
		if player then
			ctx.control = pop(character, makeBlock(ctx, -NEAR_OFFSET, TEST_ARENA_ID), player)
			task.wait(SETTLE_SEC)
		end
	end,

	verify = function(ctx: Ctx): (boolean, string?)
		local far = ctx.far
		if far.ok or not far.blockRemains or far.held ~= 0 then
			return false, string.format("out-of-range pop: ok=%s remains=%s held=%d",
				tostring(far.ok), tostring(far.blockRemains), far.held)
		end
		if not far.reason or not string.find(far.reason, "out of range", 1, true) then
			return false, "out-of-range pop refused for another reason: " .. tostring(far.reason)
		end

		local other = ctx.otherArena
		if other.ok or not other.blockRemains or other.held ~= 0 then
			return false, string.format("other-arena pop: ok=%s remains=%s held=%d",
				tostring(other.ok), tostring(other.blockRemains), other.held)
		end
		if not other.reason or not string.find(other.reason, "arena mismatch", 1, true) then
			return false, "other-arena pop refused for another reason: " .. tostring(other.reason)
		end

		local accepted = ctx.accepted
		if not accepted.ok then
			return false, "refused a legal pop: " .. tostring(accepted.reason)
		end
		if accepted.blockRemains then
			return false, "accepted pop left the block in the world"
		end
		if accepted.held ~= 1 then
			return false, string.format("ledger holds %d letters under the actor id, expected 1", accepted.held)
		end
		if ctx.firedByActor ~= 0 then
			return false, string.format("BlockConsumed fired %d time(s) for an actor with no Player", ctx.firedByActor)
		end

		if not ctx.player then
			return false, "no player for the BlockConsumed control"
		end
		if not ctx.control.ok then
			return false, "control pop refused: " .. tostring(ctx.control.reason)
		end
		if #ctx.fired ~= 1 or ctx.fired[1] ~= ctx.player then
			return false, string.format("control pop with a Player fired BlockConsumed %d time(s)", #ctx.fired)
		end

		return true, "actor pop credited and silent; far and other-arena pops refused"
	end,

	teardown = function(ctx: Ctx)
		if ctx.conn then
			ctx.conn:Disconnect()
		end
		for _, inst in ctx.created or {} do
			inst:Destroy()
		end
		BlockConsume.forget(ACTOR_ID)
		EnergyLedger.forget(ACTOR_ID)
	end,
}
