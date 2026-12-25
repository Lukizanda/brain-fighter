--!strict

----------------------------------------------------------------------
-- SpellCastService
----------------------------------------------------------------------
-- Receives SpellCastServer remote fires from clients and applies
-- spell effects server-side. This is necessary because Humanoid.Health
-- writes on a client-side LocalScript do not replicate to the server
-- for server-owned characters (boss, NPCs). The client executes the
-- full spell locally for VFX / energy drain, then fires this remote
-- so the server actually applies the damage/freeze to the target.
--
-- Target-less casts relay too (Phase 5.2). A self-buff has to land on
-- the server because `applyDamage` reads the shield pool there, and
-- Stone Wall has to spawn there because a client-side Part can't block
-- the server-owned boss. Those arrive with target = nil and resolve
-- against the caster's own character.
--
-- The cast itself runs in SpellCast/CastPipeline, which a server-owned
-- caster also calls; only the rate limit and the refusal log live here.
--
-- Phase 5.4 hardening. The remote now enforces:
--   1. the spell is one SpellRegistry actually defines, resolved from
--      type-guarded arguments rather than a bare pcall;
--   2. the caster is a living character still in the world;
--   3. a named target is a real Model in the world, within the range
--      the client's auto-targeter could have locked it at;
--   4. the player is inside a cast token budget.
--
-- Affordability closed by validated memorize (see Economy/EnergyLedger):
--   5. the player has provably earned enough of the spell's color,
--      priced from blocks this server watched them take and words it
--      validated them spelling.
--
-- That check is a lower bound on a cheat, not a mirror of the client's
-- reservoir — energy still lives in client/PlayerSession, and the full
-- server-side economy remains the real fix. The check is ENFORCED
-- (EconomyConstants.ENFORCE = true): an unaffordable cast is logged and
-- refused before it is debited or applied. Setting ENFORCE to false is
-- the shadow mode — the verdict is still logged ("would reject") but
-- nothing is refused and the cast proceeds and is debited as usual.
-- See wiki/systems/SpellCastService.md § Validated memorize.
--
-- Every rejection drops the request and logs; nothing throws, so one
-- malformed payload can never take the handler down for other players.
----------------------------------------------------------------------

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Logger        = require(ReplicatedStorage.Shared.Core.Logger)
local SkillConstants     = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SpellCastConstants = require(script.Parent.SpellCast.SpellCastConstants)
local CastPipeline       = require(script.Parent.SpellCast.CastPipeline)
local RateLimiter        = require(script.Parent.Utility.RateLimiter)

local log = Logger.new("SpellCastService")

local spellCastRemote = ReplicatedStorage.Shared.SpellCast.Remotes.SpellCastServer :: RemoteEvent

local castLimiter = RateLimiter.new(
	SpellCastConstants.CAST_BURST_CAPACITY,
	SpellCastConstants.CAST_REFILL_PER_SEC
)

-- One log budget token per player+reason, so the first instance of each
-- rejection is always reported while a looping client cannot flood the
-- output. Deliberately not Logger:warnThrottled — its interval is a
-- call count, so a single probe would leave no trace at all.
local rejectionLogBudget = RateLimiter.new(1, 1 / SpellCastConstants.REJECTION_LOG_THROTTLE_SEC)

local function reject(player: Player, reason: string)
	local key = string.format("%d:%s", player.UserId, reason)
	if rejectionLogBudget:consume(key) then
		log:warn(string.format("rejected SpellCast from %s — %s", player.Name, reason))
	end
end

spellCastRemote.OnServerEvent:Connect(function(player: Player, color: any, tier: any, target: any)
	if not castLimiter:consume(player) then
		reject(player, "rate limit")
		return
	end

	-- predictedBy is known here rather than guessed: this handler only runs
	-- because `player`'s client fired the relay, and SpellMenuGui only
	-- relays a cast its own predicted run already accepted. So that client
	-- has drawn this cast's cosmetics and must be skipped by the broadcast.
	local ok, reason, quiet = CastPipeline.cast(player.UserId, player.Character, color, tier, target, player)
	if not ok and not quiet then
		reject(player, reason or "refused")
		-- The refusals an honest client can meet: it saw the target, or was
		-- not yet frozen, and the server a moment later disagreed. It has
		-- drained its reservoir, so it is told: it refunds and shows why.
		if reason == SkillConstants.SIGHT_REFUSAL_REASON or reason == SkillConstants.FROZEN_REFUSAL_REASON then
			spellCastRemote:FireClient(player, color, tier, reason)
		end
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	castLimiter:forget(player)
	rejectionLogBudget:forgetPrefix(string.format("%d:", player.UserId))
	CastPipeline.forget(player.UserId)
end)

log:info("SpellCastService ready — spell, caster, target and rate validation active")
