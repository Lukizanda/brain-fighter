---
type: system
description: Per-character systems (mostly REMOVED 2026-06-22, commit 6610291) — CameraController + LocomotionController deleted; only DashController + CharacterSystemsLoader (CoreGui config) survive. Retained as historical record of the TPS stack.
updated: 2027-01-02
---

# Character System

> **CameraController + LocomotionController REMOVED 2026-06-22 (commit `6610291`).** The TPS body-lock + Motor6D upper-body tracking + weapon-aim camera stack described below was deleted, not gated — Brain Fighter uses the default Roblox third-person camera + `Humanoid.AutoRotate = true` platformer character, and the template stack was never coming back. **Surviving character-level code:** `DashController` (dash/roll), `HumanoidStates` (no tripping, since 2027-01-01) and `CharacterSystemsLoader` (now simplified to CoreGui config only). The `GameConfig.TPS_CHARACTER_ENABLED` flag referenced below no longer gates anything — the code it guarded is gone. This page is retained for historical context.

Locomotion, camera, and weapon-pose are intentionally separated but coordinated through the [[concepts/SingleOwnership]] rule — exactly one controller owns each Motor6D / property.

## TPS character stack is gated off by default

> **Historical (checked 2026-11-14).** `GameConfig.TPS_CHARACTER_ENABLED`, `CameraManager`, `LocomotionManager` and `LocomotionController` no longer exist in `src/`; `CharacterSystemsLoader` only applies the `GameConfig.SHOW_*` CoreGui toggles. `src/shared/LocomotionAnimations/` holds only its `init.meta.json`; the lone `Backward.meta.json` stub, which created nothing, was deleted 2026-11-17. The place file still carries one hand-made `Backward` Animation in that folder (`rbxassetid://122355628887557`) that no code reads; the folder's `init.meta.json` is what keeps Rojo from removing it. The rest of this section and the Files / Body lock / Render priorities / Movement states sections below describe the deleted stack.

Brain Fighter uses default Roblox third-person camera + `Humanoid.AutoRotate = true` character (platformer-style). The inherited TPS template's body-lock + Motor6D upper-body tracking + weapon-aim camera modes are gated behind `GameConfig.TPS_CHARACTER_ENABLED` (default `false`).

`CharacterSystemsLoader.client.luau` reads the flag at startup: when `false`, `CameraManager` and `LocomotionManager` are not initialized, so the default Roblox PlayerModule handles camera and locomotion completely. The TPS controllers stay on disk for reference (and for any future mode that wants them) but never run. Flip the flag to `true` to restore the TPS feel.

## Files

- `src/client/CharacterSystemsLoader.client.luau` — boots LocomotionController + CameraController on `LocalPlayer.CharacterAdded`
- `src/client/CameraManager.luau` — camera entry point
- `src/client/LocomotionManager.luau` — locomotion entry point
- `src/shared/Character/LocomotionController.luau` — owns `Waist.C0`, locomotion animation tracks, MovementState
- `src/shared/LocomotionAnimations/` — Animation instances (folder created via MCP; not Rojo-synced — they have AnimationIds)

## Body lock — AlignOrientation, not CFrame writes

Body yaw is locked to camera yaw via an `AlignOrientation` constraint with `RigidityEnabled = true`. **Never** set `HumanoidRootPart.CFrame` to control orientation — the physics engine overrides it. See `CLAUDE.md` for the full rule.

`AutoRotate = false` is necessary but not sufficient. Pair it with the constraint.

## Render priorities

| System | Priority | Why |
|---|---|---|
| Locomotion | `RenderPriority.Character.Value + 1` | Runs after Humanoid movement processing |
| Camera | `RenderPriority.Camera.Value + 1` | Runs after Roblox's default camera step |

Higher priority number = runs later = gets the final say.

## Movement states

`LocomotionController` reads movement direction relative to camera yaw and selects an animation by name: `Forward`, `Backward`, `StrafeLeft`, `StrafeRight`. Animation instances must be named exactly that. Priority `Movement`, `Looped = true`.

## Dash / Roll (DashController)

Works regardless of `TPS_CHARACTER_ENABLED` — runs on top of the default Roblox PlayerModule.

