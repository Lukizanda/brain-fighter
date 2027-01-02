---
type: system
description: Full boss system — custom non-humanoid rig (BossBrain) on an invisible R15 skeleton, AI state machine, phase scaffolding, two attack types, and client HUD. One boss cycle per arena session, started on RoundStarted and stopped on RoundEnded; HUD remotes, perception and skill targets are all scoped to the BossPoint's arena (Phase 6 stage 3 + refactor chunk 9).
updated: 2027-01-03
---

# Boss

Server-authoritative boss lifecycle: spawn → AI tick → death → respawn. Each boss type specifies its own rig template via `rigName`; the Brain boss uses `BossBrain` — an invisible R15 Patroller skeleton (for Humanoid physics) that carries the professor Brain of the game page: red folded lobes, white eyes, a white mustache and a mortarboard (§ The professor look). State machine: Idle → Patrol → AttackPrep → Attack → Cooldown. Client health HUD at TopCenter.

Supersedes [[systems/BossAdapter]] (Phase 3 static Model). The old `src/server/BossAdapter/` directory no longer exists under `src/` (no `.disabled` copy either).

## Files

### Shared (ReplicatedStorage)

| File | Purpose |
|---|---|
| `src/shared/Boss/BossConfig.luau` | `BOSS_TYPES` registry + `DEFAULT_TYPE`; per-type vitals, phases, and per-skill params |
| `src/shared/Boss/BossLocator.luau` | Where an arena's boss or its `BossPoint` is, for callers outside the domain (SpawnManager) |
| `src/shared/Boss/BossTypes.luau` | `BossBlackboard` + `BossTypeSpec` types; `rigName` and `hipHeight` optional fields |
| `src/shared/Boss/BossConstants.luau` | Boss *behaviour* numbers that hold for every boss — spawn drop height, HP-label offsets, attack origin height, the cooldown fallback. The per-type numbers stay in `BossConfig` (chunk 11) |
| `src/shared/Boss/BossEvents/BossHealthChanged.model.json` | RemoteEvent — fires `(currentHP, maxHP, phaseIndex)` on HP change (throttled 0.1s). Scoped to the BossPoint's arena roster, not `FireAllClients` — see § Broadcast audience |
| `src/shared/Boss/BossEvents/BossPhaseChanged.model.json` | RemoteEvent — fires `phaseIndex` (0 = defeated/no boss). Same scoping |
| `src/shared/Boss/BossEvents/BossPartDestroyed.model.json` | RemoteEvent — scaffold for future destructible-part system |
| `src/shared/Boss/BossEvents/BossDefeated.model.json` | **BindableEvent** (server-only, Phase 6 stage 5) — fires `arenaId` from the Died handler after the two client sentinels. `Modes/PvEBoss` ends its round on it; lives beside the remotes so the mode module never reaches into `ServerScriptService` |

### Server (ServerScriptService)

| File | Purpose |
|---|---|
| `src/server/Boss/BossService.server.luau` | Top-level lifecycle: spawn, Heartbeat tick loop, death, respawn |
| `src/server/Boss/Scripts/BossEntrance.luau` | The sleeping boss and the tell on its BossPoint; who has seen it wake (§ Entrance) |
| `src/server/Boss/Scripts/BossSpawner.luau` | Builds the Boss Model; resolves rig by `typeSpec.rigName` (default: Patroller); applies scale, `hipHeight` override, phase coloring |
| `src/server/Boss/Scripts/BossController.luau` | Per-boss orchestrator: StateMachine + Perception + BossPhaseManager. Owns `BaseWalkSpeed` across phase changes |
| `src/server/Boss/Scripts/BossStates.luau` | Five state definitions passed to `StateMachine.new()`; Attack dispatches via `SkillDelivery.deliver` |
| `src/server/Boss/Scripts/BossLeap.luau` | The leaping slam: counts lasers, picks the landing, flies the root (§ LeapSlam) |
| `src/shared/Boss/LeapPath.luau` | The path of a leap and slam, shared by the server's root and the clients' body |
| `src/server/Boss/Scripts/BossPhaseManager.luau` | Monitors HP thresholds; fires `onPhaseChanged` callback on transition |
| `src/shared/Skills/SkillDelivery.luau` | Delivery handlers (`instant`, `projectile`, `aoe`, `world_spawn`) — boss and player spells share this |
| `src/shared/Skills/SkillEffects.luau` | Effect handlers (`damage`, `heal`, `freeze`, stubs) — all damage application lives here |
| `src/shared/Skills/SkillTypes.luau` | Pure Luau types: `SkillSpec`, `EffectSpec`, `DeliveryCtx` |

### Client (StarterPlayerScripts)

| File | Purpose |
|---|---|
| `src/client/UI/BossWarningGui.client.luau` | The card, sound and pointer for each coming attack (§ Attack warnings) |
| `src/client/Vfx/BossPoses/LeapMotion.luau` | The body's crouch, spring, fall and squash during a leap |
| `src/client/UI/BossDialogueGui.client.luau` | The speech bubble (§ Dialogue) |
| `src/client/Arena/BossDeathScene.client.luau` | The death cutscene: camera and victory card (§ Death) |
| `src/client/Arena/CutsceneStage.luau` | The camera and HUD while a cutscene has them, and giving both back |
| `src/client/Arena/CutsceneSkip.luau` | The Skip button and key (§ Skipping a cutscene) |
| `src/server/Boss/Scripts/SkipBallot.luau`, `src/server/Boss/CutsceneSkipService.server.luau` | Who has asked to skip, and the remote that says so |
| `src/client/Arena/BossIntro.client.luau` | The entrance cutscene: camera, story captions, name card (§ Entrance) |
| `src/client/UI/BossHudGui.client.luau` | Health bar + phase label; owns its own ScreenGui (DisplayOrder 15, IgnoreGuiInset) — not a HudLayoutManager region |

## Boss Model

Built by `BossSpawner` from `ServerStorage.AIWorldData.Rigs.<rigName>`. The Brain boss uses `BossBrain`:

```
Model "Boss"  [tag: "Boss"]
├── HumanoidRootPart (PrimaryPart, Transparency=1)
├── Humanoid (MaxHealth=1500, WalkSpeed from PhaseSpec, HipHeight≈2)
├── [invisible R15 limbs from Patroller clone — drive Humanoid physics]
├── BrainBody    (9×9×9 Ball, colored to phase bodyColor, WeldConstraint to HRP)
├── BrainStem    (2×3×2 Ball, colored to phase bodyColor, WeldConstraint to HRP)
├── LeftEye      (2×2×2 Ball, Neon yellow, KeepColor=true, WeldConstraint to HRP)
├── RightEye     (2×2×2 Ball, Neon yellow, KeepColor=true, WeldConstraint to HRP)
└── BillboardGui (on HRP, his name, small and with no box: the boss bar shows it too; on the Brain 14.5 studs up, standing on its anchor)
```

**The animated body (2026-11-18, [[design/boss-movement]] stage 11a).** The tree above is the Studio template. A type with `body = "Brain"` (the Brain has it) has those four welded parts replaced at spawn by `Shared/Boss/BrainBody.build`, on disk: an invisible `BrainRoot` on a Motor6D from the root part, and on Motor6Ds from it two ellipsoid lobes (a `Sphere` SpecialMesh, hinged at the bottom of the fissure so they can swing open, three darker ridges welded to each), a neon `Core` with a `PointLight` that the closed lobes hide but for a glowing seam, a cerebellum, a stem hinged at its top, two neon eyes with welded pupils and four `Neuron` balls tied to the core by `Beam`s. Every part is massless, non-colliding and non-queryable, so the Humanoid physics and every hit check are unchanged. The Model carries `BossBody = "Brain"` and `Phase`.

- **Who writes what.** The server builds the body and owns its colours: `BossController` sets `Phase` and calls `BrainBody.recolor` on each phase change, so phase 2's Crimson now shows. `client/Vfx/BossPuppet` owns every body joint's `Transform`, which does not replicate, and the mesh `Scale` of the drawn lobes (client-only copies since 2026-12-31, § The professor look): hover bob, breathing, a lean into its travel (pitch and roll from the replicated root velocity), a trailing stem, eyes turned to the nearest player (clamped to 40°), orbiting neurons, a pulsing core light, and on each health drop a spring wobble (squash, tilt, lobes flinching open) with a white `Highlight` flash. While `_frozen` is set every joint holds its pose. Tuning: `Shared/Boss/BossPuppetConstants`.
- Verified 2026-11-18 in a playtest with a boss spawned by `BossSpawner` and moved by hand (no AI): leaning 9.6° at walk speed 6, a 60-damage hit flashed, squashed and flinched, a freeze held the pose and let go; screenshots front and side. Arena suite 48/48 after the spawner change. **Not seen in a real fight**, and the attack tells came later (stages 11b–11d, commit 045a575).

