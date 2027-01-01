--!strict

----------------------------------------------------------------------
-- SkillTypes
----------------------------------------------------------------------
-- Pure data types for the unified skill pipeline.
-- No behavior, no context-specific fields. Used by SpellRegistry,
-- BossConfig, SkillEffects, SkillDelivery, SpellExecutor,
-- and BossStates.
----------------------------------------------------------------------

export type EffectSpec = {
	kind: string,       -- "damage" | "heal" | "freeze" | "chill" | "burn" | "knockup" | "shield" | "buff" | "shove"
	-- True: this effect does not land on a target whose shield took all of the
	-- same skill's damage. Any damage that gets through lets it land in full,
	-- and a skill that deals no damage is never stopped by it. Holds for every
	-- delivery (SkillDelivery applies it), and for no effect that omits it.
	stoppedByShield: boolean?,
	[string]: any,      -- free-form params per kind
}

-- Which of the two runs of a cast this is.
--
-- The caster's client runs the whole pipeline and then the server runs it
-- again (see wiki/design/client-server-boundary.md). Both runs reach the
-- same handlers, so a handler that needs to know which one it is has had
-- to re-derive it from RunService:IsServer(), or from "is the source a
-- player character". This field says it outright, set once at the entry
-- point instead of inferred at each branch.
--
--   "authoritative" — the run whose results are real. Owns hit detection,
--                     damage, and every status write. Server today.
--   "predicted"     — the caster's local run, for immediate feedback.
--                     May only write things that client already owns.
--
-- SkillDelivery reads it: a predicted run spawns no projectile, deals no
-- damage and places nothing in the world.
export type DeliveryMode = "authoritative" | "predicted"

-- Which of the two runs of a cast this is, and who — if anyone — already
-- ran it as a prediction.
--
-- `predictedBy` is only meaningful on an authoritative run: it is the
-- UserId of the client whose predicted run already drew this cast's
-- cosmetics on the frame it fired, so the broadcast has to skip them or
-- they see two of everything. It is nil when nothing predicted this cast
-- — boss fire, NPC fire, anything the server originates. A predicted run
-- never carries one, because it *is* the prediction.
--
-- This is a fact, not an inference. The authoritative run learns it from
-- the remote it was woken by (SpellCastService knows which player fired,
-- and SpellMenuGui only relays a cast its predicted run already accepted),
-- rather than guessing from "is the source a player character".
export type RunContext = {
	mode: DeliveryMode,
	predictedBy: number?,
}

export type DeliveryCtx = {
	origin: CFrame,         -- where the delivery starts from
	target: any?,           -- Humanoid | Model | BasePart | Vector3 | nil
	aoeCenter: Vector3?,    -- override for AoE center; defaults to origin.Position
	source: Instance?,      -- the caster (Humanoid parent Model or Boss Model)
	mode: DeliveryMode,     -- authoritative run, or the caster's predicted one
	predictedBy: number?,   -- UserId that already drew this locally; see RunContext
	tier: number?,          -- the spell tier, for tier-keyed impact cues (Inferno's T3
	                        -- eruption); nil for boss/NPC skills, which have none
	color: string?,         -- the spell colour, for the same cues; nil for boss/NPC skills
	onComplete: (() -> ())?, -- called when the delivery fully resolves (async attacks)
}

export type DeliveryKind = "instant" | "projectile" | "aoe" | "world_spawn" | "charging_wall" | "storm" | "plant" | "cloak"
	| "eye_laser" -- boss only: run by Boss/Scripts/BossEyeLaser, not by SkillDelivery

export type SkillSpec = {
	name: string,                       -- "FireballVolley", "GroundSlam", "Firebolt", …
	delivery: DeliveryKind,
	deliveryParams: { [string]: any },  -- handler-specific params
	onImpact: { EffectSpec },           -- effects applied on landing
	maxSelectRange: number?,            -- offered only while the nearest target is at or inside this many studs; nil = offered at any distance
	windupVfx: string?,                 -- telegraph shown during AttackPrep: "aoe_indicator" | "charge_glow"
	windupAnimId: string?,              -- animation asset ID played on the boss during AttackPrep
}

return {}  -- types-only module
