--!strict

----------------------------------------------------------------------
-- SpellCastValidation
----------------------------------------------------------------------
-- Trust checks for the SpellCastServer remote, split out of the service
-- so the Hardening suite can exercise them without a live remote fire.
-- Each check returns (value/ok, reason); the reason is logged and sent to
-- the casting client.
--
-- What these DO cover: the spell is one the registry actually defines,
-- the caster is a living character, and the target is a living Model in
-- the caster's arena, inside the range the client's auto-targeter could
-- have locked (TargetRules is the shared rule).
--
-- What they do NOT cover: whether the caster could afford the spell.
-- CastPipeline asks EnergyLedger that, from the blocks and words the
-- server itself validated — see wiki/systems/SpellCastService.md § Trust
-- model.
----------------------------------------------------------------------

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SpellRegistry = require(ReplicatedStorage.Shared.SpellRegistry)
local Hittables = require(ReplicatedStorage.Shared.Skills.Hittables)
local LineOfSight = require(ReplicatedStorage.Shared.Skills.LineOfSight)
local PlaceSpot = require(ReplicatedStorage.Shared.Skills.PlaceSpot)
local Plants = require(ReplicatedStorage.Shared.Skills.Plants)
local SkillConstants = require(ReplicatedStorage.Shared.Skills.SkillConstants)
local TargetRules = require(ReplicatedStorage.Shared.Skills.TargetRules)
local SpellCastConstants = require(script.Parent.SpellCastConstants)
local SessionRegistry = require(script.Parent.Parent.GameMode.Scripts.SessionRegistry)

local TypeValidation = script.Parent.Parent.Utility.TypeValidation
local validateInstance = require(TypeValidation.validateInstance)
local validateNumber = require(TypeValidation.validateNumber)
local validateVector3 = require(TypeValidation.validateVector3)

local SpellCastValidation = {}

-- How `mayTarget` finds a character's player and a player's session. A
-- table so a test can stand rigs in for players; nothing else writes it.
SpellCastValidation.lookups = {
	playerOf = function(model: Model): any
		return Players:GetPlayerFromCharacter(model)
	end,
	sessionOf = function(player: any): any
		return SessionRegistry.forPlayer(player)
	end,
}

