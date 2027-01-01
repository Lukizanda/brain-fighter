--!strict

----------------------------------------------------------------------
-- BossTypes
----------------------------------------------------------------------
-- BossBlackboard is a structural superset of NPCTypes.Blackboard.
-- All NPCTypes.Blackboard fields are present so Perception.update()
-- and StateMachine.tick() accept it without changes (cast at call site).
----------------------------------------------------------------------

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SkillTypes        = require(ReplicatedStorage.Shared.Skills.SkillTypes)

export type PhaseSpec = {
	index: number,
	hpFraction: number,
	-- Seconds the boss rests between the end of one attack and the start of the
	-- next one's warning.
	attackCooldown: number,
	-- The same after one attack in particular, keyed by attack name including
	-- "BombLob"; an attack not listed rests attackCooldown.
	attackCooldownAfter: { [string]: number }?,
	walkSpeed: number,
	bodyColor: Color3,
	availableAttacks: { string },
}

-- What BossStates needs of the boss's scramble bomb (implemented by BossBombs).
export type BombLobber = {
	-- Call once for every attack that would have been a FireballVolley;
	-- true when this one is a lob instead.
	replacesVolley: (self: any) -> boolean,
	takeBackLob: (self: any) -> (),
	-- Start a lob at `targetPosition`; `onLanded` runs when the puzzle lands.
	-- `targetRoot` is the boss's target, unused by the puzzle (it lands where the
	-- target stood). False (and `onLanded` never runs) when the lob could not
	-- start.
	beginLob: (self: any, targetPosition: Vector3, onLanded: () -> (), targetRoot: BasePart?) -> boolean,
}