| Action | Trigger | Behaviour |
|---|---|---|
| Roll | LeftShift, grounded | 60 studs/sec Quart/In decel over 0.35 s; 0.55 s total cooldown |
| Dash | LeftShift, airborne | 60 studs/sec constant for 0.2 s; once per airtime (resets on land) |

**Key implementation notes:**

- Drives a `LinearVelocity` (since 2026-12-30; before that a `BodyVelocity`) in `Plane` mode on world X and Z, so gravity and floor contact are unaffected. `MaxForce = math.huge` is required: the default PlayerModule actively decelerates the character when no key is held, and smaller forces lose to it.
- **Walls (2027-01-02):** every frame `DashPath` casts the body ahead and turns the push
  along any wall, or stops it in a corner. Pushing into one with unlimited force tipped
  the body up to 157 degrees and the engine threw it out: 19 of 40 test dashes and rolls
  went up, as high as 37 studs, and a roll up stairs went 64. With `DashPath`: 0 of 40,
  and open distances unchanged (21 studs in the air, 16 for a roll). Ramps and steps
  under 1.25 studs are not walls.
- **The pose matters.** The first version turned 1 stud short of a wall, and one dash in
  38 at the boss gates still threw a player 66 studs up. A trace showed why: the chest
  leans 1.5 studs ahead of the root in the dash and 2.03 in the roll, so after a slow
  frame it was in the wall. The push now turns 2.25 studs short. Then: 0 throws in 210
  dashes at the three gates, half with slow frames (and 0 in 300 with a 2-stud trial gap). **Measure the
  pose again if either animation changes.**
- **Let through:** a body the character may pass through (a `NoCollisionConstraint`, as
  Flame Cloak makes with the boss) is ignored. Test: client `dash_into_a_wall_stays_low`.
- Direction is `hrp.CFrame.LookVector` flattened to XZ (world −Z if the flat part is under `GameConfig.DASH.MIN_LOOK_STUDS`). The constraint is `RelativeTo = World` with tangent axes X and Z: an attachment's own axes sent the character upward.
- `trigger()` is refused while the character is frozen, since a freeze stops `WalkSpeed`, which a dash does not use (test `dash_refused_while_frozen`), and while the player is held for a round's start ([[systems/GameMode]] § Start hold).
- Animations loaded from `ReplicatedStorage.Shared.DashAnimations` (Dash, Roll). Sounds are the sound-only effects `VfxConfig.EFFECTS.dash` / `roll`, played through `spawnEffect` (since 2026-11-28; they used to be `Sound` instances in `ReplicatedStorage.Shared.DashSounds`, which is now unused). VFX template from `ReplicatedStorage.Shared.DashEffects.DashParticles`. **The animation and VFX instances live only in the `.rbxl` — re-create via MCP after a fresh place open.**
- All timing and speed constants live in `GameConfig.DASH`.

### Files

- `src/shared/Character/DashController.luau` — core module; `new(character)` / `enable()` / `disable()` / `destroy()`
- `src/shared/Character/DashPath.luau` — which way the dash may push this frame
- `src/client/DashManager.client.luau` — LocalScript; boots DashController per character, handles respawn

## No tripping (HumanoidStates)

A Humanoid ships with its `FallingDown` and `Ragdoll` states enabled. When the root is tilted past a threshold or shoved hard, the engine drops the balancing force, the default `Animate` script calls `stopAllAnimations`, and the rig lies flat as one stiff body for one to three seconds until `GettingUp`. The boss's GroundSlam and LeapSlam knockup (an upward velocity of 60 on the root, [[systems/SkillPipeline]]) landing on the arena's ridges, and a dash or roll into a wall under an unlimited-force `LinearVelocity`, both did this to players. The user reported it 2027-01-01 as "the character lies flat with its animations disabled".

`src/client/HumanoidStates.client.luau` disables both states on every new character with `SetStateEnabled`. It runs on the client because that is where the character's state machine is simulated. Verified in a playtest: the same 80-degree tilt plus a sideways throw left the state chain empty (the rig righted itself), and with the flags re-enabled on the same rig it went `FallingDown > GettingUp > Running`.

Server-simulated rigs (the duel bot, NPCs) keep the default states; nothing pushes them hard enough yet.

## Cross-references

- Single-owner rule → [[concepts/SingleOwnership]]
- Weapon pose vs locomotion conflict (waist write fights swing animations) → [[systems/Weapon]] gotchas
