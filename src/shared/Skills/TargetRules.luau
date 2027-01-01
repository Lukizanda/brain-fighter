--!strict

----------------------------------------------------------------------
-- TargetRules
----------------------------------------------------------------------
-- Who may be a cast's target, as far as arenas and PvP go. `AutoTarget` (the
-- client's pick) and `SpellCastValidation` (the server's check) both ask here,
-- so the client never offers a target the server refuses
-- (wiki/concepts/ClientServerPredictionParity.md).
--
-- Pure: the callers say which arena each side is in. For a rig that is
-- `Hittables.arenaOfSource`, the reading the damage path uses.
----------------------------------------------------------------------

local TargetRules = {}

-- Same arena always; and between two players, only where the arena's mode
-- has `allowsPvP`.
function TargetRules.mayTarget(
	casterArenaId: string?,
	targetArenaId: string?,
	bothPlayers: boolean,
	allowsPvP: boolean
): boolean
	if casterArenaId == nil or casterArenaId ~= targetArenaId then
		return false
	end
	return not bothPlayers or allowsPvP
end

-- A turret plant is a target only in a duel, and only the rival's: one that is
-- not your own there. Outside a duel only a boss's attacks meet one: `plantBlocks`.
function TargetRules.mayTargetPlant(
	casterArenaId: string?,
	plantArenaId: string?,
	isOwn: boolean,
	inDuel: boolean
): boolean
	return inDuel and not isOwn and casterArenaId ~= nil and casterArenaId == plantArenaId
end

-- Does a plant stand in the way of this attacker's attacks, as a wall would?
-- Every plant does for the boss of its arena, and for nobody else.
function TargetRules.plantBlocks(attackerArenaId: string?, plantArenaId: string?, attackerIsBoss: boolean): boolean
	return attackerIsBoss and attackerArenaId ~= nil and attackerArenaId == plantArenaId
end

return TargetRules
