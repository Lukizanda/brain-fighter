--!strict

----------------------------------------------------------------------
-- BlockShootValidation
----------------------------------------------------------------------
-- Trust checks for the ConsumeBlock remote, split out of the service so
-- they can be exercised by the Hardening test suite without a live
-- remote fire. Each check returns (ok, reason) — the reason string is
-- for the server log only and is never sent back to the client.
--
-- These are deliberately instance-level checks. They bound *what* a
-- client may destroy and *how fast*; they do not and cannot verify the
-- letter actually reached that player's word buffer, which lives
-- client-side. See wiki/systems/BlockShootService.md § Trust model.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Arena = require(ReplicatedStorage.Shared.GameMode.Arena)
local BlockShoot = require(ReplicatedStorage.Shared.BlockShoot)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)
local BlockShootConstants = require(script.Parent.BlockShootConstants)

local TypeValidation = script.Parent.Parent.Utility.TypeValidation
local validateInstance = require(TypeValidation.validateInstance)
local validateVector3 = require(TypeValidation.validateVector3)

local BlockShootValidation = {}

-- Is `block` a real, still-live LetterBlock in the world?
--
-- validateInstance is what rejects the classic exploit of passing a
-- table shaped like a Model. The IsDescendantOf(workspace) check does
-- double duty: it rejects the LetterBlocks.Template sitting in
-- ReplicatedStorage, and it makes a double-consume race a no-op, since
-- the first Destroy already unparented the block.
function BlockShootValidation.checkBlock(block: any): (Model?, string?)
	if not validateInstance(block, "Model") then
		return nil, "not a Model instance"
	end
	local model = block :: Model

	if not model:IsDescendantOf(workspace) then
		return nil, "not in workspace (already consumed, or not a world block)"
	end

	if not CollectionService:HasTag(model, LetterBlocks.TAG) then
		return nil, string.format("missing %s tag", LetterBlocks.TAG)
	end

	return model, nil
end

-- Is `block` close enough to the firing player's character to be a shot
-- they could plausibly have taken? Bounds cross-arena block griefing to
-- a fixed radius around the player. A block with no tap limit
-- (BlockShoot.maxTapDistanceFor: a gate's key letters) passes at any
-- distance; checkArena still applies to it.
function BlockShootValidation.checkRange(character: Model?, block: Model): (boolean, string?)
	if not character then
		return false, "no character"
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false, "no HumanoidRootPart"
	end

	local origin = (root :: BasePart).Position
	local blockPos = block:GetPivot().Position
	if not validateVector3(origin) or not validateVector3(blockPos) then
		return false, "non-finite position"
	end

	local distance = (blockPos - origin).Magnitude
	local limited = BlockShoot.maxTapDistanceFor(block) ~= math.huge
	if limited and distance > BlockShootConstants.MAX_CONSUME_DISTANCE_STUDS then
		return false, string.format(
			"out of range (%.0f > %d studs)",
			distance,
			BlockShootConstants.MAX_CONSUME_DISTANCE_STUDS
		)
	end

	-- Key letters carry a shorter reach of their own.
	if not BlockShoot.withinOwnReach(block, origin, BlockShootConstants.OWN_REACH_TOLERANCE_STUDS) then
		return false, string.format(
			"out of the block's own reach (%.0f > %d studs)", distance, BlockShoot.reachOf(block) :: number
		)
	end

	return true, nil
end

-- Is `block` in the arena the popping player's session is in? Blocks
-- carry the ArenaId of the pool that spawned them (BlockSpawner stamps
-- it); the player's arena is `SessionRegistry.arenaIdFor(player)`, which
-- the service resolves and passes in so this stays testable without a
-- session. An unstamped block is the Default arena's, per `Arena.idOf`.
--
-- Distance is not membership: the range bound is wide enough that a hub
-- player standing at an arena's edge is "in range" of its blocks, and a
-- transferred player's old arena is a portal away. This check is what
-- makes "you can only pop your own arena's blocks" a rule rather than a
-- consequence of geometry.
function BlockShootValidation.checkArena(playerArenaId: string, block: Model): (boolean, string?)
	local blockArenaId = Arena.idOf(block)
	if blockArenaId ~= playerArenaId then
		return false, string.format(
			"arena mismatch (player in %s, block in %s)",
			playerArenaId,
			blockArenaId
		)
	end
	return true, nil
end

return BlockShootValidation
