--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DamageTypes = require(ReplicatedStorage.Shared.Health.DamageTypes)
local DamageModifierRegistry = require(ReplicatedStorage.Shared.Health.DamageModifierRegistry)
local Logger = require(ReplicatedStorage.Shared.Core.Logger)
local Protection = require(ReplicatedStorage.Shared.Health.Protection)

local log = Logger.new("HealthService")

-- Seconds between "ignored a hit" lines for one protected character.
local PROTECTED_LOG_THROTTLE_SEC = 1

type DamageRequest = DamageTypes.DamageRequest
type DamageResult = DamageTypes.DamageResult
type HealRequest = DamageTypes.HealRequest
type HealResult = DamageTypes.HealResult
type RescaleRequest = DamageTypes.RescaleRequest
type RescaleResult = DamageTypes.RescaleResult

local applyDamage = {}

local refs: {
	damageFeedbackRemote: RemoteEvent,
	damageConfirmRemote: RemoteEvent,
	playerDamagedEvent: BindableEvent,
	playerEliminatedEvent: BindableEvent,
	-- May other players damage this one? Answered by the mode the victim
	-- is playing under, resolved through the victim's session by
	-- GameModeService. Injected so this module never reaches into the
	-- session tables itself.
	allowsPvPFor: (victim: Player) -> boolean,
}

function applyDamage.initialize(dependencies: typeof(refs))
	refs = dependencies
end

