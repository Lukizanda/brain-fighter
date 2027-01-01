--!strict

----------------------------------------------------------------------
-- BlockShoot
----------------------------------------------------------------------
-- Shared helpers for the block-consume loop. BlockTapController
-- (client) handles input wiring; BlockShootService (server) handles
-- destruction. This module provides the traversal + read utilities
-- both sides need.
----------------------------------------------------------------------

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KeyConstants = require(ReplicatedStorage.Shared.BlockSpawner.KeyConstants)
local LetterBlocks = require(ReplicatedStorage.Shared.LetterBlocks)

-- How far a tap can reach.
--
-- 200, the value LetterBlaster shipped with. It went to 1400 briefly on
-- 2026-08-10 while chasing a "range is too short" report, then back:
-- the reach was never the problem. Taps were landing only within ~30
-- studs because BlockTapController mispaired its mouse coordinate space
-- with the camera method, which capped effective reach far below this
-- number and made every value of it feel identical. See the aim note in
-- BlockTapController.tryPop.
--
-- Deliberately shorter than the arena. The default arena's eight
-- BlockSpawnVolume parts span roughly 240 × 259 studs together (corner to
-- corner ~353) — per-arena since Phase 6 stage 2, and this is the one the
-- game ships with — so the far edge of
-- the field is out of reach by design — you close on blocks rather than
-- clearing the map from spawn. That also keeps the server's derived
-- bound meaningful as an anti-grief limit rather than a formality.
--
-- Everything downstream derives from this one number — the server's
-- MAX_CONSUME_DISTANCE_STUDS and the Hardening suite's out-of-range
-- fixture both scale with it — so this is the only place reach is
-- tuned.
local MAX_RAYCAST_DISTANCE = 200

local BlockShoot = {}

BlockShoot.MAX_RAYCAST_DISTANCE = MAX_RAYCAST_DISTANCE

function BlockShoot.findLetterBlock(instance: Instance): Model?
	local current: Instance? = instance
	while current and current ~= workspace do
		if current:IsA("Model") and CollectionService:HasTag(current, LetterBlocks.TAG) then
			return current :: Model
		end
		current = current.Parent
	end
	return nil
end

function BlockShoot.readBlock(block: Model): (string?, string?)
	local letter = block:GetAttribute(LetterBlocks.LETTER_ATTRIBUTE)
	local color = block:GetAttribute(LetterBlocks.COLOR_ATTRIBUTE)
	return letter, color
end

-- How far away `block` can be popped from: the one rule the tap, the hover
-- glow (both measured from the camera) and the server's range check (from the
-- character) share. A gate's key letters have no limit: the puzzle hung at a
-- gate can be popped from wherever it can be seen. One with a reach of its own
-- is held to that instead, and to the general limit like any other block.
function BlockShoot.maxTapDistanceFor(block: Model): number
	if block:GetAttribute(KeyConstants.KEY_LETTER_ATTRIBUTE) == true and BlockShoot.reachOf(block) == nil then
		return math.huge
	end
	return MAX_RAYCAST_DISTANCE
end

-- The block's own, shorter tap reach in studs (key letters), or nil for a
-- block that can be popped from as far as any other. Measured from the
-- character's root to the block, not along the camera ray: "walk up to it"
-- has to mean the same whatever the zoom.
function BlockShoot.reachOf(block: Model): number?
	local reach = block:GetAttribute(KeyConstants.POP_REACH_ATTRIBUTE)
	if type(reach) == "number" and reach > 0 then
		return reach
	end
	return nil
end

-- Is `from` (a character's root position) close enough to pop `block`, as
-- far as the block's own reach goes? True for a block without one.
function BlockShoot.withinOwnReach(block: Model, from: Vector3, toleranceStuds: number?): boolean
	local reach = BlockShoot.reachOf(block)
	if reach == nil then
		return true
	end
	return (block:GetPivot().Position - from).Magnitude <= reach + (toleranceStuds or 0)
end

return BlockShoot