**The professor look (2026-12-29).** The boss now wears the look of the game-page images ([[design/game-page]] § The polished Brain). It replaces the ridges, neon eyes and single flash `Highlight` described above; the joints and their motion are the same.

- **Two halves.** `BrainBody.build` (server) makes only the jointed skeleton: about 16 parts, now in nested Models `Brain` > `Face`, plus invisible `FacePivot` and `CapPivot` joints. Each client adds the look with `client/Vfx/BrainDress`: the lobes and folds, pupils, glints, brows, mustache, cap and tassel. These are welded, massless and cosmetic, and never exist on the server, so hitboxes are as before. Line of sight measures the jointed eyes, which reach about 0.6 stud further forward than the old ones. Use welds for new dress parts, never Motor6Ds: `LineOfSight.bodyBounds` measures jointed parts. Shape and colour numbers: `Shared/Boss/BrainBodyConstants`.
- **Lobes and folds are Blender meshes (2027-01-02, Phase 20 stage 3).** Per lobe a groove floor and two sets of folds (body colour, and `FOLD_LIGHTEN` lighter): 6 meshes, 8,780 triangles, in place of 162 ellipsoids. Source `tools/meshart/props/brain_lobes.py`, asset 116123547947103, ids and centres in `BrainBodyConstants.LEFT_LOBE_MESHES` / `RIGHT_LOBE_MESHES`. They are `SpecialMesh` file meshes, so a squash is still a mesh `Scale` and `Offset` (`BrainDress.scaleLobes`) and never a part resize. `BrainDress.preload` fetches them at client start. The skeleton, joints and hitboxes did not change.
- **Folds have baked shading, coloured in code (2027-01-02).** One grey image (`LOBE_SHADING`, asset 79936293109090) holds only the dark of the creases, and both lobes share it. `BrainDress.setColor` tints it through the mesh's `VertexColor`, because a textured `SpecialMesh` ignores its part's `Color`. So any `bodyColor` works without an upload. `LOBE_MATERIAL` is Plastic: under a texture SmoothPlastic looks wet. To rebake: `python tools/meshart/brain_looks.py`. The core, cerebellum and stem stay flat. Seen in a bot boss round on desktop: idle and laser; phase 2 colour, frozen, split open, burning and a pink body by setting client attributes. Frame time and a phone not measured.
- **Drawn outside the rig (2026-12-31).** The lobes, core, cerebellum, stem, folds and cap are drawn by `BrainShell`, a client-only Model in `Workspace` welded to the skeleton; the skeleton's own copies are hidden. Under a Humanoid, scaling a mesh makes the engine rebuild the whole rig, which cost about 4 ms a frame ([[design/performance-plan]]). The face stays in the rig. Never scale a mesh under the boss. An effect that needs the boss's visible parts calls `Shared/Vfx/BodyShell.partsOf`, not `GetDescendants`.
- **One writer.** `BossPuppet` builds, moves, paints and destroys the dress. The lobe meshes follow a squash through their `Scale` and `Offset`, which costs no physics. The face rides the front of the lobes and the cap their top; the cap sinks onto the core as the lobes open.
- **Colour.** The server writes a `BodyColor` attribute; the client paints the folds from it. Phase 1 is (214, 48, 40), phase 2 Crimson.
- **Outline and flash.** Two `Highlight`s, `BrainShell.Outline` and `Face.Outline`, draw the outline *and* every wash of colour. A hit flash fills both. A pose tint or a burn's glow fills the body only, so the face stays readable. Don't add a `Highlight` on the boss Model: the nested ones hide it ([[reference/roblox-engine]] § Nested Highlights).
- **Costume parts** (cap, brows, mustache, folds) carry the `Costume` attribute; Inferno and Freeze visuals skip them. The lobe under the folds carries the ice and fire for both. Freeze ices only the 24 largest parts.
- **Eyes stand half out of the folds** (`EYE_CENTRE` z -4.8; user, 2026-12-29). At the image model's -4.2 they read as sunk into the brain from the side.
- **Neurons orbit above the cap** (`NEURON_HEIGHT` 7.8; user, 2026-12-29). At eye height they kept covering a white eye.
- **The core light is dimmer** (0.08 to 0.22, was 0.6 to 1.6): it shines through the closed lobes and washed out the red and the white.
- **Exposed eyes track nothing.** They circle straight ahead. They used to follow the letter being eaten with no gaze limit, which rolled the pupils out of sight; hunger keeps running during a stun.
- **Cost** (Studio, automatic quality, measured with the old ellipsoid folds; not re-measured since the meshes): about 10 draw calls and 172k triangles, of which about 105k are the outlines' share; distance does not lower it. Turning the outlines off saved no CPU time (2026-12-31); their GPU cost on a phone is not measured.
- **Seen in a real round:** idle, volley, hit flash, ward, phase 2, death. **Seen only by setting client attributes:** Ground Slam, exposed, burning, frozen. Not seen on a phone.

**KeepColor attribute**: parts with `KeepColor=true` are skipped by BossSpawner's coloring loop and keep their template color. Used for the eyes.

**Custom rigs**: `BossSpawner` skips the ShieldPart/LeftArmCore welded accessories when `typeSpec.rigName` is set — custom rigs define their own visual parts in the template. The BossBrain model lives in `ServerStorage.AIWorldData.Rigs` (Studio-only, not on disk).

Spawn point: `workspace.BossPoint` (BasePart). The boss is placed at Y = bossPoint.Y + bossPoint.Size.Y/2 + 12 so it stands on top of the part rather than inside it.

## Phase System

Phases are a data-driven array per boss type in `BossConfig.BOSS_TYPES[type].phases`. Each entry is:

```lua
type PhaseSpec = {
    index: number,
    hpFraction: number,        -- phase active when HP ≤ fraction of MaxHealth; 1.0 = spawn
    attackCooldown: number,
    attackCooldownAfter: { [string]: number }?, -- a longer rest after this attack
    walkSpeed: number,
    bodyColor: Color3,
    availableAttacks: { string },
}
```

`BossPhaseManager` scans `PHASES[2..N]` each tick and transitions the moment `currentFraction <= PHASES[i].hpFraction`. With one entry, the loop never executes — always phase 1. Add more entries to the `phases` array in `BossConfig.BOSS_TYPES[type]` to activate multi-phase behavior without changing any other file.

**Phases only go forward (2026-11-18).** A boss that heals back over a threshold stays in the phase it reached; the Brain eats letters, and would otherwise drop back to phase 1 half a percent after its ward broke. Test: `phase_only_goes_forward`.

**Current config (the Brain, two phases since 2026-11-18):**

