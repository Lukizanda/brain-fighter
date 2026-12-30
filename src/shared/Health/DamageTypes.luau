--!strict

local DamageTypes = {}

DamageTypes.DamageType = {
	Bullet = "Bullet",
	Explosion = "Explosion",
	Melee = "Melee",
	Fall = "Fall",
	Environmental = "Environmental",
	DOT = "DOT",
	Spell = "Spell",
}

DamageTypes.HitZone = {
	Head = "Head",
	Torso = "Torso",
	Limb = "Limb",
}

-- Cause ids for callers that have no skill. A skill's cause is its
-- `SkillSpec.name` ("Firebolt", "GroundSlam"), passed through by
-- SkillDelivery. The kill feed prints the cause verbatim.
DamageTypes.Cause = {
	DeathZone = "death_zone",
	-- HealthService's round-start heal (Phase 6 stage 6): every roster
	-- member goes Active at full health.
	RoundStart = "round_start",
	Unknown = "Unknown",
}

export type DamageRequest = {
	sourcePlayer: Player?,
	targetHumanoid: Humanoid,
	baseDamage: number,
	damageType: string,
	hitZone: string?,
	sourceWeapon: Tool?,
	timestamp: number,
	-- What dealt the damage: a skill name, a `Cause` id, or a weapon
	-- name. Carried onto `DamageResult` so the kill feed can credit it
	-- without inspecting the attacker's equipped Tool.
	cause: string?,
	metadata: { [string]: any }?,
	-- The Model that dealt it (a character or a rig), when the source is
	-- one. Identifies an attacker that is not a Player.
	sourceModel: Model?,
}

export type DamageResult = {
	finalDamage: number,
	absorbed: number,
	-- A shield took the whole hit: something was absorbed and nothing was
	-- left for the body. False when a health floor held part of it instead.
	heldByShield: boolean?,
	wasLethal: boolean,
	hitZone: string?,
	modifiersApplied: { string },
	cause: string?,
	sourceModel: Model?,
}

export type HealRequest = {
	sourcePlayer: Player?,
	targetHumanoid: Humanoid,
	amount: number,
	cause: string?,
}

export type HealResult = {
	healed: number,
	cause: string?,
}

export type RescaleRequest = {
	targetHumanoid: Humanoid?,
	maxHealth: number,
	cause: string?,
}

export type RescaleResult = {
	health: number,
	maxHealth: number,
}

-- The one object allowed to write `Humanoid.Health` outside spawn-init.
-- `applyDamage` implements it on the server and hands it to
-- `SkillEffects.setDamageSink`. There is no client implementation, which
-- is the point: a predicted run has nowhere to put damage.
export type DamageSink = {
	process: (DamageRequest) -> DamageResult?,
	heal: (HealRequest) -> HealResult?,
}

return DamageTypes
