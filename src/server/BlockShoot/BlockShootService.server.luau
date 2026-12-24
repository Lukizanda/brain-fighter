--!strict

----------------------------------------------------------------------
-- BlockShootService
----------------------------------------------------------------------
-- Server handler for the ConsumeBlock remote. BlockConsume validates and
-- destroys the block; this script replies on a refusal. The BlockSpawner's
-- CollectionService
-- removed-signal handler auto-refills the arena.
--
-- Phase 5.4 hardening — the remote used to destroy whatever Model the
-- client named, as fast as the client asked. It now enforces:
--   1. the payload is a real Instance, not a table wearing a Model's
--      property names (see Utility/TypeValidation/validateInstance);
--   2. the block is a live, tagged LetterBlock still parented to
--      workspace — not the ReplicatedStorage template, not an already
--      destroyed block, not an arbitrary world Model;
--   3. it belongs to the arena the player's session is in (chunk 9 —
--      blocks carry the ArenaId of the pool that spawned them);
--   4. it is within a sane radius of the popping player's character;
--   5. the player is inside a token budget matched to the client's
--      tap cooldown.
--
-- Every rejection drops the request and logs; nothing throws, so one
-- malformed payload can never take the handler down for other players.
-- Thresholds live in BlockShootConstants; checks in BlockShootValidation,
-- run by BlockConsume (which a server-owned actor also calls).
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local BlockShootConstants = require(script.Parent.BlockShootConstants)
local BlockConsume = require(script.Parent.BlockConsume)
local RateLimiter = require(script.Parent.Parent.Utility.RateLimiter)
local SessionRegistry = require(script.Parent.Parent.GameMode.Scripts.SessionRegistry)

local log = Logger.new("BlockShootService")

local consumeRemote = ReplicatedStorage.Shared.BlockShoot.Remotes.ConsumeBlock :: RemoteEvent

-- One log budget token per player+reason, so the first instance of each
-- rejection is always reported and a client looping the remote can't
-- bury everyone else's warnings in the output window.
--
-- Deliberately not Logger:warnThrottled — its interval is a call count
-- (`count % interval == 0`), so it would swallow the first N-1 hits and
-- a single probe would leave no trace at all.
local rejectionLogBudget = RateLimiter.new(1, 1 / BlockShootConstants.REJECTION_LOG_THROTTLE_SEC)

-- Drop the request, log it, and — new in 5.7 stage 4 — tell the client.
--
-- The client appended the letter to its WordBuffer *before* firing this
-- remote, and until now nothing ever told it the consume had failed. In
-- solo play that was safe: nobody else can take your block, so the only
-- rejections were exploit attempts by a client that would ignore the
-- reply anyway. PvP makes it reachable by honest players — two people
-- tapping one block on the same frame, where exactly one can win — and
-- the loser would otherwise keep a phantom letter for the rest of the
-- round, occupying a slot and eventually paying out energy on Memorize.
--
-- Reused `ConsumeBlock` rather than adding a sibling remote: the
-- rejection *is* the response to that request, and one wire object is
-- one thing to keep in step. Firing back to the requesting player only,
-- so this stays off the broadcast path entirely.
--
-- What comes back is the client's own opaque request id, NOT the block.
-- Echoing the block looks natural and fails exactly where it matters:
-- the rejection that matters most is losing a race, and by then the
-- winner has already destroyed that block — an Instance reference for a
-- destroyed object is the same nil-arrival trap `VfxBroadcast.playOn`
-- documents, so the rollback would no-op in the one case it exists for.
-- A number always survives the trip.
--
-- The id is never trusted: it is type-checked, nothing is looked up with
-- it, and it goes back only to the player who sent it. A client that
-- lies about its own id can only fail to roll back its own buffer.
--
-- The reason string is deliberately NOT sent. It is server-log detail
-- (it names which check tripped and at what threshold), and the client
-- needs exactly one bit: the letter did not land.
local function reject(player: Player, reason: string, requestId: any)
	local key = string.format("%d:%s", player.UserId, reason)
	if rejectionLogBudget:consume(key) then
		log:warn(string.format("rejected ConsumeBlock from %s — %s", player.Name, reason))
	end
	if typeof(requestId) == "number" then
		consumeRemote:FireClient(player, requestId)
	end
end

consumeRemote.OnServerEvent:Connect(function(player: Player, block: any, requestId: any)
	local ok, reason = BlockConsume.consume({
		id = player.UserId,
		arenaId = SessionRegistry.arenaIdFor(player),
		character = player.Character,
		player = player,
	}, block)
	if not ok then
		reject(player, reason or "refused", requestId)
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	BlockConsume.forget(player.UserId)
	rejectionLogBudget:forgetPrefix(string.format("%d:", player.UserId))
end)

log:info("BlockShootService ready — payload, arena, range and rate validation active")
