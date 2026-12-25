--!strict

----------------------------------------------------------------------
-- FreezeVfxController
----------------------------------------------------------------------
-- Raises and drops the ice on every frozen or chilled rig, driven purely by
-- the `_frozen` and `_chilled` character attributes, and plays the melt when
-- `_meltedAt` changes.
--
-- The binding — which rigs, both exits, the first read for a late joiner
-- — is CharacterAttributeWatcher's; read its header for why a replicated
-- attribute beats a broadcast for a *persistent* status. All that is left
-- here is the handler pair.
--
-- Why it exists at all: `SkillEffects.handlers.freeze` ran on both VMs,
-- and used to call `FreezeVfx.start` directly. A player-cast freeze
-- therefore built shards twice — once on the server, replicating down,
-- and once locally on the caster — welded to the same limbs. Moving the
-- drawing here leaves exactly one owner.
--
-- Watches tagged rigs as well as players: freeze is aimed at the boss
-- more often than at anything else.
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterAttributeWatcher = require(ReplicatedStorage.Shared.Vfx.CharacterAttributeWatcher)
local FreezeVfx      = require(ReplicatedStorage.Shared.Vfx.StatusVisuals.FreezeVfx)
local Logger         = require(ReplicatedStorage.Shared.Core.Logger)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local spawnEffect    = require(ReplicatedStorage.Shared.Vfx.spawnEffect)
local VfxConfig      = require(ReplicatedStorage.Shared.Vfx.VfxConfig)

local log = Logger.new("FreezeVfxController")

local FROZEN_ATTRIBUTE    = SkillConstants.FROZEN_ATTRIBUTE
local CHILLED_ATTRIBUTE   = SkillConstants.CHILLED_ATTRIBUTE
local MELTED_AT_ATTRIBUTE = SkillConstants.MELTED_AT_ATTRIBUTE

local MELT_EFFECT_ID = "status_melt"

-- The melt stamp last seen on each rig, so one melt is drawn once and a
-- stamp already there when the rig is first seen is not drawn at all.
local _meltSeen: { [Model]: any } = {}

local function playMelt(rig: Model, humanoid: Humanoid)
	FreezeVfx.stop(humanoid, true)
	local root = rig:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		spawnEffect(VfxConfig.EFFECTS[MELT_EFFECT_ID], root)
	end
end

local watcher = CharacterAttributeWatcher.new({
	label              = "FreezeVfxController",
	attributes         = { FROZEN_ATTRIBUTE, CHILLED_ATTRIBUTE, MELTED_AT_ATTRIBUTE },
	includeTaggedRigs  = true,
	includeLocalPlayer = true,

	handlers = {
		onRefresh = function(rig: Model, humanoid: Humanoid, initial: boolean)
			local meltedAt = rig:GetAttribute(MELTED_AT_ATTRIBUTE)
			local melted = not initial and meltedAt ~= _meltSeen[rig]
			_meltSeen[rig] = meltedAt
			if melted then
				playMelt(rig, humanoid)
			end

			-- The state itself is level-triggered: a first read and a change
			-- are the same thing. A freeze is drawn over a chill.
			if rig:GetAttribute(FROZEN_ATTRIBUTE) == true then
				FreezeVfx.start(humanoid, "frozen")
			elseif rig:GetAttribute(CHILLED_ATTRIBUTE) == true then
				FreezeVfx.start(humanoid, "chilled")
			else
				FreezeVfx.stop(humanoid)
			end
		end,

		-- The shards are parented to workspace and welded to limbs, so they
		-- outlive their rig unless something takes them off it.
		onDetach = function(rig: Model, humanoid: Humanoid)
			_meltSeen[rig] = nil
			FreezeVfx.stop(humanoid)
		end,

		onDied = function(_rig: Model, humanoid: Humanoid)
			FreezeVfx.stop(humanoid)
		end,
	},
})

watcher:enable()

-- Rojo replaces this script on every sync. Without this, each replacement
-- strands the previous copy's connections and leaves its welded shards in
-- the world with nothing left that knows how to remove them.
script.Destroying:Connect(function()
	watcher:destroy()
end)

log:info("ready")