function applyDamage.process(request: DamageRequest): DamageResult?
	local targetHumanoid = request.targetHumanoid

	if targetHumanoid.Health <= 0 then
		return nil
	end

	-- PvP gate: player-on-player damage is allowed only when the victim's
	-- mode says so (`allowsPvP` on the mode config, resolved through the
	-- victim's session — see wiki/design/lobby.md § PvP gate). Self-damage
	-- (fall, environment) and NPC-on-player damage are never gated.
	local sourcePlayer = request.sourcePlayer
	if sourcePlayer then
		local targetCharacter = targetHumanoid:FindFirstAncestorOfClass("Model")
		local targetPlayer = targetCharacter and Players:GetPlayerFromCharacter(targetCharacter)
		if targetPlayer and targetPlayer ~= sourcePlayer and not refs.allowsPvPFor(targetPlayer) then
			log:info(string.format("PvP blocked: %s -> %s (victim's mode has allowsPvP=false)",
				sourcePlayer.Name, targetPlayer.Name))
			return nil
		end
	end

	-- Protection gate: a character inside a protection window (arrival on the
	-- island, today) takes no damage. Dropped like the PvP gate above rather
	-- than resolved to a zero-damage hit, so no PlayerDamaged event, damage
	-- number or flash fires for a hit that did nothing. The death zone is
	-- exempt: it exists to remove a character that is somewhere it must not
	-- be, and a window must not let one hang in the void.
	local protectedCharacter = targetHumanoid:FindFirstAncestorOfClass("Model")
	if protectedCharacter
		and request.cause ~= DamageTypes.Cause.DeathZone
		and Protection.isActive(protectedCharacter)
	then
		-- Throttled: a 20-shot volley landing in one window would otherwise
		-- log twenty identical lines.
		log:infoThrottled("protected_" .. protectedCharacter.Name, PROTECTED_LOG_THROTTLE_SEC, string.format(
			"Protected: %s ignored %s (%s)",
			protectedCharacter.Name, tostring(request.cause or "unknown cause"), tostring(request.baseDamage)))
		return nil
	end

	local finalDamage, absorbed, modifiersApplied, heldByShield = DamageModifierRegistry.resolve(request)

	local healthBefore = targetHumanoid.Health
	targetHumanoid.Health = math.max(0, targetHumanoid.Health - finalDamage)
	local wasLethal = targetHumanoid.Health <= 0

	local result: DamageResult = {
		finalDamage = finalDamage,
		absorbed = absorbed,
		heldByShield = heldByShield,
		wasLethal = wasLethal,
		hitZone = request.hitZone,
		modifiersApplied = modifiersApplied,
		cause = request.cause,
		sourceModel = request.sourceModel,
	}

	local targetCharacter = targetHumanoid:FindFirstAncestorOfClass("Model")
	local sourceName = request.sourcePlayer and request.sourcePlayer.Name or "Environment"
	local targetName = targetCharacter and targetCharacter.Name or "Unknown"
	log:info(string.format(
		"%s -> %s: %d damage (base=%d, cause=%s, zone=%s, mods=%s) | HP: %d -> %d%s",
		sourceName,
		targetName,
		finalDamage,
		request.baseDamage,
		request.cause or "none",
		request.hitZone or "none",
		#modifiersApplied > 0 and table.concat(modifiersApplied, ",") or "none",
		healthBefore,
		targetHumanoid.Health,
		wasLethal and " [ELIMINATED]" or ""
	))

	refs.playerDamagedEvent:Fire(request.sourcePlayer, targetHumanoid, result)

	-- Send feedback to the victim
	local targetPlayer = targetCharacter and Players:GetPlayerFromCharacter(targetCharacter)
	if targetPlayer then
		local attackerPosition = nil
		-- A non-player attacker (the duel bot) has no sourcePlayer; its rig is sourceModel.
		local attackerModel = (request.sourcePlayer and request.sourcePlayer.Character) or request.sourceModel
		if attackerModel then
			local hrp = attackerModel:FindFirstChild("HumanoidRootPart")
			if hrp and hrp:IsA("BasePart") then
				attackerPosition = hrp.Position
			end
		end
		refs.damageFeedbackRemote:FireClient(targetPlayer, {
			attackerPosition = attackerPosition,
			damageType = request.damageType,
			finalDamage = finalDamage,
			hitZone = request.hitZone,
			wasLethal = wasLethal,
		})
	end

	-- Send confirmation to the attacker
	if request.sourcePlayer then
		refs.damageConfirmRemote:FireClient(request.sourcePlayer, {
			finalDamage = finalDamage,
			wasHeadshot = request.hitZone == DamageTypes.HitZone.Head,
			wasLethal = wasLethal,
		})
	end

	-- Announce the kill; do not schedule the respawn. GameModeService owns
	-- that, off the Humanoid's own `Died`, so a death this module never saw
	-- (a fall, a DeathHandler rig) respawns the same way as one it did.
	if wasLethal then
		refs.playerEliminatedEvent:Fire(request.sourcePlayer, targetHumanoid, result)
	end

	return result
end

-- The heal half of the sink. Heals skip the modifier chain (a shield must
-- not "absorb" a heal), fire no damage events and send no feedback; they
-- live here only so that Humanoid.Health has exactly one writer.
function applyDamage.heal(request: HealRequest): HealResult?
	local targetHumanoid = request.targetHumanoid

	if targetHumanoid.Health <= 0 then
		return nil
	end

	local healthBefore = targetHumanoid.Health
	targetHumanoid.Health = math.min(targetHumanoid.MaxHealth, healthBefore + math.max(0, request.amount))
	local healed = targetHumanoid.Health - healthBefore

	local targetCharacter = targetHumanoid:FindFirstAncestorOfClass("Model")
	log:info(string.format(
		"%s healed %s: +%d (cause=%s) | HP: %d -> %d",
		request.sourcePlayer and request.sourcePlayer.Name or "Environment",
		targetCharacter and targetCharacter.Name or "Unknown",
		healed,
		request.cause or "none",
		healthBefore,
		targetHumanoid.Health
	))

	return { healed = healed, cause = request.cause }
end

-- Change a target's max health and keep its health fraction. Neither a hit
-- nor a heal: no damage events, no feedback, no kill credit. It does not move
-- the damage basis or a health floor. Nil when there is no live target or the
-- new max is not a positive finite number.
function applyDamage.rescale(request: RescaleRequest): RescaleResult?
	local targetHumanoid = request.targetHumanoid
	local maxHealth = request.maxHealth

	if not targetHumanoid or not targetHumanoid.Parent then
		return nil
	end
	if targetHumanoid.Health <= 0 or targetHumanoid.MaxHealth <= 0 then
		return nil
	end
	-- `not (x > 0)` also refuses NaN.
	if not (maxHealth > 0) or maxHealth == math.huge then
		return nil
	end

	local healthBefore = targetHumanoid.Health
	local maxHealthBefore = targetHumanoid.MaxHealth
	local fraction = healthBefore / maxHealthBefore

	-- Max first: raising it leaves no instant where Health has dropped.
	targetHumanoid.MaxHealth = maxHealth
	targetHumanoid.Health = fraction * targetHumanoid.MaxHealth

	log:info(string.format(
		"%s rescaled (cause=%s) | HP: %d/%d -> %d/%d",
		targetHumanoid.Parent.Name,
		request.cause or "none",
		healthBefore,
		maxHealthBefore,
		targetHumanoid.Health,
		targetHumanoid.MaxHealth
	))

	return { health = targetHumanoid.Health, maxHealth = targetHumanoid.MaxHealth }
end

return applyDamage
