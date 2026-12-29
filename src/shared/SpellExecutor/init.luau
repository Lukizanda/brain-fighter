--!strict

----------------------------------------------------------------------
-- SpellExecutor
----------------------------------------------------------------------
-- Resolves the caster's origin CFrame and dispatches to
-- SkillDelivery.deliver, with the duel version of the skill when the
-- caster is in a duel (SpellRegistry.forCaster).
--
-- All spell effect logic now lives in SkillEffects (damage, heal,
-- freeze, chill, knockup, shield, buff). All delivery logic lives in
-- SkillDelivery (instant, projectile, aoe, world_spawn). This
-- module is a thin adapter: origin resolution + ctx construction.
--
-- `target` is legitimately nil for self-buffs and placement spells; the
-- effect handlers fall back to ctx.source and world_spawn places
-- relative to the caster.
--
-- Origin resolution order:
--   1. Attachment named "Tip" on the active Tool's Handle
--   2. Handle CFrame if no Tip attachment
--   3. HumanoidRootPart CFrame as final fallback
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SkillConstants   = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local SkillDelivery    = require(ReplicatedStorage.Shared.Skills.SkillDelivery)
local SkillEffects     = require(ReplicatedStorage.Shared.Skills.SkillEffects)
local SkillTypes       = require(ReplicatedStorage.Shared.Skills.SkillTypes)
local SkillVisuals     = require(ReplicatedStorage.Shared.Skills.SkillVisuals)
local SpellRegistry    = require(ReplicatedStorage.Shared.SpellRegistry)

export type CastResult = SkillDelivery.Result

----------------------------------------------------------------------
-- Origin resolution
----------------------------------------------------------------------

local function resolveSpellOrigin(caster: Humanoid | Model): CFrame
	local character: Model?
	if typeof(caster) == "Instance" then
		local inst = caster :: Instance
		if inst:IsA("Humanoid") then
			character = (inst :: Humanoid).Parent :: Model?
		elseif inst:IsA("Model") then
			character = inst :: Model
		end
	end
	if not character then return CFrame.new() end

	local tool = character:FindFirstChildOfClass("Tool")
	if tool then
		local handle = tool:FindFirstChild("Handle")
		if handle then
			local tip = handle:FindFirstChild("Tip")
			if tip and tip:IsA("Attachment") then
				return (tip :: Attachment).WorldCFrame
			end
			if handle:IsA("BasePart") then
				return (handle :: BasePart).CFrame
			end
		end
	end

	local hrp = character:FindFirstChild("HumanoidRootPart")
	return hrp and (hrp :: BasePart).CFrame or CFrame.new()
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

local SpellExecutor = {}

-- Resolve the caster Model the same way `cast` does, so a precondition
-- check and the cast it guards agree about what the source is.
local function resolveSource(caster: Humanoid | Model): Instance?
	if typeof(caster) ~= "Instance" then return nil end
	local inst = caster :: Instance
	return if inst:IsA("Humanoid") then (inst :: Humanoid).Parent :: Instance? else inst
end

-- The caster's HumanoidRootPart — where the cast cue hangs. Long-lived
-- and already replicated, which is what makes it safe to name in a
-- broadcast (see VfxBroadcast.playOn).
local function resolveCasterRoot(source: Instance?): BasePart?
	if not source or not source:IsA("Model") then return nil end
	local hrp = (source :: Model):FindFirstChild("HumanoidRootPart")
	return if hrp and hrp:IsA("BasePart") then hrp :: BasePart else nil
end

-- Is the caster too frozen to cast this? A frozen caster may cast only the
-- colour that melts it. Reads the replicated flag, not the server's
-- registry, so the casting client and the server ask the same question.
function SpellExecutor.isHeldByFreeze(spec: SpellRegistry.Spec, caster: Humanoid | Model): boolean
	if spec.color == SkillConstants.MELT_COLOR then return false end
	local source = resolveSource(caster)
	return source ~= nil and source:GetAttribute(SkillConstants.FROZEN_ATTRIBUTE) == true
end

-- "Would this cast be refused?", without casting it.
--
-- Lets CastAction decide before it drains rather than after. Pure — no
-- state is read that a cast would change, and nothing is written — so it
-- is safe to call from anywhere, including a predicted run.
function SpellExecutor.canCast(
	spec: SpellRegistry.Spec,
	caster: Humanoid | Model,
	target: Humanoid | Model | Vector3 | nil
): CastResult
	if SpellExecutor.isHeldByFreeze(spec, caster) then
		return { ok = false, reason = SkillConstants.FROZEN_REFUSAL_REASON }
	end
	local chosen = SpellRegistry.forCaster(spec, caster)
	return SkillDelivery.canDeliver(chosen.skill, target, resolveSource(caster))
end

-- `run` is required rather than defaulted. A default would mean a new call
-- site silently picks a side, which is the exact ad-hoc-ness it exists to
-- remove — the caller always knows which run it is starting, so it says
-- so. It is a table rather than positional arguments because its two
-- fields constrain each other: only an authoritative run can have been
-- predicted by someone. See wiki/design/client-server-boundary.md.
function SpellExecutor.cast(
	spec: SpellRegistry.Spec,
	caster: Humanoid | Model,
	target: Humanoid | Model | Vector3 | nil,
	run: SkillTypes.RunContext
): CastResult
	local origin = resolveSpellOrigin(caster)

	local source = resolveSource(caster)

	local ctx: SkillTypes.DeliveryCtx = {
		origin = origin,
		target = target,
		source = source,
		mode = run.mode,
		predictedBy = run.predictedBy,
		tier = spec.tier,
		color = spec.color,
	}

	-- Casting red thaws the caster. Before the delivery, which would
	-- otherwise find them silenced and launch nothing. On release, not while
	-- charging: a charge is unpaid and the server only relays it for show,
	-- so melting on one would be free.
	if run.mode == "authoritative" and spec.color == SkillConstants.MELT_COLOR then
		SkillEffects.melt(source)
	end

	-- The cast cue, raised once by the authoritative run for every client.
	-- `predictedBy` names the one client that already drew it — its
	-- VfxController fired off `SpellResolved` on the frame it cast — so
	-- the broadcast skips them and they see it exactly once. It is the
	-- only cue that carries the exclusion: the prediction layer draws
	-- nothing at the target, so impact cues go to everyone (Q9(a)).
	if run.mode == "authoritative" then
		local root = resolveCasterRoot(source)
		if root then
			SkillVisuals.spawnCastCue(spec.color, spec.tier, root, run.predictedBy)
		end
	end

	return SkillDelivery.deliver(SpellRegistry.forCaster(spec, caster).skill, ctx)
end

return SpellExecutor