| Index | hpFraction | Attacks | Cooldown | WalkSpeed |
|---|---|---|---|---|
| 1 | 1.0 (spawn) | EyeLaser, GroundSlam | 4.5 s; 5.5 s after a BombLob | 6 |
| 2 | 0.5 (the word ward's line) | EyeLaser, GroundSlam | 4 s | 9 |

`bodyColor` is read at spawn (`BossSpawner`) and, for a boss with an animated body, on every phase change (`BrainBody.recolor`, 2026-11-18), so phase 2's Crimson shows on the Brain.

## State Machine

States defined in `BossStates.luau`, instantiated via `StateMachine.new()` (shared NPC module):

```
Idle ──(player ≤ 160 studs)─────────────→ Patrol
Patrol ──(player ≤ attackRange, 150)────→ AttackPrep
Patrol ──(no player in range)────────────→ Idle
AttackPrep ──(attack prep elapsed: laser 1.5 s, volley 0.8 s, lob 1.2 s, slam 1.0 s, leap 1.6 s)──────→ Attack
Attack ──(attackComplete = true)─────────→ Cooldown
Cooldown ──(timer + player in range)─────→ AttackPrep
Cooldown ──(timer + player out of range)─→ Patrol
Cooldown ──(timer + no player)───────────→ Idle
```

**Facing behavior:** `AttackPrep` always rotates the boss toward its target. When `BossTypeSpec.continuousFacing = true`, the same rotation runs in Idle, Attack, and Cooldown as well. Patrol is excluded — the Humanoid owns facing while the boss walks, and `PatrolState.onEnter` calls `Actions.ReleaseFacing` to hand it back.

Since refactor chunk 11 (2026-09-14) the turning is done by an **`AlignOrientation` on the boss HRP**, not by writing `HumanoidRootPart.CFrame`. The old code lerped the CFrame every tick, which is the case the project rule exists for: the physics solver reasserts its own transform on the next step, so the boss shuddered through every windup instead of turning (audit finding F5). `Actions.FaceTarget` builds the constraint, switches `Humanoid.AutoRotate` off for as long as it holds the rig, and feeds it the goal orientation; the authored 180 °/s survives as the constraint's `MaxAngularVelocity`, read from `NPCConstants.FACE_TURN_RATE_DEGREES`. One owner per property: while the constraint is enabled nothing else steers the boss.

**Walk speed across a phase change.** `BossSpawner` publishes phase 1's `walkSpeed` on the Model as `SkillConstants.BASE_WALK_SPEED_ATTRIBUTE` (`BaseWalkSpeed`), and `BossController` rewrites it on every phase transition. The phase only writes `Humanoid.WalkSpeed` itself when the rig is **not** frozen, because a freeze pins WalkSpeed to 0 and owns it until it lifts. `SkillEffects.purgeFreeze` then restores the *attribute*, read at restore time — so a boss that changes phase mid-freeze thaws at the new phase's speed. Before chunk 11 the phase change thawed the boss early and the freeze put the previous phase's speed back permanently, since nothing writes WalkSpeed again until the next transition.

**Key BossBlackboard fields** (beyond NPCTypes.Blackboard):

| Field | Type | Purpose |
|---|---|---|
| `currentPhaseIndex` | number | Active PHASES index |
| `currentPhaseSpec` | PhaseSpec | Resolved spec for active phase |
| `selectedAttack` | string? | Chosen in AttackPrep.onEnter |
| `attackWindupStart` | number? | os.clock() stamp for windup check |
| `attackComplete` | boolean | Set via `ctx.onComplete` callback fired by SkillDelivery |
| `cooldownStart` | number | os.clock() stamp for cooldown check |
| `destroyedParts` | { [string]: boolean } | Scaffold for future part destruction |

## Attack Types

Implementations live in [[systems/SkillPipeline|SkillDelivery]] (`handlers.projectile`, `handlers.aoe`); boss-specific tuning lives in `BossConfig.BOSS_TYPES[type].skills`. All damage flows through `applyDamage.process` with `sourcePlayer = nil` and `cause = <skill name>` — the same sink every spell uses since 2026-09-08 (`EffectSpec.useApplyDamage` no longer exists; see [[systems/Health]] § One damage path).

### EyeLaser (`delivery = "eye_laser"`, the Brain's ranged attack since 2026-12-31)

A beam from both eyes that chases its player. It replaced the Brain's FireballVolley (user: "powerful eye laser beams that tracks you ... increase the intensity"). It is boss-only and does not go through SkillDelivery: `server/Boss/Scripts/BossEyeLaser` runs it, as BossBombs runs the lob. The maths (chase, hit test) is in `shared/Boss/EyeLaserRules`, which the server, the fight simulator and the tests all use.

- **Charge, 1.5 s.** The aim follows the player, then freezes for the last 0.35 s (`lockSec`): the cue to move.
- **Burn, 3 s.** The aim chases with a top speed that rises from 8 to 30 studs/s and limited acceleration. Every 0.15 s is one hit pass of 5 damage: 20 passes, the volley's total damage and wall wear, so wall health did not change.
- **It lands at the feet.** The aim is 2 studs under the root and the beam is spent there. Aimed at the chest, a shallow beam ran on past its aim and took 20 of 20 from anyone backing away.
- **It holds its player** from the charge until they die or leave. Perception's nearest player changes every frame in co-op. The boss faces the aim, not the nearest player, while it runs.
- **What stops it:** world geometry (1 wear a pass, by `WorldImpact`), a shield's shell (`SHELL_BLOCK_COST` a pass, shelters whoever is behind), a Pootunia (1 of its health a pass, shelters likewise), a freeze, the boss dying. Each ends the attack once and clears the attributes.
- **Computed hits of 20 on open flat ground:** standing 20; running sideways or away from the lock 3, from 0.25 s after ignition 14; doubling back every 0.8 s 4 to 7; running at the boss from 70 studs or more 20.
- **What clients draw.** The model carries `LaserAimAt` (about 20 writes a second), `LaserFiresAt`, `LaserEndsAt` and the two below; nil means no laser. `client/Vfx/BossPoses/EyeLaser` draws everything on its own `PreRender`, not in the pose step, so a frozen or distant boss cannot leave a beam hanging. It casts its own ray from the unposed eyes, where the server's starts.
- **The lob** replaces every second attack in `BossConstants.LOB_REPLACES` (volley or laser). It still winds up as the `FireballVolley` skill, so keep that entry in the Brain's `skills`.
- **The burning beam is drawn from the player you see.** The server sees a runner 4-7 studs behind where their own screen does, so a beam drawn at `LaserAimAt` hit people it did not touch. The server therefore also publishes `LaserTarget` (UserId) and `LaserGap` (aim minus that player's feet, both as the server sees them), and the client draws the aim at that gap from the rendered player, blended in over 0.3 s from ignition (`GAP_BLEND_SEC`) so the locked sight line stays put. Measured on one client: late hits on a runner went from 4.1-5.4 studs away to 1.1-2.3. Hits in the first half second can still look up to about 5 studs off.
- **Sounds**, uploaded 2026-12-31 (`SFX.bossLaser*`). The user picked take F (beam and electric) for charge, fire, hum and end, and burn H (cutting torch) where the beam lands. The hum plays at the boss, the burn at the impact point. Source: `tools/sfx/cues/lane_laser.py`.
- **Seen in a real fight 2026-12-31** (one player, `IslandReview`): 20 hits of 5 standing still, 5 hits running sideways from the lock (caught about 2.4 s in), 10 and 12 when the run started only 0.1 s before ignition (caught about 1.9 s in), none behind a crate; Arena suite 93/93. **Not seen:** a freeze mid-beam, co-op, a phone, real network lag.

### FireballVolley (`delivery = "projectile"`; the Wizard's, and unused by the Brain since 2026-12-31)

Part projectiles in spread. Each is `CanCollide = false` with a `LinearVelocity` constraint — Touched doesn't fire so hit detection is a per-Heartbeat proximity check (`≤ 3 studs`). 0.15 s stagger between projectiles; `attackComplete` set via `ctx.onComplete` after all are in flight. Brain's tuning: `count=20`, `speed=90`, damage `5 HP` (`onImpact = [{kind="damage", amount=5}]`). SFX hooks added 2026-08-04, both Brain and Wizard: `deliveryParams.launchEffectId = "projectile_boss_fireball"` (fired at the muzzle on every client) and `deliveryParams.impactEffectId = "impact_damage"`. Both `VfxConfig.EFFECTS` entries have had synthesized sounds since 2026-11-28 ([[systems/AudioSFX]]). The launch cue was initially hung on `cosmeticEffectId` and was inaudible for two compounding reasons — see [[systems/AudioSFX]] § "Two traps that make a world SFX inaudible"; the short version is that a Sound is a child of its anchor (so the shot's death truncated it) and default 3D rolloff scales a 100-stud-away sound to roughly a tenth volume.

### GroundSlam (`delivery = "aoe"`)

0.8 s windup delay, then AOE within `radius=22` studs. The skill has `maxSelectRange = 18` (named `minRange` until 2026-11-17, although it was always an upper bound), and `AttackPrep` only offers it when the target is at or inside 18 studs (`dist <= maxSelectRange`), so at longer range the boss picks FireballVolley. Spawns a flat Cylinder shockwave visual (Neon yellow, Debris 0.5 s). All humanoids in radius take damage and receive a knockup. `attackComplete` set via `ctx.onComplete` after total cycle. Brain's tuning: `onImpact = [{kind="damage", amount=25}, {kind="knockup", force=60}]` — multi-effect composition. `deliveryParams.cosmeticEffectId = "aoe_boss_groundslam"` (added 2026-08-04) gives the shockwave its sound (its own synthesized `SFX.bossGroundSlam` since 2026-11-28) — was previously silent.

**Almost never seen (investigated 2027-01-01).** It is picked only with a player within 18
studs (`maxSelectRange`), while the boss stops walking at 70 (`stopRange`), letters pop from
200 and spells reach 150, so nothing brings a player that close. In one real round: 0 of 23
attacks with the bots at 47 to 69 studs, 3 of 6 with a character placed at 12. Simulated, 1%
to 10% of fights have one. The attack itself works. The user chose to add the leap below;
this close-range slam stays as it was.

### LeapSlam (`delivery = "aoe"`, 2027-01-01)

Every third EyeLaser (`leapEveryNthLaser = 3`) is a leap to where its target stood, 18 to
100 studs away. It is not in `availableAttacks`: `BossStates` asks `BossLeap:takesLaser()`
after the bomb swap, so it never takes a bomb's turn. With nowhere to land he fires the
laser, and the leap is owed to a later one.

- **Timing:** 1.6 s crouch, 0.8 s flight, then 1.5 s stunned and exposed. Radius 14,
  damage 50, knock-up 60.
- **Target:** the living arena player leapt at longest ago, nearest first.
- **Landing:** under the target, or up to 8 studs away. It needs level floor, room for the
  body, unbroken ground from the boss, and 14 studs from any respawn pad.
- **Ownership:** `BossLeap` picks the landing and is the only mover of the root in the air,
  along `LeapPath`. It publishes `LeapFrom`, `LeapTo`, `LeapFloorY` and `LeapTarget`.
  `Telegraph` draws the body on the same path and `LeapMotion` shapes it. `BossPuppet` keeps
  the health bar over the body through `StudsOffsetWorldSpace`.
- **Cancels:** frozen, or target dead or gone, in the crouch: taken back. Frozen in the air:
  he lands harmlessly. Target lost in the air: the slam still lands. Killed or removed in the
  air: the root goes to the landing and the body falls to it.
- **Balance:** simulated Novices win about 84% (3,000 fights; 80% without leaps). Each leap
  replaces a laser that hurt them more, so at 25 damage they won 87%, above the 75-85% target.

Tests: `boss_leap_slam`, `boss_leap_hits_its_circle` (Arena), `leap_is_one_motion` (client
Boss). **Not verified:** two real players, a phone, and by ear.

**Known limits (code review, 2027-01-01).** Killed in the air, the body slides to the landing
spot rather than dropping where it was. The hit is measured in 3D from the boss's root, so the
very edge of the circle may miss, in the player's favour. Room to land is checked only as the
warning starts, so a Stone Wall raised in the circle meanwhile is untested. No test runs a
leap through a real `BossController`, or checks on a client that the circle is drawn at
`LeapTo`; both were seen in real rounds only.

## Client HUD

`BossHudGui` owns **its own ScreenGui** (DisplayOrder 15, `IgnoreGuiInset = true`), positioned flush at the top where the round timer used to sit. It was moved off HudLayoutManager's TopCenter region — see `wiki/log.md`. Hidden until a boss spawns; [[concepts/HudGate]] gates it as `ArenaOnly` via `.Enabled`.

- **Health bar** — red fill, TweenService 0.25 s Quad animation on `BossHealthChanged`
- **Phase label** — Roman numeral ("Phase I", "Phase II" …) on `BossPhaseChanged`
- **Late-join** — `BossHudSync` (server) sends health, phase and scale to a player whose `ArenaId` changes into a live fight (2026-12-24). The HUD looks nothing up itself: its on-load read of `workspace.Boss` was deleted 2026-12-30
- **Scale** — "×N" beside the name; on growth (`BossGrew`) the bar flashes gold and "+N HP" shows. The bar sits below the round timer strip (`CONTAINER_POSITION` y = 64)

## Broadcast audience (Phase 6 stage 3, 2026-08-20)

`BossHealthChanged` and `BossPhaseChanged` draw `BossHudGui`, so they are
**screen-space**: a player in another arena receiving them gets a boss health
bar over a fight that has no boss in it. Position is irrelevant — it is a GUI.
All six sites now route through [[systems/GameMode]]'s `BroadcastAudience`
instead of `FireAllClients`.

**Which roster?** When this landed the boss was not owned by a session — it
existed in the world, not in a mode — so this was a genuine question rather
than a lookup. It is answered the same way every other arena-bound thing in the
place answers it: `BossPoint` carries the shared `ArenaId` attribute, and the
audience is that arena's roster. Chunk 9 (below) made the boss a per-session
thing after all, and the attribute is still the key: the session's arena id is
the BossPoint's.

```lua
local arenaId = Arena.idOf(bossPoint)          -- per cycle
BroadcastAudience.fire(BossHealthChanged, BroadcastAudience.forArena(arenaId), ...)
```

`Arena.idOf` is read **once per boss cycle**, not per fire — re-reading on
respawn means retagging `BossPoint` takes effect, without doing an attribute
lookup 10× a second on the health path. The *roster* behind that id is still
resolved at every fire, because players join and leave a session while a boss
is alive.

Nothing here has to change when stage 5's `Modes/PvEBoss.luau` takes ownership
of the boss arena: it sets the attribute rather than letting `BossPoint`
inherit `Arena.DEFAULT_ID`. That was the point of using the attribute instead
of threading a session reference through `BossService` — a large refactor for a
seam that stage 5 would immediately redo.

**Boot ordering.** Since chunk 9 the cycle starts from the Default session's
`RoundStarted` (or the boot reconcile against `SessionRegistry.all()`), which
is after the resolver is registered, so the spawn announcement resolves to the
real — empty — Default roster. A player who transfers in after the
boss spawned gets the bar from `BossHudSync`, which resends on arena entry
(`BossHudGui`'s own read of `workspace.Boss` was deleted 2026-12-30).

The boss **windup telegraph** (`VfxBroadcast.telegraph`, now only for a skill with
`windupVfx`) is sent to every client: it is world-space. See [[design/lobby]] § Broadcast audience.

## Arena ownership (refactor chunk 9, 2026-09-10)

One boss cycle per arena session. `BossService` listens to the GameMode
`RoundStarted` / `RoundEnded` BindableEvents — both now carry the session's
`arenaId` as a trailing argument — and keeps a `cycles[arenaId]` table:

- **Start** (`RoundStarted`, or the boot reconcile over `SessionRegistry.all()`
  for a session already Active — the Default round starts during
  `GameModeService`'s boot, before this Script has connected): find the
  `BasePart` named `BossPoint` whose `Arena.idOf` is the arena (the Lobby has
  none, so it gets no boss), spawn, and **stamp the Model with `ArenaId`**.
- **Stop** (`RoundEnded`, `destroy()`): cancel the pending retry/respawn
  `task.delay` thread, disconnect the tick, destroy the controller, fire the
  defeat sentinel (phase 0) to the arena roster so `BossHudGui` clears, destroy
  the Model.
- `disable()` / `enable()` pause and resume every live cycle's tick **and pending
  spawn** (retry, respawn or entrance; 2026-12-30): `enable()` waits out what was
  left. A countdown tell hidden by `disable()` does not come back.
  `destroy()` is bound to `game:BindToClose`.

**A boss that spawns broken** (no Humanoid, or `BossController` fails to create;
2026-12-30): `abortSpawn` stops the fight (`BossFights.stop`), destroys the Model
and retries once after `SPAWN_RETRY_SEC` (5). A second failure in a row is logged
as an error and the arena has no boss until the next round. `BossSpawner`
returning nil still retries every 5 s.

**Why the stamp matters.** The boss shares the generic AI layer's `Perception` (`server/AI/Scripts`, chunk 11), which
now scans `Hittables.collect(BroadcastAudience.forArena(id), id)` with the id
read off the rig's own `ArenaId` attribute — so a boss in arena A never sees
arena B's players, and never sees a hub player at all (nothing hostile carries
`Lobby`). Its skills go through `SkillDelivery`, whose `collectHittables(source)`
reads the same attribute off `ctx.source`, so a Fireball or Ground Slam lands
only on its own arena's roster. See [[systems/NPC]] § Arena ownership and
`src/shared/Skills/Hittables.luau`.

Studio: `Workspace.BossPoint` carries `ArenaId = Default` (set 2026-09-09 via
MCP; the `.rbxl` needs saving). Stage 5's `Modes/PvEBoss.luau` will author its
own BossPoint with its own id.

## `SkillConstants.BOSS_TAG` (2026-09-22)

The `"Boss"` tag every spawned rig carries was a file-local literal in
`BossSpawner`, then exported from there. Since 2026-12-30 its only home is
`SkillConstants.BOSS_TAG` (`BossSpawner.BOSS_TAG` is gone), so readers that
must recognise a boss share one name. First external reader:
[[systems/Analytics]]'s `first_boss_damage` step (a `PlayerDamaged` whose
target rig carries the tag).

## Integration Points

- **[[systems/BreakableWalls]]** (2026-11-13) — a boss fireball that stops on a `BreakableWall`, or a Ground Slam that reaches one, damages it. The boss is the only source that can. `BreakableWallConstants.VOLLEY_SHOTS` mirrors `FireballVolley.count` and a test fails if they drift.

No changes needed in other systems:

- **SpellExecutor** — damages any Humanoid; the rig is tagged `Boss`, which is how [[systems/AutoTarget]] finds it (since 2026-12-30; alongside `NPC`- and `Damageable`-tagged models); server-side the same three sources are `Hittables` (chunk 9), filtered to the caster's arena
- **applyDamage.process()** — `sourcePlayer = nil` bypasses the PvP gate; firearm hits damage the boss normally
- **DeathHandler** — only handles `DAMAGEABLE_TAG` models; Boss is tagged `"Boss"`, not `DAMAGEABLE_TAG`, so BossService owns the full death/respawn cycle

## Lifecycle

1. An arena's `RoundStarted` fires (or its session is already Active at boot); `BossService` finds that arena's `BossPoint` by name + `ArenaId`.
2. `BossSpawner.spawn(bossPoint)` clones the rig named by `typeSpec.rigName` (Patroller if unset), applies `typeSpec.bodyScale` (1 for Brain; Wizard is 2), places it; `BossService` stamps it with the arena's `ArenaId`.
3. `BossController.new(boss, onPhaseChanged)` wires Perception + StateMachine + BossPhaseManager.
4. `RunService.Heartbeat` drives `controller:tick(dt)` each frame.
5. `humanoid.HealthChanged` fires `BossHealthChanged` (throttled 0.1 s).
6. `humanoid.Died` → disconnect Heartbeat, destroy controller, fire defeat events (phaseIndex=0) to the roster and `BossDefeated(arenaId)` to the server, start the death (§ Death), schedule a respawn after `typeSpec.respawnDelaySec` (5 s), or once the death cutscene is over if that is later.
7. The arena's `RoundEnded` → the cycle stops (pending respawn cancelled, defeat sentinel fired, Model destroyed); the next `RoundStarted` begins a fresh one. In a `PvEBoss` arena the round ends on step 6's Bindable within one RoundManager tick, so `RoundEnded` cancels the respawn before it fires — verified 2026-09-19 (`Boss defeated — respawning in 5 s` followed by `Boss cycle stopped`, no second spawn). The 5 s vs 2 s margin is the only thing keeping that ordering; revisit if `respawnDelaySec` ever drops near 2 s.

## Key Tuning (BossConfig.BOSS_TYPES.Brain)

All boss constants are now per-type in `BossConfig.BOSS_TYPES[<name>]`. Brain's defaults:

| Field | Value | Path |
|---|---|---|
| maxHealth | 1500 | `BOSS_TYPES.Brain.maxHealth` |
| bodyScale | 1 | `BOSS_TYPES.Brain.bodyScale` (BossBrain parts are pre-sized; no R15 scaling needed) |
| rigName | "BossBrain" | `BOSS_TYPES.Brain.rigName` |
| hipHeight | 6 (config intent) | `BOSS_TYPES.Brain.hipHeight` (currently overridden by Roblox rig physics to ~2) |
| respawnDelaySec | 5 | `BOSS_TYPES.Brain.respawnDelaySec` |
| detectionRange | 160 studs | `BOSS_TYPES.Brain.detectionRange` |
| attackRange | 150 studs (100 until 2026-11-17) | `BOSS_TYPES.Brain.attackRange` |
| stopRange | 70 studs (new 2026-11-17; absent means "stop at attackRange") | `BOSS_TYPES.Brain.stopRange` |
| attackWindupSec | 0.5 s (fallback; `attackPrepSec` sets per-attack prep: laser 1.5, volley 0.8, lob 1.2, slam 1.0, leap 1.6) | `BOSS_TYPES.Brain.attackWindupSec` |
| continuousFacing | true | `BOSS_TYPES.Brain.continuousFacing` — boss tracks player in all non-moving states; `false`/nil = AttackPrep only |
| FireballVolley count / speed / damage | 20 / 90 / 5 HP | `BOSS_TYPES.Brain.skills.FireballVolley.deliveryParams` + `.onImpact[1].amount` |
| FireballVolley spread | 4 degrees sideways, 0.4 of that vertically (tightened from 10 on 2026-11-14: at 10 a volley from the boss's stopping distance mostly missed, see [[design/boss-arena]] § Decisions after the senior review) | `...FireballVolley.deliveryParams.spreadDegrees` |
| GroundSlam radius / damage / knockup | 22 / 25 HP / 60 | `BOSS_TYPES.Brain.skills.GroundSlam.deliveryParams` + `.onImpact[*]` |
| LeapSlam radius / damage / knockup | 14 / 50 HP / 60 | `BOSS_TYPES.Brain.skills.LeapSlam` |

Add a new boss type by adding another entry to `BOSS_TYPES`; switch the active boss by setting `workspace.BossPoint:SetAttribute("BossType", "<name>")`. Falls back to `BossConfig.DEFAULT_TYPE` when unset.

## Entrance: asleep, then awake (2027-01-01)

A boss round opens with the boss asleep on its dais and the players standing in front of
it. A short cutscene says who it is, it wakes, and the fight starts. This replaced the
2026-11-13 entrance (an 8 s "BOSS INCOMING" countdown, then the boss dropped in), which
players spent behind cover: all four spawn pads have the boss's spot blocked from view.

| Before the end | What happens | Constant (`BossEntranceConstants`) |
|---|---|---|
| 8 s | Round starts. Boss appears asleep; players held; captions 1 and 2 | `entranceDelaySec` |
| 4 s | It rumbles, then snorts; caption 3. **The short version starts here** | `STIR_BEFORE_END_SEC` |
| 3.3 s | Heavy eyes open; it pushes itself up, sags, crouches and leaps | `AWAKE_BEFORE_END_SEC` |
| 1.8 s | It slams down and roars; name card | `ROAR_BEFORE_END_SEC` |
| 0 | Players let go, camera returned, tip shown | |
| +3 s | The boss's first tick | `entranceHeadStartSec` |

- **Short version** (`entranceRepeatSec`, 4 s, no captions): only when every fighter there
  has seen this boss type wake since joining the server.
- **Who owns what.** `BossService` decides when. `Scripts/BossEntrance` lays the boss down
  (anchored, protected, seated on the floor by raycast) and puts the tell on the
  `BossPoint`: tag `BossEntranceTell`, `BossEntranceEndsAt` (server time) and
  `BossEntranceRepeat`. `BossPoses/Ceremony` draws the body from the boss's `BossAwakeAt`.
  `client/Arena/BossIntro` runs the camera and story; the text is in `Hud/BossIntroConfig`.
- **How it moves.** `BossPoses/WakeMotion` is one continuous curve per channel (keys in
  `WakeMotionConstants`), all from the server's clock. The first version switched the
  sleeping pose off in one frame, which read as mechanical. What gives it weight: it lies
  on the floor, gathers before it leaps, falls faster than it rises, squashes flat and
  recovers slowly, and its cap, stem, lobes and neurons follow late. The slam adds dust
  and a camera jolt (`BossIntroConstants.JOLT_*`).
- **Holding players** is the round's job: [[systems/GameMode]] § RoundManager, Opening.
  `BossService` ends it; the round ends it itself after `OPENING_MAX_SEC` (15).
- **HUD.** `HudGate.setCutscene` hides the arena HUD, and `BossIntro` also switches off the
  shared HudGui ([[concepts/HudGate]] § Cutscenes).
- **Shots.** The first holds 3.8 s; the side shot at 6.1 s was cut on 2027-01-01, as too
  fast.
- **Respawns** (of the boss) have no entrance: it drops in and fights at once, as does a
  boss type with no `entranceDelaySec`.
- **Cancel.** The entrance is the cycle's one pending step, so `RoundEnded` cancels it
  through `stopArena`, exactly as it cancels a respawn.
- **Sound.** The two cues are reused: `boss_entrance_start` (rumble) at the stir and
  `boss_entrance_land` (thud) at the roar. There is no snore or roar sound.
- **The bar.** `BossHudGui` hides itself when the player leaves an arena (2026-12-30).

Tests: `wake_is_one_motion` (client: nothing jumps in a frame), `boss_sleeps_then_wakes`, `boss_opening_holds_players`,
`boss_instant_without_delay`, `boss_round_end_cancels`. Through the real portal: held on
arrival, released at 8.2 s, boss acting at 11.2 s. **Not verified:** two clients, a
player joining mid-entrance, a phone screen, how the reused cues sound.

## Skipping a cutscene (2027-01-01)

Both cutscenes have a Skip button in the top bar, and a key (X). User decisions: in co-op
the opening is skipped only when **everyone** asks, so nobody loses the story to a friend;
the death is skipped **for the player who asks**.

| | One player asks | Everyone has asked |
|---|---|---|
| Opening | The button says "Waiting (1/2)" | The boss is up and the fight starts there and then. The 3 s before its first tick stays |
| Death | Their own view and the result card at once; they stay held | All let go, and the result card has `SKIPPED_CARD_SEC` (3) left before the hub |

- **Who owns what.** The `SkipCutscene` remote has no payload. `SkipBallot` counts one vote
  a player, looks at the roster again every 0.25 s so someone who leaves stops counting, and
  shows the count on the `BossPoint` (`CutsceneSkipVotes`, `CutsceneSkipNeeded`).
  `BossService` opens one for the entrance, `BossDeath` one for the death once its hold is on.
- **The entrance really ends.** A skip cancels the cycle's pending step, moves `BossAwakeAt`
  back so the body is standing, and runs the same last step as an entrance that ran its time.
- **The round.** `endHold` and `shortenIntermission`: [[systems/GameMode]] § RoundManager.
- **On the client** the button belongs to `CutsceneStage` (`Scene.skip`), so it goes on every
  way out. It comes after 1 s (`CutsceneSkipConfig.DELAY_SEC`) and there is no "tap anywhere":
  players are still clicking letters when the boss dies.
- The boss's "waking" line is offered when it is up, not ahead of time, so a skip brings it
  forward too.

Tests: `cutscene_skip_opening`, `cutscene_skip_death` (Arena), `skip_shortens_intermission`
(Multiplayer), `cutscene_skip_button` (client Boss). Seen on one client
in a real round: the opening skipped with X (view back in 0.05 s), the death with a click
(result card at once, hub 2.4 s later). **Not verified:** two clients, a phone, a gamepad.

## Attack warnings (2027-01-01)

The user found the attacks too frequent and too easy to miss. The rests are longer (§ Phase
System) and every attack now announces itself on the screen as well as on the body, for a
player who is busy spelling or looking the other way.

- **Card** under the boss bar: icon, name, what to do, and a bar that empties until the
  attack lands. It moves below the scramble strip while that shows.
- **Sound** of its own per attack, the same from anywhere in the arena, on the SFX volume.
  Made for this and picked by the user (2027-01-01): his voice hissing for the laser, his
  voice in a swallow for the bomb, the floor cracking for the slam. The swallow plays at 0.3
  and 0.87 s, on the body's two gulps (`Telegraph`).
- **Pointer** near the screen's edge when the boss is out of view. In a leap it points its
  target at the boss, since they already stand in the circle, and everyone else at the circle.
- **The slam's danger circle** is full size from the start, drawn by `BossPoses/Telegraph`
  instead of broadcast, so it goes when the slam is taken back. It is a solid edge on the
  exact reach with a barely tinted inside, and a line sweeps out from the centre to meet the
  edge as the slam lands. Every ground warning shares this look (`CosmeticRing.warning`): the
  lob's landing marker, the bomb's timer, a seeker's burst radius and a rival's Pootunia bomb.
  Until 2027-01-02 the slam's was a mostly solid red disc with a black shadow growing over
  it, and the planks cut through both: a ring sat 0.15 studs over the collision floor, and
  floor art may rise 0.2. It now sits at 0.3.

| Attack | Warning before | Now | Card |
|---|---|---|---|
| EyeLaser | 1.2 s | 1.5 s | "Run or hide!" (not its target: "Stay out of the beam!") |
| BombLob | 0.9 s, silent | 1.2 s | "Get ready to spell it!" |
| GroundSlam | 1.8 s | 1.8 s | "Watch out!" |
| LeapSlam | (new) | 2.4 s | "Watch out!" |

Everything is read from `PendingAttack` and `WindupEndsAt`. **A boss frozen before its
attack lands takes it back**, and the server clears both, so no client warns of something
that will not come. A bomb taken back is owed: it comes at the next ranged slot.

**Why not longer rests.** A solved bomb's energy is most of a beginner's damage and the
round is timed. In the fight simulator this pacing takes the Novice from 79% wins to 65%;
a 7 s rest after a bomb cost far more and was dropped. The round went from 300 s to 330
to make up for it (the user's choice, 2027-01-01): 80%, then about 84% with leaps.

Tests: `boss_attack_pacing` (Arena), `attack_warning` (client Boss). Measured on a client:
rests 4.5, 5.5 and 4.0 s, warnings 1.47, 1.17 and 1.77 s. **Not verified:** a phone.

## Dialogue (2027-01-01)

Professor Brain talks in a speech bubble. Bubbles plus a mumble were chosen over
voice acting and Roblox's `AudioTextToSpeech`, which is rate-limited per
experience and generates a line on request, so it can come late in a fight.

- **Lines are data.** To add one, edit its list in `BossDialogueConfig.TRIGGERS`
  as `L("dialogue.<trigger>.<n>", "English")` (at most 50 characters in every
  language; `Unit/boss_dialogue_rules` checks each column of `Strings.csv`).
  `BossDialogueRules` hands the picked line through `Locale.text`, so a Spanish
  player reads the Spanish cell. The boss's name `PROFESSOR BRAIN` is
  `BossConstants.LABEL_TEXT`, a line too; `BossPuppet.client` writes it on adopt
  ([[design/localization]]). Triggers: waking, each attack, ward up, ward broken,
  exposed, eating, frozen, low health (25%), about to die (10%).
- **His voice.** A pompous professor who treats the fight as his class and cannot stop
  eating the lesson; he falls apart as he loses. He talks to the players, one joke a line,
  and never mocks their spelling. A pun stays only if it is also what is happening.
- **Client only.** `BossDialogueGui` reads the attributes the server already
  writes on the boss; `BossDialogueRules` picks the line; `BossDialogueBuilder`
  draws it. The server has no part in it.
- **Everyone reads the same line.** The pick is seeded from a replicated time, not
  from the client's own dice. A late joiner can differ until the next line.
- **Talk comes last.** An attack warning silences him at once; attack lines come as
  the attack lands, 35% of the time. Small lines need 12 s of quiet, big ones 1 s.
  The cutscenes hide the bubble (`HudGate`).
- **Placement.** It takes the spot around him that covers the fewest letters and
  least HUD, or the screen edge nearest him when he is out of view. It takes no taps.
- **Testing.** A stand-in boss given a fresh `BossDiedAt` starts the real death cutscene,
  which then holds the camera into the next test. Date the death in the past.
- **Mumble.** A short gibberish clip opens each line, from the boss. Each trigger has a mood
  (`mumbleSoundIds`: smug, angry, surprised or hurt), 11 clips in all.

## Death (2027-01-01)

The old death (deflate, spin, burst at 1.3 s) played behind the result card, which had
dimmed the screen by 0.9 s, with no sound and the camera wherever the player had left it.
Now everyone in the fight watches it. Times are in `BossDeathConstants`, counted from the
boss's `BossDiedAt` (server time), so the team sees one death together.

| After the last hit | What happens |
|---|---|
| 0 s | HUD away, one hard cut to the boss as it takes the hit. Players cannot be hurt |
| 0.25 s | Players held (`HOLD_AFTER_SEC`) |
| to 1.85 s | It reels and sags, cap and neurons trailing |
| 1.85, 2.55, 3.1 s | Three heaves, golden rays break out |
| 3.5 s | It squeezes small |
| 3.8 s | It bursts into letters and its cap flies off (`BURST_AT_SEC`). The same shot is thrown back, no cut |
| 4.6 s | "VICTORY!" card |
| 6.6 s | Card and bars go; the camera glides back over 1 s |
| 7.6 s | View and controls back, result card (`END_SEC`) |
| about 11 s | Hub |

Re-cut 2027-01-01, after the user found the transitions too fast: three shots became two
that join, so the opening cut is the only one. A player more than 90 studs away
(`RETURN_MAX_STUDS`) or facing more than 100° off the shot (`RETURN_MAX_TURN_DEG`) gets one
cut at the end instead of the glide.

- **Who owns what.** `Scripts/BossDeath` pins the corpse, stamps the time, protects and
  holds the players. `BossPoses/DeathMotion` moves the body, `DeathBurst` draws the rays and
  the burst, `BossDeathScene` the camera. The text is in `Hud/BossDeathConfig`.
- **`CutsceneStage`** has the camera and HUD for this and for the entrance, one scene at a
  time. A step that throws ends its scene. On release it also points the camera at the
  current character: Roblox does not follow one that spawned while a script had the camera.
- **The round** stays in PostRound 10 s instead of 5 after a boss defeat
  ([[systems/GameMode]] § RoundManager).
- **The corpse** goes 1 s after the burst, or when the next round starts.
- **Reduced effects:** no flash or camera jolt, fewer letters.
- A boss type without the animated body just falls down: no cutscene, no hold.

Tests: `boss_death_is_watched` (Arena), `pve_victory_gets_longer` (Multiplayer),
`death_is_one_motion`, `cutscene_gives_camera_back` (client Boss). Seen on a client in six
real rounds: mid-laser, with live bombs, with the ward up, in the head start, with the
player dead, and leaving half-way. **Not verified:** two clients, a phone.

**Sound** (2027-01-01). Groan 0.15 s, strain 1.65 s, burst 3.8 s, all from
`DeathBurstConstants.CUES`; the cap plays its own as it lands (about 5.6 s). The sting is the
card's, in `BossDeathScene`, and not positional. The looks borrowed from other effects are
kept as silent copies (`boss_death_hit`, `_leak_*`, `_debris`, `_glow`), so only the mix the
user chose is heard.

## Hunger (Phase 8 stage 9; letter pull since 2026-11-14)

The "hungry brain" ([[design/boss-arena]] § Letter pull): on a timer the boss pulls the
nearest letter block to itself and eats it on arrival, healing a little. A player can
pop the letter in flight and take it.

The first version (2026-11-13) ate a letter already within 25 studs in 3D. A level
review found it could reach almost nothing, because letters float well above the boss,
and the user asked for the boss to suck letters to it instead.

| `BossConfig` value (Brain) | Value | Meaning |
|---|---|---|
| `eatIntervalSec` | 5 | Seconds between pulls, counted from the end of the last tow. 0 or less, or absent, switches hunger off |
| `eatRadius` | 60 | Studs from the boss, measured **horizontally**. 0 or less, or absent, switches it off |
| `eatMarkSec` / `eatSnapSec` | 1.4 / 0.35 | The letter is marked and held, then yanked in (`eatPullSpeed` is now read only by the simulator) |
| `eatReach` | 8 | Studs (3D) from the boss's root at which the letter is eaten |
| `eatHealFraction` | 0.005 (0.01 until 2026-11-17) | Share of maximum health healed per letter eaten. 0 still pulls and eats, heals nothing and sends no heal cue |

A type with an interval and radius but no positive `eatMarkSec`, `eatSnapSec` or `eatReach` is
treated as a config mistake: it does not eat, and warns.

- `Boss/Scripts/BossHunger.luau` is one small object per boss, ticked by
  `BossController` beside the state machine. It is a timer and not an AI state,
  because hunger runs whatever else the boss is doing.
- One letter in tow at a time. The letter follows the boss as the boss moves.
- **Popped in flight:** the player gets the letter through the normal pop, the boss
  does not heal, and the interval starts again from zero.
- **Frozen:** the letter hangs where it is and the interval does not run. No stun
  status holds a tow: the post-slam stun (stage 11c) does not stop it, so freeze is the only hold.
- **Ending:** a letter in tow is removed when the boss dies, its controller is
  destroyed or the round ends.
- The boss never touches blocks. It asks the pool, through `BlockPoolRegistry`, to
  begin a tow, advance it each tick toward the boss's current position, or cancel it
  ([[systems/BlockSpawner]] § Tows). The pool never tows word-kit letters or freed
  fossil letters.
- The heal goes through Health's `applyDamage.heal` with cause `BossHunger`.
- **What a player sees:** a curved tether from the letter to the boss, tinted with the
  letter's colour, for as long as it is in tow (`client/Vfx/LetterTowTether`), and the
  `boss_eat` cue (heal look, its own sound) on the boss when a letter eaten actually healed.

Verified 2026-11-14: thirteen `hunger_*` tests in a 37/37 Arena run; the full run
before one last fix was 101/102 with only `hunger_tow_poppable` failing (a popped
block read as still in tow for one deferred step; `isTowed` now also checks the block
is still in the world). Shipped block counts unchanged.

**Not seen on a real Brain, and nobody has watched a tow on a client.** The tether, the
client animator following a moving block, and a real tap on a letter in flight are
untested outside module-level tests.

## Range split (2026-11-17)

Decided from the automated playtest ([[design/ai-playtest]] § Decisions, fix 1). The
Brain used to stop walking and start firing at the same distance (100), which is
shorter than a spell's reach (150), so a player between the two, or on the overlook
shelf the boss cannot path to, was never attacked.

- `attackRange` (150) is how far it fires. `stopRange` (70) is how close it walks.
- It still walks in `Patrol`. It now also walks during `Cooldown` while the target is
  beyond `stopRange`, handing facing back to the Humanoid for that walk
  (`Actions.ReleaseFacing`) and stopping when the state ends or the target is close
  enough. It stands still in `AttackPrep` and `Attack` as before.
- Nothing requires a path before an attack, so a player on the overlook (131 studs,
  `NoPath`) is now fired at.
- **A boss cannot be frozen again for 4 s after a freeze ends**
  (`SkillConstants.BOSS_FREEZE_IMMUNITY_SEC`, in `SkillEffects`' freeze handler,
  Boss-tagged rigs only). A refused freeze still reports ok and the spell's other
  effects land.

Verified by `boss_cooldown_closes_in` and the boss-immunity case in the Skills tests,
in a 101/103 run. Not yet watched in a real fight.

## Spore letters (2026-11-17, removed 2026-12-30)

**Removed 2026-12-30** (tech-debt audit; the user chose to delete). The replacement
is the scramble bomb: § Scramble puzzle and [[design/scramble-bomb]].

History: every second attack that would have been a FireballVolley was a spore lob,
three fused letter blocks thrown near the target. A spore that was not popped burst
for damage; popping one took 3% of the boss's maximum health. It was added so the
simulated novice could win ([[design/ai-playtest]] § Decisions), and the Brain
stopped using it when the scramble puzzle took its slot (`045a575`).

## Word ward (2026-11-18)

Decided by the user on 2026-11-17 from the AI playtest ([[design/ai-playtest]]
§ Decisions): it is the one mechanic that brought a strong speller's 5-second burst
under half the boss's health.

The Brain's health cannot be taken below half until its ward is broken. The hit that
would cross the line lands on it, four letter blocks appear and circle the boss, and
nothing hurts the boss until all four have been popped. A pop is an ordinary pop: the
letter goes to the popper's buffer. A boss has one ward. From the same line, phase 2
makes the boss faster (§ Phase System).

| Field (`BossConfig.BOSS_TYPES.Brain`) | Value |
|---|---|
| `wardAtHpFraction` | 0.5 |
| `wardLetterCount` | 4 |
| `wardOrbitRadius` / `wardOrbitHeight` | 10 studs out / 6 studs above the root |
| `wardOrbitPeriodSec` | 8 |
| `wardLetterTable` / `wardColors` | Common / red, green, blue |

A type without `wardAtHpFraction` has no ward (Wizard).

- `Boss/Scripts/BossWard.luau` is one object per boss, like `BossHunger`,
  ticked by `BossController`. It decides when the ward goes up, where
  the letters are and when it is broken.
- **Whether a hit lands is Health's rule.** The ward sets and clears a health floor
  on the boss ([[systems/Health]] § Health floor) and never writes `Humanoid.Health`.
  The floor is set from the moment the boss spawns, which is what makes the crossing
  hit stop on the line.
- **The blocks belong to [[systems/BlockSpawner]]** (§ Ward letters). The ward asks
  the pool to spawn, move and clear them. It needs no pop signal: a ward letter
  leaves the world only by being popped or cleared, so a letter whose block is gone
  was popped.
- A warded boss does not eat: `BossController` skips the hunger tick while the ward
  is up, so a fight cannot be stalled into a heal.
- If the arena has no block pool the ward cannot hang letters and is dropped at once
  with a warning, so the boss is never left unkillable.
- Cues go through `VfxBroadcast` (`BossConstants.WARD_*` = `boss_ward_up` / `boss_ward_break`,
  a borrowed look with their own sounds since 2026-11-28): a rumble as
  it goes up, a ring at the orbit radius every 1.5 s while it holds, a thud as it
  breaks. A hit that is held back still shows the attacker a damage number of 0. No
  new art or audio. Ward letters carry the `Block.Ward` mark, which the client reads
  to make them glow.

Verified 2026-11-18: `ward_holds_then_breaks`, `ward_ends_with_boss` and
`phase_only_goes_forward`, in a full run of **112/112** (the first run was 111/112:
`ward_holds_then_breaks` read the pool in the frame of a pop; fixed in the pool).
Seen in one real bot fight the same day ([[design/ai-playtest]] § Third and fourth
runs): health stopped at 750 of 1500, four letters popped, floor cleared, walk speed
6 to 9.

**Fixed 2026-12-31:** clients drew the ward letters where they spawned, so the boss
walked away from them and they looked like field letters. The user, in the first
fight a person had with the ward, took it for a boss stuck at half health. Now they
circle the boss on screen (test `ward_letter_follows`).

**Told to the player since 2027-01-01.** While the ward holds, the boss bar reads
"SHIELDED! Pop the 4 letters" and counts down (`BossHudGui` reads `WardLettersLeft`
off the boss, so a late joiner sees it), and `client/Vfx/WardLetterVisuals` gives the
ward letters a breathing gold outline that shows through walls. Gold is the gate key
letters' colour, "pop these and something opens"; the ring's pale blue was tried and
is lost on a blue letter. Look: `WardConstants`, `BossHudConfig.WARD_*`. Test:
`ward_cues`. Not seen on a phone.

## Scramble puzzle (Phase 8 stage 12, 2026-11-25)

Took the spore lob's slot (spores were removed 2026-12-30, § Spore letters). The rule, the numbers and the history
are in [[design/scramble-bomb]] § As committed.

- `Boss/Scripts/BossBombs.luau` is one object per boss, like `BossHunger`: it picks
  the word and the scramble, guards the landing, owns the timer, judges taps, hatches
  the unsolved letters and flies them. `BossController` ticks it with the real `dt`.
- A puzzle is a Model tagged `ScrambleBomb` in `workspace.ScrambleBombs`, created at
  landing; its state is attributes (`BombLetters`, `BombAccepted`, `BombHatchAt`,
  `BombPhase`, `BombCentre`, `BombReach` and others). `Shared/Boss/BombConstants` is
  the contract. `BossBombs` is their only writer.
- Taps arrive on `Shared.Boss.BossEvents.BombTap` through `Boss/BombTapService`
  (rate, arena, living character, reach) and are judged by `Shared/Boss/BombRules`,
  the same module the client predicts with ([[concepts/ClientServerPredictionParity]]).
- Server events in `Boss/Events`: `BombLanded`, `BombPopped`, `BombDefused` (carries
  the energy share), `BombBroken`, `BombHatched`, `BombBurst`. Economy credits the
  word from `BombDefused`; the boss credits nothing itself. Since 2026-12-30
  `EconomyService` warns and credits nothing for an event without a numeric scale
  (it used to fall back to the default boss type's).
- The client draws everything: `client/Vfx/BombVisuals` (on Heartbeat, because
  `RenderStepped` does not fire on the MCP-driven test client) and
  `client/BombTapController`.

## Scaling with fighters (2026-12-24)

[[design/boss-scaling]] stages 1 and 2. Numbers are in `BossScaleConstants` and
are unsimulated starting values.

| Module (`server/Boss/Scripts/`) | Owns |
|---|---|
| `BossScaleRules` | the arithmetic |
| `BossScaling` | one fight's fighters and peak; clock and presence are injected |
| `BossFights` | the live fight per arena and the events feeding it; `get(arenaId)` is read-only. `enable()` / `disable()` / `destroy()` (2026-12-30): a module, it enables itself on require and binds `destroy` to `game:BindToClose` |
| `BossHudSync` | sending the boss bar to a player who arrives with a boss already alive |

- **Changed 2027-01-03** ([[design/team-gathering]]): nobody joins a fight in progress, and a player counts
  from their own first **letter pop or hit on the boss**, also one who was there from the start. Somebody
  who stands by makes it no harder. Words and casts only keep a fighter active.
- **Scale = the peak number of fighters present and not idle (60 s) at
  one moment.** Health only rises. First acting below 10% boss health adds nothing.
- A win is solo only if nobody else was there when the boss appeared and nobody else ever acted.
- Max health = unscaled × (1 + 0.75 per fighter past one), via
  `applyDamage.rescale`; the bar's fill does not move. Ward floor follows
  (`BossWard.onMaxHealthChanged`).
- **No time is added any more.** `extendTime`, the "+N s" beside the clock and their constants were removed with joining.
- `BossPuppet` flinches on a drop in health **fraction**, so a rescale does not
  read as a hit; `PlaytestRecorder` reads max health live.
- Fires `BossScaled` for analytics ([[systems/Analytics]]).
- **Not built:** refill delay, attack cooldown, ward letter count and target
  rotation do not scale yet (stage 3); no vote or rewards.
- **Tests:** `boss_scale_rules`, `boss_scale_fighters`,
  `boss_scale_first_pop`, `boss_scale_moves_ward_line`,
  `boss_hud_syncs_late_joiner` (Multiplayer).

## Future Work

- **BossBrain visual iteration** — the body is now built from disk (`BrainBody`) and animated by the client; attack tells, vulnerability windows and the death sequence (stages 11b–11d of [[design/boss-movement]]) were built with commit 045a575.
- **hipHeight hover** — `hipHeight=6` in BossConfig is the intent but Roblox's Humanoid continuously recalculates HipHeight from R15 leg geometry (settles at ~2). To achieve a higher hover: resize the hidden Patroller legs in the BossBrain template, or replace the skeleton with a minimal custom joint structure.
- **Destructible parts** — `destroyedParts` blackboard field is the scaffold; no health pools yet.
- **Multi-phase behavior** — add entries to `BossConfig.BOSS_TYPES[<name>].phases`; BossPhaseManager and BossController handle the rest without code changes.
- **Additional attacks** — `LetterThrow`, `SummonMinions` planned; add a new entry to `BOSS_TYPES[<name>].skills` (referencing an existing `delivery` handler in [[systems/SkillPipeline|SkillDelivery]] or adding a new one) and list it in the relevant `PhaseSpec.availableAttacks`.
- ~~**Round integration** — wire `BossPhaseChanged(0)` into [[systems/GameMode]] RoundManager for level-completion detection.~~ Done 2026-09-19 (Phase 6 stage 5) as a separate server-side `BossDefeated` Bindable rather than by reusing the client sentinel — see § Files.

## See also

- [[systems/NPC]] — the shared StateMachine, Perception and Actions layer, in `server/AI/Scripts` since chunk 11 and reused verbatim by the boss
- [[systems/HUD]] — HudLayoutManager region system; BossHudGui deliberately sits outside it with its own ScreenGui
- [[systems/SpellExecutor]] — effect runner; damages Boss Humanoid directly
- [[systems/Health]] — applyDamage pipeline; boss receives firearm hits the same as any NPC
- [[systems/BossAdapter]] — superseded Phase 3 MVP (static Model, no AI)
- [[systems/GameMode]] § Broadcast audience — the `BroadcastAudience` seam the boss HUD remotes route through
- [[design/lobby]] § Broadcast audience — why the six HUD sites moved and the windup VFX did not