export type BossTypeSpec = {
	name: string,
	maxHealth: number,
	bodyScale: number,
	rigName: string?,
	hipHeight: number?,
	-- The animated body built on the rig at spawn (BrainBody.BODY_NAME), in
	-- place of the template's welded parts. Absent = the template as it is.
	-- See wiki/design/boss-movement.md.
	body: string?,
	respawnDelaySec: number,
	-- The boss is asleep when the round starts, and the fight begins this many
	-- seconds later (its story and waking up; BossEntranceConstants has the
	-- beats). Absent or 0 = it spawns awake. Applies to the first spawn of a
	-- cycle only, not to a respawn.
	entranceDelaySec: number?,
	-- The same, when everyone in the arena has already seen this boss wake
	-- since joining the server. Absent = always the full length.
	entranceRepeatSec: number?,
	-- Seconds from the end of the entrance, when players can move, until the
	-- boss begins to act. Absent = at once.
	entranceHeadStartSec: number?,
	detectionRange: number,
	-- The boss may attack a target within this many studs.
	attackRange: number,
	-- Distance at which the boss stops walking toward its target. A type that
	-- omits it stops at attackRange (the old behaviour). Set below attackRange
	-- to let the boss fire from afar while still closing in.
	stopRange: number?,
	attackWindupSec: number,
	-- Per-attack prep (AttackPrep) length, keyed by attack name including
	-- "BombLob"; an attack not listed uses attackWindupSec. Long enough for
	-- the body's tell to read (wiki/design/boss-movement.md, stage 11b).
	attackPrepSec: { [string]: number }?,
	-- Leaping slam (Boss/Scripts/BossLeap): every `leapEveryNthLaser`th EyeLaser
	-- at a target between `leapMinRange` (default 0) and `leapMaxRange` studs
	-- away is a jump to where it stood, delivered as the "LeapSlam" skill. A
	-- type without the numbers or the skill never leaps.
	leapEveryNthLaser: number?,
	leapMinRange: number?,
	leapMaxRange: number?,
	-- When true the boss smoothly rotates toward its target in all non-moving states.
	-- When false (default) facing only happens during AttackPrep (windup telegraph).
	continuousFacing: boolean?,
	-- Hungry brain (Phase 8 stage 9): every `eatIntervalSec` the living boss
	-- picks the nearest eligible letter block within `eatRadius` studs of
	-- itself (horizontal distance, height ignored) and pulls it toward itself
	-- "Lash and yank": it marks the letter and holds it where it is for
	-- `eatMarkSec`, then yanks it to itself over `eatSnapSec` on an ease-in
	-- curve; on arrival (within `eatReach` studs (3D) of the boss's root) the
	-- letter is eaten and the boss heals `eatHealFraction` of its maximum
	-- health. A player can pop the letter at any point first.
	-- A type that leaves out `eatIntervalSec` or `eatRadius`, or sets either
	-- to 0 or less, does not eat at all. One that has both but no positive
	-- `eatMarkSec`, `eatSnapSec` or `eatReach` is a config mistake: it warns
	-- and does not eat. A fraction of 0 or absent still pulls and eats
	-- (pressure without healing).
	eatIntervalSec: number?,
	eatRadius: number?,
	eatMarkSec: number?,
	eatSnapSec: number?,
	-- Legacy: only the fight simulator (src/playtest/Sim/FightSim.luau) reads it;
	-- the live boss's pull is eatMarkSec + eatSnapSec now.
	eatPullSpeed: number?,
	eatReach: number?,
	eatHealFraction: number?,
	-- Scramble bomb as a two-phase puzzle (Boss/Scripts/BossBombs,
	-- wiki/design/scramble-bomb.md). Every
	-- `bombEveryNthAttack`th attack that would have been a FireballVolley (none
	-- while the word ward is up) lobs ONE puzzle at the target: `bombFlightSec`
	-- in the air, landing within `bombLandRadius` studs (horizontal) of where
	-- the target stood. It rests as a scrambled word of
	-- `bombLettersByPhase[phase]` letters (the last entry holds for later
	-- phases) in one of `bombColors`; a player within `bombTapReach` studs of
	-- its centre locks the letters in order, a wrong tap costs
	-- `bombWrongTapPenaltySec` of the timer `bombFuseSecByLetters[letters]`,
	-- and the last letter costs the boss `bombDefuseDamageByLetters[letters]`
	-- of its maximum health. The hint shows `bombHintAfterSec` after landing.
	-- When the timer ends the unlocked letters hatch `bombHatchStaggerSec`
	-- apart into seekers: each chases a player at `bombSeekerSpeed` studs/s,
	-- rising linearly with its age to `bombSeekerSpeedMax` at
	-- `bombSeekerLifetimeSec`, `bombHoverHeight` over the ground beneath it,
	-- with a side slot of `bombSeekerSpacing` studs per slot that shrinks to 0
	-- within `bombSeekerConvergeStuds` of its player. It bursts for
	-- `bombBurstDamage` to every player of the arena within `bombBurstRadius`
	-- studs (horizontal) within `bombSeekerTriggerStuds` of its player, on
	-- world geometry, or when its lifetime ends. A pop within
	-- `bombSeekerTapReach` studs of a seeker only removes it.
	-- `bombEnergyScale` is the share of the word's energy credited for a solved
	-- puzzle (carried to the Economy by BombDefused).
	-- A type that leaves out `bombEveryNthAttack` or any number it needs, or
	-- sets one to 0 or less, never lobs.
	bombEveryNthAttack: number?,
	bombFlightSec: number?,
	bombLandRadius: number?,
	bombFuseSecByLetters: { [number]: number }?,
	bombWrongTapPenaltySec: number?,
	bombHatchStaggerSec: number?,
	bombSeekerSpeed: number?,
	bombSeekerSpeedMax: number?,
	bombSeekerLifetimeSec: number?,
	-- Seconds a freshly hatched seeker hangs still before it chases (optional, 0).
	bombSeekerArmSec: number?,
	-- Degrees a second a seeker can turn (optional; 0 or absent = it tracks
	-- its player exactly). With a limit a late sidestep makes it miss.
	bombSeekerTurnDegPerSec: number?,
	-- The launch (all optional, 0): each seeker of a puzzle starts
	-- `bombSeekerLaunchStaggerSec` after the one before, and rises
	-- `bombSeekerArcHeight` studs in an arc over its first `bombSeekerArcSec`.
	bombSeekerLaunchStaggerSec: number?,
	bombSeekerArcHeight: number?,
	bombSeekerArcSec: number?,
	-- The final approach (all optional; absent = it tracks to the end): within
	-- `bombSeekerCommitStuds` of its player a seeker stops tracking and flies
	-- straight at `bombSeekerDashSpeed` for at most `bombSeekerDashStuds`,
	-- then bursts where it is.
	bombSeekerCommitStuds: number?,
	bombSeekerDashSpeed: number?,
	bombSeekerDashStuds: number?,
	bombSeekerSpacing: number?,
	bombSeekerConvergeStuds: number?,
	bombSeekerTriggerStuds: number?,
	bombHoverHeight: number?,
	bombLettersByPhase: { number }?,
	bombHintAfterSec: number?,
	bombDefuseDamageByLetters: { [number]: number }?,
	-- false = a solved puzzle does not hurt the boss; the word's energy
	-- (`bombEnergyScale`) is the whole reward. Absent or true = it does.
	bombDefuseDamageEnabled: boolean?,
	bombBurstDamage: number?,
	bombBurstRadius: number?,
	bombTapReach: number?,
	-- false = no distance needed to solve a resting puzzle (the ordinary tap
	-- range applies instead). Absent or true = `bombTapReach` applies.
	bombTapReachEnabled: boolean?,
	bombSeekerTapReach: number?,
	bombColors: { string }?,
	bombEnergyScale: number?,
	-- Word ward (Boss/Scripts/BossWard): the boss's health cannot be taken
	-- below `wardAtHpFraction` of its maximum until the ward is broken. The
	-- hit that would cross the line lands on it, `wardLetterCount` letter
	-- blocks (rolled from `wardLetterTable`, each in one of `wardColors`)
	-- appear and circle the boss `wardOrbitRadius` studs out and
	-- `wardOrbitHeight` studs above its root, once round every
	-- `wardOrbitPeriodSec` seconds, and nothing hurts the boss until every one
	-- has been popped. A boss has one ward. What changes afterwards (a faster
	-- boss) is an ordinary entry in `phases` at the same fraction.
	-- A type that leaves out `wardAtHpFraction`, or sets it to 0 or less,
	-- has no ward.
	wardAtHpFraction: number?,
	wardLetterCount: number?,
	wardOrbitRadius: number?,
	wardOrbitHeight: number?,
	wardOrbitPeriodSec: number?,
	wardLetterTable: string?,
	wardColors: { string }?,
	-- Vulnerability windows (Boss/Scripts/BossExposure, stage 11c of
	-- wiki/design/boss-movement.md). After each attack named in
	-- `exposedAfterAttackSec` the boss is stunned (stands still) and exposed
	-- for that many seconds; when its word ward breaks it is exposed for
	-- `exposedOnWardBreakSec`. While exposed every hit on it is multiplied by
	-- `exposedDamageMultiplier` (Health's Vulnerability rule). A type that
	-- leaves out the multiplier, or sets it to 1 or less, has no windows.
	exposedAfterAttackSec: { [string]: number }?,
	exposedOnWardBreakSec: number?,
	exposedDamageMultiplier: number?,
	skills: { [string]: SkillTypes.SkillSpec },
	phases: { PhaseSpec },
}

export type EyeLaser = {
	-- Starts the charge: the sight line follows the target until the lock.
	beginCharge: (self: any, prepSec: number) -> (),
	-- Ignites. `onDone` runs once, when the beam ends for any reason.
	fire: (self: any, onDone: () -> ()) -> (),
	-- Where it points while charging or firing, nil when idle: the boss faces
	-- this, not the nearest player, so the beam never leaves its back.
	aimPoint: (self: any) -> Vector3?,
}

export type Leap = {
	-- A laser has been picked: is it a leap instead? Fixes and publishes where.
	takesLaser: (self: any) -> boolean,
	-- Where it is about to jump, for the boss to face; nil once it has.
	aimPoint: (self: any) -> Vector3?,
	-- Announced, and whoever it was aimed at has died or left.
	isTargetGone: (self: any) -> boolean,
	-- Leaves the ground, to land in `sec`; where the root will be then.
	fly: (self: any, sec: number) -> Vector3?,
	-- Over, or taken back.
	clear: (self: any) -> (),
}

export type BossBlackboard = {
	-- ── NPCTypes.Blackboard fields ─────────────────────────────────
	npc: Model,
	humanoid: Humanoid,
	humanoidRootPart: BasePart,
	nearestPlayer: Player?,
	distanceToNearest: number,
	canSeeTarget: boolean,
	targetHumanoid: Humanoid?,
	targetRootPart: BasePart?,
	perceptionRange: number?,
	currentState: string,
	targetPos: Vector3?,
	currentPath: { Vector3 }?,
	currentWaypointIndex: number,
	moveStartTime: number,
	lastShotTime: number,
	animations: { [string]: AnimationTrack },
	-- ── Boss-specific fields ────────────────────────────────────────
	bossTypeSpec: BossTypeSpec,
	currentPhaseIndex: number,
	currentPhaseSpec: PhaseSpec,
	selectedAttack: string?,
	attackWindupStart: number?,
	attackComplete: boolean,
	cooldownStart: number,
	-- The boss's scramble bomb, nil for a type without the bomb config. The
	-- attack states ask it whether this volley becomes a lob and hand it the
	-- lob; it is a structural type so this shared file need not require the
	-- server module (Boss/Scripts/BossBombs).
	bombs: BombLobber?,
	-- The boss's eye laser, nil for a type without the skill. AttackPrep
	-- begins its charge and Attack fires it. Structural for the same reason.
	eyeLaser: EyeLaser?,
	-- Nil for a type that does not leap (BossLeap).
	leap: Leap?,
	-- Until this os.clock() time the boss is stunned: it stands still and
	-- does not leave Cooldown (wiki/design/boss-movement.md, stage 11c).
	stunnedUntil: number?,
	-- Called with the attack's name when an attack finishes (Attack →
	-- Cooldown). Set by BossController.
	onAttackFinished: ((attack: string) -> ())?,
}

return nil
