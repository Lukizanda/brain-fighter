--!strict

----------------------------------------------------------------------
-- Skills __tests — interrupt, freeze, shield and buff registries
----------------------------------------------------------------------
-- Smoke tests for the cast-token registry: begin/finish lifecycle,
-- cancelCastsBy, silence/unsilence, and the Phase 5.1 death-cleanup
-- hooks (Humanoid.Died / Destroying purge both registries so a
-- mid-cast death can't leak entries).
--
-- Phase 5.2 adds the defensive layer: the shield absorb pool (granted by
-- Skills, drained by Health's DamageModifierRegistry) and timed stat
-- buffs (the damageAmp on a boss Blizzard froze).
--
-- Run from an MCP/console harness:
--   require(game.ReplicatedStorage.Shared.Skills.__tests).run()
--
-- The Died scenario needs a running simulation (the humanoid state
-- machine doesn't step at edit time) — run during a playtest.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollectionService = game:GetService("CollectionService")
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillBuffs             = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SkillEffects           = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local SkillInterrupt         = require(ReplicatedStorage.Shared.Skills.SkillInterrupt)

-- Died is asynchronous (state machine transition); poll up to this long.
local DIED_TIMEOUT_SEC = 2
local DIED_POLL_SEC = 0.05
-- The place runs deferred signal behavior: Died/Destroying handlers run
-- at the next resumption point, never synchronously. Every post-event
-- assert must poll, briefly, rather than check inline.
local PURGE_TIMEOUT_SEC = 1
-- Two timed shield taps, and how long to wait for either to run out.
local SHORT_TAP_SEC = 0.5
local LONG_TAP_SEC = 1.2
local TAP_TIMEOUT_SEC = 3

local function pollUntil(predicate: () -> boolean, timeoutSec: number): boolean
	local deadline = os.clock() + timeoutSec
	while not predicate() and os.clock() < deadline do
		task.wait(DIED_POLL_SEC)
	end
	return predicate()
end

local M = {}

local function fail(scenario: string, message: string)
	error(string.format("[Skills.__tests] %s — %s", scenario, message), 2)
end

local function makeDummy(): (Model, Humanoid)
	local model = Instance.new("Model")
	model.Name = "SkillInterruptTestDummy"
	local humanoid = Instance.new("Humanoid")
	humanoid.Parent = model
	model.Parent = workspace
	return model, humanoid
end

-- Kill via Health=0. A rig-less dummy never reaches the Dead state (so
-- Died won't fire — verified empirically, even with ChangeState), but
-- the cleanup hooks also watch HealthChanged <= 0, which is
-- rig-independent and is what this exercises. Real character deaths
-- fire both.
local function killDummy(humanoid: Humanoid)
	humanoid.Health = 0
end

function M.run()
	print("[Skills.__tests] starting")

	-- 1. begin → live tokens; cancelCastsBy flips every active token.
	do
		local model, humanoid = makeDummy()
		local t1 = SkillInterrupt.begin(humanoid)
		local t2 = SkillInterrupt.begin(humanoid)
		if t1.cancelled or t2.cancelled then
			fail("cancelCastsBy", "fresh tokens should start live")
		end
		SkillInterrupt.cancelCastsBy(humanoid)
		if not (t1.cancelled and t2.cancelled) then
			fail("cancelCastsBy", "should cancel every active token")
		end
		model:Destroy()
	end
	print("[Skills.__tests] cancelCastsBy ok")

	-- 2. finish removes the token; a later cancel must not flip it.
	do
		local model, humanoid = makeDummy()
		local t = SkillInterrupt.begin(humanoid)
		SkillInterrupt.finish(humanoid, t)
		SkillInterrupt.cancelCastsBy(humanoid)
		if t.cancelled then
			fail("finish", "finished token should be out of cancel's reach")
		end
		model:Destroy()
	end
	print("[Skills.__tests] finish ok")

	-- 3. silence pre-cancels new tokens; unsilence restores.
	do
		local model, humanoid = makeDummy()
		SkillInterrupt.silence(humanoid)
		local silencedToken = SkillInterrupt.begin(humanoid)
		if not silencedToken.cancelled then
			fail("silence", "token started under silence should be born cancelled")
		end
		SkillInterrupt.unsilence(humanoid)
		local liveToken = SkillInterrupt.begin(humanoid)
		if liveToken.cancelled then
			fail("silence", "token after unsilence should be live")
		end
		model:Destroy()
	end
	print("[Skills.__tests] silence/unsilence ok")

	-- 4. Destroying purges both registries: active tokens get cancelled
	-- and the silence flag drops (a fresh begin comes back live).
	do
		local model, humanoid = makeDummy()
		local t = SkillInterrupt.begin(humanoid)
		SkillInterrupt.silence(humanoid)
		model:Destroy()
		if not pollUntil(function() return t.cancelled end, PURGE_TIMEOUT_SEC) then
			fail("destroying", "active token should be cancelled on Destroying")
		end
		local afterPurge = SkillInterrupt.begin(humanoid)
		if afterPurge.cancelled then
			fail("destroying", "silence flag should be purged on Destroying")
		end
		-- The destroyed humanoid got re-tracked by the probe begin; clear it.
		SkillInterrupt.cancelCastsBy(humanoid)
	end
	print("[Skills.__tests] destroying-purge ok")

	-- 5. Died purges the same way (freeze/death race in a boss fight).
	do
		local model, humanoid = makeDummy()
		local t = SkillInterrupt.begin(humanoid)
		SkillInterrupt.silence(humanoid)
		killDummy(humanoid)
		if not pollUntil(function() return t.cancelled end, DIED_TIMEOUT_SEC) then
			fail("died", "active token should be cancelled on death (Health <= 0)")
		end
		local afterPurge = SkillInterrupt.begin(humanoid)
		if afterPurge.cancelled then
			fail("died", "silence flag should be purged on Died")
		end
		SkillInterrupt.cancelCastsBy(humanoid)
		model:Destroy()
	end
	print("[Skills.__tests] died-purge ok")

	-- 6. Freeze/death race: a humanoid that dies mid-freeze must not
	-- leak its _freezeState entry (the 5.1 [H] fix).
	do
		local model, humanoid = makeDummy()
		local res = SkillEffects.apply({ kind = "freeze", durationSec = 30 } :: any, humanoid)
		if not res.ok then
			fail("freeze-death", "freeze apply should succeed: " .. tostring(res.reason))
		end
		if not SkillEffects.isFrozen(humanoid) then
			fail("freeze-death", "humanoid should be tracked while frozen")
		end
		killDummy(humanoid)
		if not pollUntil(function() return not SkillEffects.isFrozen(humanoid) end, DIED_TIMEOUT_SEC) then
			fail("freeze-death", "freeze state should purge on death (Health <= 0)")
		end
		local afterDeath = SkillInterrupt.begin(humanoid)
		if afterDeath.cancelled then
			fail("freeze-death", "freeze's silence should be purged on Died")
		end
		SkillInterrupt.cancelCastsBy(humanoid)
		model:Destroy()
	end
	print("[Skills.__tests] freeze-death-race ok")

	-- 7. Freeze despawn race: destroying the character mid-freeze purges
	-- synchronously via Humanoid.Destroying.
	do
		local model, humanoid = makeDummy()
		SkillEffects.apply({ kind = "freeze", durationSec = 30 } :: any, humanoid)
		if not SkillEffects.isFrozen(humanoid) then
			fail("freeze-despawn", "humanoid should be tracked while frozen")
		end
		model:Destroy()
		if not pollUntil(function() return not SkillEffects.isFrozen(humanoid) end, PURGE_TIMEOUT_SEC) then
			fail("freeze-despawn", "freeze state should purge on Destroying")
		end
	end
	print("[Skills.__tests] freeze-despawn-race ok")

	-- 8. Shield grants an absorb pool that a spell's damage actually drains
	-- — once. The drain lives in Health's DamageModifierRegistry, reached
	-- through the sink HealthService injects; this is the whole point of
	-- storing the pool as the `_shield` attribute rather than in a
	-- Skills-local table. If Skills and Health ever stop agreeing on where
	-- the pool lives, or a second drain site creeps back in, this is what
	-- notices: 25 into a 40 pool must leave Health untouched and exactly
	-- 15 in the pool.
	do
		local model, humanoid = makeDummy()
		humanoid.MaxHealth = 100
		humanoid.Health = 100
		local granted = SkillEffects.apply({ kind = "shield", amount = 40 } :: any, humanoid)
		if not granted.ok then
			fail("shield-absorb", "shield apply should succeed: " .. tostring(granted.reason))
		end
		if SkillBuffs.getShield(humanoid) ~= 40 then
			fail("shield-absorb", "pool should read 40, got " .. tostring(SkillBuffs.getShield(humanoid)))
		end

		local hit = SkillEffects.apply({ kind = "damage", amount = 25 } :: any, humanoid)
		if not hit.ok then
			fail("shield-absorb", "damage apply should reach the sink: " .. tostring(hit.reason))
		end
		if humanoid.Health ~= 100 then
			fail("shield-absorb", "25 damage into a 40 pool should reach Health as 0, got " .. tostring(100 - humanoid.Health))
		end
		if SkillBuffs.getShield(humanoid) ~= 15 then
			fail("shield-absorb", "pool should be 15 after absorbing 25 exactly once, got " .. tostring(SkillBuffs.getShield(humanoid)))
		end
		model:Destroy()
	end
	print("[Skills.__tests] shield-absorb ok")

	-- 9. Shield stacks additively (Sanctuary layered on Shield) and purges
	-- on death. A pool granted without a duration has no timer, so death
	-- cleanup is the only thing standing between it and an indefinite leak.
	do
		local model, humanoid = makeDummy()
		SkillEffects.apply({ kind = "shield", amount = 40 } :: any, humanoid)
		SkillEffects.apply({ kind = "shield", amount = 40 } :: any, humanoid)
		if SkillBuffs.getShield(humanoid) ~= 80 then
			fail("shield-purge", "two 40 pools should stack to 80, got " .. tostring(SkillBuffs.getShield(humanoid)))
		end
		killDummy(humanoid)
		if not pollUntil(function() return SkillBuffs.getShield(humanoid) == 0 end, DIED_TIMEOUT_SEC) then
			fail("shield-purge", "shield pool should clear on death (Health <= 0)")
		end
		model:Destroy()
	end
	print("[Skills.__tests] shield-purge ok")

	-- 9b. Timed taps add up and run out one by one. Damage comes off the
	-- oldest first, and the part with no clock (Sanctuary) outlives them.
	do
		local model, humanoid = makeDummy()
		humanoid.MaxHealth = 100
		humanoid.Health = 100
		local fadedAt = HealthConstants.SHIELD_FADED_AT_ATTRIBUTE
		local function expectPool(want: number, when: string)
			if not pollUntil(function() return SkillBuffs.getShield(humanoid) == want end, TAP_TIMEOUT_SEC) then
				fail("shield-taps", `{when}: pool should be {want}, got {SkillBuffs.getShield(humanoid)}`)
			end
		end
		local started = os.clock()
		SkillEffects.apply({ kind = "shield", amount = 40 } :: any, humanoid)
		SkillEffects.apply({ kind = "shield", amount = 25, durationSec = SHORT_TAP_SEC } :: any, humanoid)
		SkillEffects.apply({ kind = "shield", amount = 25, durationSec = LONG_TAP_SEC } :: any, humanoid)
		if SkillBuffs.getShield(humanoid) ~= 90 then
			fail("shield-taps", "40 + 25 + 25 should be 90, got " .. tostring(SkillBuffs.getShield(humanoid)))
		end
		-- 10 off the first tap: 15 of it is left to fade.
		SkillEffects.apply({ kind = "damage", amount = 10 } :: any, humanoid)
		if model:GetAttribute(fadedAt) ~= nil then
			fail("shield-taps", "a hit was stamped as a fade")
		end
		expectPool(65, "after the first tap")
		if os.clock() - started < SHORT_TAP_SEC or model:GetAttribute(fadedAt) == nil then
			fail("shield-taps", "the first tap went early, or without its stamp")
		end
		expectPool(40, "after the second tap")
		if humanoid.Health ~= 100 then
			fail("shield-taps", "health was touched")
		end
		model:Destroy()
	end
	print("[Skills.__tests] shield-taps ok")

	-- 10. A damageAmp buff multiplies damage dealt TO the target — Blizzard's
	-- actual payload. Before 5.2 the registry declared the multiplier and
	-- the freeze handler quietly ignored it.
	do
		local model, humanoid = makeDummy()
		humanoid.MaxHealth = 100
		humanoid.Health = 100

		SkillEffects.apply({ kind = "damage", amount = 10 } :: any, humanoid)
		if humanoid.Health ~= 90 then
			fail("damage-amp", "unbuffed 10 damage should leave 90, got " .. tostring(humanoid.Health))
		end

		local buffed = SkillEffects.apply(
			{ kind = "buff", buffKind = "damageAmp", magnitude = 2.0, durationSec = 30 } :: any,
			humanoid
		)
		if not buffed.ok then
			fail("damage-amp", "buff apply should succeed: " .. tostring(buffed.reason))
		end
		SkillEffects.apply({ kind = "damage", amount = 10 } :: any, humanoid)
		if humanoid.Health ~= 70 then
			fail("damage-amp", "2x-amped 10 damage should leave 70, got " .. tostring(humanoid.Health))
		end
		model:Destroy()
	end
	print("[Skills.__tests] damage-amp ok")

	-- 11. Buffs expire. Expiry is lazy (evaluated on read), so this also
	-- covers the read path clearing the entry rather than leaking it.
	do
		local model, humanoid = makeDummy()
		SkillEffects.apply(
			{ kind = "buff", buffKind = "damageAmp", magnitude = 2.0, durationSec = 0.2 } :: any,
			humanoid
		)
		if not SkillBuffs.hasBuff(humanoid, "damageAmp") then
			fail("buff-expiry", "buff should be live immediately after apply")
		end
		if not pollUntil(function() return not SkillBuffs.hasBuff(humanoid, "damageAmp") end, DIED_TIMEOUT_SEC) then
			fail("buff-expiry", "buff should lapse after its duration")
		end
		if SkillBuffs.damageAmp(humanoid) ~= 1.0 then
			fail("buff-expiry", "lapsed buff should read back as 1.0 amp")
		end
		model:Destroy()
	end
	print("[Skills.__tests] buff-expiry ok")

	-- 12. Boss freeze immunity: once a freeze on a Boss-tagged rig ends, a
	-- new freeze is refused (quietly, ok = true) until the window passes;
	-- an untagged rig can be re-frozen at once. UNRUN at authoring time.
	do
		local SHORT_FREEZE_SEC = 0.2
		local IMMUNITY_MARGIN_SEC = 0.3

		local bossModel, bossHumanoid = makeDummy()
		CollectionService:AddTag(bossModel, SkillConstants.BOSS_TAG)
		SkillEffects.apply({ kind = "freeze", durationSec = SHORT_FREEZE_SEC } :: any, bossHumanoid)
		if not SkillEffects.isFrozen(bossHumanoid) then
			fail("boss-immunity", "first freeze on a boss should land")
		end
		if not pollUntil(function() return not SkillEffects.isFrozen(bossHumanoid) end, DIED_TIMEOUT_SEC) then
			fail("boss-immunity", "first freeze should lapse")
		end
		local refused = SkillEffects.apply({ kind = "freeze", durationSec = SHORT_FREEZE_SEC } :: any, bossHumanoid)
		if not refused.ok then
			fail("boss-immunity", "a refused freeze must still report ok")
		end
		if SkillEffects.isFrozen(bossHumanoid) then
			fail("boss-immunity", "a second freeze inside the window should be refused")
		end
		task.wait(SkillConstants.BOSS_FREEZE_IMMUNITY_SEC + IMMUNITY_MARGIN_SEC)
		SkillEffects.apply({ kind = "freeze", durationSec = SHORT_FREEZE_SEC } :: any, bossHumanoid)
		if not SkillEffects.isFrozen(bossHumanoid) then
			fail("boss-immunity", "a freeze after the window should land")
		end
		bossModel:Destroy()

		local plainModel, plainHumanoid = makeDummy()
		SkillEffects.apply({ kind = "freeze", durationSec = SHORT_FREEZE_SEC } :: any, plainHumanoid)
		if not pollUntil(function() return not SkillEffects.isFrozen(plainHumanoid) end, DIED_TIMEOUT_SEC) then
			fail("boss-immunity", "untagged freeze should lapse")
		end
		SkillEffects.apply({ kind = "freeze", durationSec = SHORT_FREEZE_SEC } :: any, plainHumanoid)
		if not SkillEffects.isFrozen(plainHumanoid) then
			fail("boss-immunity", "an untagged rig should be re-freezable at once")
		end
		plainModel:Destroy()
	end
	print("[Skills.__tests] boss-immunity ok")

	print("[Skills.__tests] all scenarios passed")
end

return M
