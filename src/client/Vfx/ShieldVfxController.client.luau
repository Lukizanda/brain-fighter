--!strict

----------------------------------------------------------------------
-- ShieldVfxController
----------------------------------------------------------------------
-- Raises and drops the ShieldVfx bubble on every player character and
-- tagged rig in sight, driven purely by the `_shield` attribute.
--
-- Attribute-driven rather than called from SkillEffects.shield because
-- the *grant* and the *drain* live in different systems: SkillBuffs adds
-- to the pool, and DamageModifierRegistry.shieldModifier subtracts from
-- it inside applyDamage. A start-on-cast hook would have no matching
-- stop-on-absorb hook. The attribute is the one place both sides meet, so
-- watching it gets appear/thin-out/pop for free. The binding itself is
-- CharacterAttributeWatcher's — see its header.
--
-- **Players and tagged rigs.** The pool is granted by selfTarget spells, so
-- the only rig that can hold one is the duel bot, which casts them. The two
-- places that test a shot against the shell must cover the same holders:
-- SkillDelivery on the server scans `Hittables` (rigs included), and
-- WorldVfxController's `shieldedRoots` scans players and the duel bot. A
-- boss that gained a shield would have to be added to the latter.
--
-- This controller also owns the one gameplay number the drawing needs —
-- the shell diameter. ShieldVfx no longer reads SkillBuffs itself, so the
-- bubble and the sphere that actually stops projectiles cannot drift apart
-- while leaving the Vfx layer independent of the Skills layer.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterAttributeWatcher = require(ReplicatedStorage.Shared.Vfx.CharacterAttributeWatcher)
local HealthConstants = require(ReplicatedStorage.Shared.Health.HealthConstants)
local Logger          = require(ReplicatedStorage.Shared.Core.Logger)
local ShieldVfx       = require(ReplicatedStorage.Shared.Vfx.StatusVisuals.ShieldVfx)
local SkillBuffs      = require(ReplicatedStorage.Shared.Skills.SkillBuffs)
local SpellRegistry   = require(ReplicatedStorage.Shared.SpellRegistry)

local log = Logger.new("ShieldVfxController")

local SHIELD_ATTRIBUTE = HealthConstants.SHIELD_ATTRIBUTE

-- The gameplay shell, drawn at its true size. `SkillBuffs.SHELL_RADIUS_STUDS`
-- is what SkillDelivery measures a deflection against.
local SHELL_DIAMETER_STUDS = SkillBuffs.SHELL_RADIUS_STUDS * 2

-- The fade stamp last seen on each character: a new one means the change now
-- being read is a tap running out of time, not a hit.
local seenFade: { [Model]: number } = setmetatable({}, { __mode = "k" }) :: any

local function justFaded(character: Model, initial: boolean): boolean
	local stamp = character:GetAttribute(HealthConstants.SHIELD_FADED_AT_ATTRIBUTE)
	if typeof(stamp) ~= "number" or stamp == seenFade[character] then
		return false
	end
	seenFade[character] = stamp :: number
	return not initial
end

local function readPool(character: Model): number
	local value = character:GetAttribute(SHIELD_ATTRIBUTE)
	return if typeof(value) == "number" then value :: number else 0
end

local watcher = CharacterAttributeWatcher.new({
	label              = "ShieldVfxController",
	attributes         = { SHIELD_ATTRIBUTE },
	includeTaggedRigs  = true,
	includeLocalPlayer = true,

	handlers = {
		onRefresh = function(character: Model, humanoid: Humanoid, initial: boolean)
			local pool = readPool(character)
			local faded = justFaded(character, initial)
			if pool > 0 then
				-- Faint on our own character only: we aim at letter
				-- blocks out through it.
				local own = character == Players.LocalPlayer.Character
				local strength = pool / SpellRegistry.SHIELD_TAP_ABSORB
				ShieldVfx.update(character, strength, SHELL_DIAMETER_STUDS, own, faded)
			elseif ShieldVfx.isActive(character) and humanoid.Health > 0 and not faded then
				-- Separates the ways a pool reaches zero. Damage draining
				-- it is a break the player should see and hear; SkillBuffs
				-- clearing it on death is bookkeeping, and popping a bubble
				-- over a corpse reads as a reward. Time running out stopped
				-- nothing, so it goes quietly too.
				ShieldVfx.shatter(character)
			else
				-- Nothing was up, it faded, or the holder is dead — quiet teardown.
				ShieldVfx.stop(character)
			end
		end,

		-- The bubble is cosmetic-only, so it can outlive its holder in ways
		-- the pool itself cannot: SkillBuffs clears the attribute on death,
		-- but a character destroyed outright never fires that change.
		onDetach = function(character: Model, _humanoid: Humanoid)
			ShieldVfx.stop(character)
		end,

		onDied = function(character: Model, _humanoid: Humanoid)
			ShieldVfx.stop(character)
		end,
	},
})

watcher:enable()

-- Rojo replaces this script on every sync; see FreezeVfxController.
script.Destroying:Connect(function()
	watcher:destroy()
end)

log:info("ready")