-- May `caster` target this rig at all, by `TargetRules` (the rule the client's
-- picker uses)? Two players are judged by the session registry; any other
-- pairing (an NPC, a boss, a dummy, the bot's casts) by the arena each rig is
-- in, as the damage path reads it. A turret plant is a target only for the
-- rival of whoever planted it (`Plants.mayTarget`). True for oneself, and for a payload that is
-- not a Model, which `checkTarget` judges.
function SpellCastValidation.mayTarget(caster: Model, target: any): (boolean, string?)
	if typeof(target) ~= "Instance" or not target:IsA("Model") or target == caster then
		return true, nil
	end
	if Plants.markerOf(target) then
		if Plants.mayTarget(caster, Hittables.arenaOfSource(caster), target) then
			return true, nil
		end
		return false, SpellCastConstants.PLANT_TARGET_REFUSAL_REASON
	end
	local lookups = SpellCastValidation.lookups
	local casterPlayer = lookups.playerOf(caster)
	local targetPlayer = lookups.playerOf(target)
	if not casterPlayer or not targetPlayer then
		if TargetRules.mayTarget(Hittables.arenaOfSource(caster), Hittables.arenaOfSource(target), false, false) then
			return true, nil
		end
		return false, SkillConstants.ARENA_REFUSAL_REASON
	end
	local casterSession = lookups.sessionOf(casterPlayer)
	local targetSession = lookups.sessionOf(targetPlayer)
	if casterSession and targetSession and TargetRules.mayTarget(
		casterSession:getArenaId(),
		targetSession:getArenaId(),
		true,
		casterSession:getMode().getConfig().allowsPvP == true
	) then
		return true, nil
	end
	return false, SpellCastConstants.PLAYER_TARGET_REFUSAL_REASON
end

-- Resolve (color, tier) to a registry Spec, or nil + reason.
--
-- The type guards run before the registry call rather than leaning on
-- the pcall alone: getSpell's asserts assume string/number arguments,
-- so a table color reaches string.format inside the error path. Guard
-- first, then pcall as the backstop for any tier the roster leaves
-- undefined (green and blue stop at T3 while red has a T4).
function SpellCastValidation.resolveSpec(color: any, tier: any): (SpellRegistry.Spec?, string?)
	if typeof(color) ~= "string" then
		return nil, string.format("color is %s, expected string", typeof(color))
	end
	if not validateNumber(tier) then
		-- validateNumber rejects NaN as well as the wrong type, and NaN
		-- still reports typeof "number" — say which it was, or the log
		-- reads "tier is number, expected number".
		if typeof(tier) == "number" then
			return nil, "tier is NaN"
		end
		return nil, string.format("tier is %s, expected number", typeof(tier))
	end

	local ok, specOrErr = pcall(SpellRegistry.getSpell, color :: any, tier)
	if not ok then
		return nil, string.format("unknown spell %s/%s", color, tostring(tier))
	end

	local spec = specOrErr :: SpellRegistry.Spec?
	if spec == nil then
		-- getSpell accepts the tier range but the per-color table can be
		-- shorter than NUM_TIERS, so a valid-looking tier can still miss.
		return nil, string.format("no spell defined at %s/%s", color, tostring(tier))
	end

	return spec, nil
end

-- Is the caster a living character that can legitimately cast?
function SpellCastValidation.checkCaster(character: any): (Model?, string?)
	if not validateInstance(character, "Model") then
		return nil, "caster is not a Model"
	end
	local model = character :: Model

	if not model:IsDescendantOf(workspace) then
		return nil, "caster not in workspace"
	end

	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil, "caster has no Humanoid"
	end
	if humanoid.Health <= 0 then
		return nil, SkillConstants.DEAD_CASTER_REFUSAL_REASON
	end

	return model, nil
end

-- Is `target` something this caster could legitimately have locked?
-- Returns the Model on success.
--
-- Liveness is deliberately NOT checked here. A target dying or
-- despawning between the client's lock and the server's read is
-- ordinary play, so the service drops that case quietly; everything
-- this function rejects is a payload the client had no business
-- sending, and is worth a log line.
function SpellCastValidation.checkTarget(target: any, caster: Model): (Model?, string?)
	if not validateInstance(target, "Model") then
		return nil, string.format("target is %s, expected Model", typeof(target))
	end
	local model = target :: Model

	if not model:IsDescendantOf(workspace) then
		return nil, "target not in workspace"
	end
	local allowed, arenaReason = SpellCastValidation.mayTarget(caster, model)
	if not allowed then
		return nil, arenaReason
	end

	local casterPos = caster:GetPivot().Position
	local targetPos = model:GetPivot().Position
	if not validateVector3(casterPos) or not validateVector3(targetPos) then
		return nil, "non-finite position"
	end

	local distance = (targetPos - casterPos).Magnitude
	if distance > SpellCastConstants.MAX_TARGET_DISTANCE_STUDS then
		return nil, SkillConstants.OUT_OF_RANGE_REFUSAL_REASON
	end

	return model, nil
end

-- May `spec` be released at `target` as far as sight goes? False only
-- for an instant spell at a living, otherwise valid target that the caster
-- cannot see. Every other payload passes here and is judged by the checks
-- above, so their order and replies do not change.
function SpellCastValidation.checkSight(spec: SpellRegistry.Spec, caster: Model, target: any): boolean
	if target == nil or not LineOfSight.requiresSight(spec) then
		return true
	end
	local model = SpellCastValidation.checkTarget(target, caster)
	local humanoid = model and model:FindFirstChildOfClass("Humanoid")
	if not model or not humanoid or humanoid.Health <= 0 then
		return true
	end
	return LineOfSight.canSee(caster, model)
end

-- The floor a placed spell goes on at the spot this caster sent, or nil and
-- why not. The caster has moved since their client judged it, so the reach is
-- a little longer here.
function SpellCastValidation.checkSpot(spec: SpellRegistry.Spec, caster: Model, spot: any): (Vector3?, string?)
	local reach = if spec.placeNearStuds then PlaceSpot.pickReach(spec.placeNearStuds) else spec.placeAheadStuds
	if not reach or not validateVector3(spot) then
		return nil, SkillConstants.NO_ROOM_REFUSAL_REASON
	end
	return PlaceSpot.find(caster, spot, reach + SpellCastConstants.SPOT_REACH_SLACK_STUDS)
end

-- The tier a ChargeState payload names: a whole number from 0 (not yet T1, or
-- a cancel) to the top tier of `color`, or of any colour when `color` is nil
-- (the "end" phase names none). Nil for anything else, NaN and infinity
-- included.
function SpellCastValidation.chargeTier(color: SpellRegistry.Color?, tier: any): number?
	if not validateNumber(tier) then
		return nil
	end
	local n = tier :: number
	local top = if color then SpellRegistry.tierCount(color) else SpellRegistry.NUM_TIERS
	if n ~= math.floor(n) or n < 0 or n > top then
		return nil
	end
	return n
end

return SpellCastValidation
