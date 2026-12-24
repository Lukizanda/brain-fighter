--!strict

----------------------------------------------------------------------
-- BlockConsume
----------------------------------------------------------------------
-- The one way a LetterBlock is popped: rate, block, arena and range
-- validation, removal from the pool, the energy-ledger credit, the pop
-- cues and the BlockConsumed signal. `BlockShootService` calls it for a
-- player's ConsumeBlock remote; a server-owned actor (the duel bot) calls
-- it directly, so both obey the same rules.
--
-- It neither replies to nor logs a refusal: it returns the reason, and
-- the caller decides what to do with it.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BlockShoot = require(ReplicatedStorage.Shared.BlockShoot)
local BlockShootConstants = require(script.Parent.BlockShootConstants)
local BlockShootValidation = require(script.Parent.BlockShootValidation)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local EnergyLedger = require(script.Parent.Parent.Economy.EnergyLedger)
local RateLimiter = require(script.Parent.Parent.Utility.RateLimiter)
local VfxBroadcast = require(ReplicatedStorage.Shared.Vfx.VfxBroadcast)
local VfxConfig = require(ReplicatedStorage.Shared.Vfx.VfxConfig)

export type Actor = {
	-- The ledger key, rate-limit key and collect-stream destination: a
	-- player's UserId, or a bot's negative combatant id.
	id: number,
	arenaId: string,
	-- nil during a player's respawn gap; the range check refuses it.
	character: Model?,
	-- nil for a server-owned actor.
	player: Player?,
}

local BlockConsume = {}

-- Server-side domain signal: (player, letter, color, arenaId, wasSpore) for every
-- consume the server accepted from a player. Sibling Events folder, in the
-- tree before this module is required.
local blockConsumedEvent = script.Parent.Events.BlockConsumed :: BindableEvent

local consumeLimiter = RateLimiter.new(
	BlockShootConstants.CONSUME_BURST_CAPACITY,
	BlockShootConstants.CONSUME_REFILL_PER_SEC
)

-- Describe the pop for the clients. Two cosmetics, and they are broadcast
-- differently on purpose.
--
-- The server describes rather than draws — `ParticleEmitter:Emit()` does
-- not replicate, and a Beam the server built would be anchored to a Part
-- the receiving client may not have yet.
--
-- **Burst — excludes the popper.** They drew it on the frame they clicked,
-- as prediction, and a second copy a round trip later would be a visible
-- double-flash. Safe to predict because it stays true even if they lose a
-- race for the block: the block popped either way. A server-owned actor
-- predicted nothing, so nobody is excluded.
--
-- **Stream — goes to everyone, popper included.** It is the attribution
-- cue, and attribution is a claim only the server can make. The popper
-- deliberately does *not* predict it (see BlockTapController), so there is
-- nothing to exclude them from — and a player who loses a race never sees
-- a stream flow into them for a letter they did not get, because the only
-- thing that draws one is this line, on the branch where the consume
-- actually succeeded.
local function broadcastPop(actor: Actor, blockPos: Vector3, blockColor: string?)
	local player = actor.player
	VfxBroadcast.playAt(
		VfxConfig.resolveBlockPopId(blockColor),
		blockPos,
		if player then player.UserId else nil
	)
	VfxBroadcast.collect(blockPos, actor.id, {
		color = if blockColor then LetterBlocks.COLOR_TINTS[blockColor] else nil,
	})
end

-- Pop `block` for `actor`. Returns true, or false and a server-log reason.
function BlockConsume.consume(actor: Actor, block: any): (boolean, string?)
	-- Rate first: it is the cheapest check and the one an exploiter is
	-- most likely to be hammering.
	if not consumeLimiter:consume(actor.id) then
		return false, "rate limit"
	end

	local model, blockReason = BlockShootValidation.checkBlock(block)
	if not model then
		return false, blockReason or "invalid block"
	end

	-- Arena before range: it is the cheaper check, and it is the one that
	-- names the real rule. A block in range but in another arena is a
	-- reach across the boundary, not a long tap.
	local inArena, arenaReason = BlockShootValidation.checkArena(actor.arenaId, model)
	if not inArena then
		return false, arenaReason or "arena mismatch"
	end

	local inRange, rangeReason = BlockShootValidation.checkRange(actor.character, model)
	if not inRange then
		return false, rangeReason or "out of range"
	end

	-- Read both before the block stops existing. The burst needs the
	-- position it stood at, and the stream needs its colour — neither is
	-- recoverable from a destroyed Model, and an Instance reference for a
	-- thing that no longer exists arrives as nil on the receiving client.
	local blockPos = model:GetPivot().Position
	local blockLetter, blockColor = BlockShoot.readBlock(model)
	-- The block's mark, carried on the event for whoever cares. This module
	-- does nothing else with it: a spore pops like any other block.
	local wasSpore = BlockShoot.isSpore(model)

	model:Destroy()

	-- Credit sits on this branch deliberately. A consume the server
	-- refused is rolled back out of the client's buffer by
	-- BlockTapController.onRejected, so crediting any earlier would put
	-- the ledger's held set and that buffer out of step in the one
	-- direction that can reject honest play.
	-- See wiki/systems/SpellCastService.md § Validated memorize.
	if blockLetter and blockColor then
		EnergyLedger.creditBlock(actor.id, blockLetter, blockColor)
	end

	broadcastPop(actor, blockPos, blockColor)

	-- Announced last, on the branch that succeeded, so a listener can
	-- never hear about a pop the server refused (AnalyticsReporter).
	-- Listeners take a Player, so a server-owned actor's pop is not fired.
	if actor.player then
		blockConsumedEvent:Fire(actor.player, blockLetter, blockColor, actor.arenaId, wasSpore)
	end

	return true, nil
end

-- Drop an actor's rate budget when it leaves.
function BlockConsume.forget(actorId: number)
	consumeLimiter:forget(actorId)
end

return BlockConsume
