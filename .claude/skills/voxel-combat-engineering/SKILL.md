---
name: voxel-combat-engineering
description: Design and implement melee combat for a Roblox game whose characters are genuinely destructible voxel structures. Use for sword attacks, hit detection, cutting volumes, damage resolution, weapon feel, combat states, and combat tests. Preserve voxel-level destruction; never substitute predefined limb detachment.
---

# Voxel Combat Engineering

## Mission

Build readable, responsive, fair melee combat that modifies a character's canonical voxel structure. A successful sword contact must be capable of removing or damaging the actual intersected voxels. The combat system must not rely on predefined limb hitboxes, limb names, fracture seams, or scripted limb-detachment events.

This skill governs combat behavior and its connection to the voxel engine. It does not own the canonical voxel data model, connectivity algorithm, rendering pipeline, or replication architecture. Read the corresponding voxel destruction skill references before changing those systems.

## Non-negotiable design contract

1. **Voxel truth:** combat queries and mutations target the canonical voxel representation, never a visual-only mesh.
2. **No limb shortcuts:** do not implement body-part hitboxes as the authoritative damage model, predefined detachable limbs, or fixed fracture planes.
3. **Continuous weapon motion:** a moving blade must be tested over its swept path, not only at one sampled point per frame.
4. **Server authority:** the server validates attack timing, origin, facing, range, weapon state, and target eligibility before applying damage.
5. **Deterministic mutation:** for a given validated attack and voxel-state revision, damage selection should be reproducible where practical.
6. **Readable combat:** attack startup, active window, recovery, hit confirmation, interruption, and defensive states must be explicit.
7. **Bounded work:** one attack must have explicit limits for candidate voxels, mutations, connectivity work, debris, and replication payload.
8. **Separation of concerns:** input, combat state, hit query, damage decision, voxel mutation, physics conversion, visuals, and networking are separate responsibilities.
9. **Test before tuning:** hit-detection and damage correctness must pass automated tests before visual polish or balance tuning.
10. **No silent approximation:** if a platform or performance constraint requires a simplified collision or visual representation, document exactly what is simplified and preserve voxel-level authoritative outcomes.

## Required combat model

Use an explicit attack lifecycle, for example:

`Idle -> Startup -> Active -> Recovery -> Idle`

Possible additional states include `Blocked`, `Stunned`, `Interrupted`, `Parried`, and `Dead`. Keep transitions explicit and reject impossible transitions.

An attack definition should be data-driven and include:
- stable attack identifier and version;
- startup, active, and recovery durations;
- weapon reach and blade geometry;
- allowed movement or turning during each phase;
- damage/cutting profile;
- stamina or resource cost if used;
- hit-repeat policy and per-target cooldown;
- interruption rules;
- sound, camera, and visual cue identifiers.

Do not scatter attack constants through unrelated scripts. Keep configuration separate from authoritative runtime state.

## Hit detection requirements

### Prefer swept geometry

A blade moves between previous and current poses. Testing only the current pose can miss thin targets at high speed. Use a swept blade representation, such as:
- multiple sample points along the blade, each swept between frames;
- a capsule or a set of capsules approximating the blade;
- a conservative swept volume followed by a more precise candidate test.

The broad phase finds candidate characters/chunks/voxel regions. The narrow phase determines which voxel volumes intersect the swept weapon volume. Do not treat Roblox raycast hits on a simplified character proxy as final voxel damage.

### Stable coordinate handling

Transform weapon geometry into the target voxel grid's local coordinate space. Define coordinate conventions once:
- grid origin;
- voxel edge length;
- axis orientation;
- integer coordinate rounding;
- boundary inclusion rules.

Use consistent tolerances. Avoid arbitrary per-script epsilon values.

### Hit filtering

A hit query must account for:
- attacker and target identity;
- self-hit rejection;
- friendly-fire policy, if applicable;
- invulnerability or spawn protection;
- target state and current voxel revision;
- attack active window;
- weapon reach and permitted arc;
- obstacles and line-of-sight policy;
- duplicate contacts from multiple blade samples.

Deduplicate candidate voxel IDs before damage resolution.

## Damage and cut semantics

Do not assume every sword hit should erase every intersected voxel. Separate:
1. geometric contact;
2. attack eligibility;
3. damage profile evaluation;
4. voxel mutation decision;
5. structural consequence.

Possible damage profiles include a clean cut, blunt impact, partial damage, or a specialized weapon effect. Keep these profiles explicit and testable. If voxels are binary occupancy only, document how partial damage is represented or deliberately omitted.

A cut should be computed from the actual swept weapon volume and voxel geometry. A visual slash trail is not evidence that a cut occurred.

### Repeated hits

Define whether one attack can affect a voxel once or repeatedly. Use attack IDs and target revision/version data to prevent duplicate damage caused by multiple samples or network retries. Do not globally suppress valid later attacks.

## Combat feel without compromising truth

Use anticipation and feedback to make combat legible:
- readable startup pose and audio cue;
- distinct active window;
- contact spark or impact cue at the actual contact region;
- brief hit-stop only if it does not destabilize simulation;
- recovery that creates meaningful commitment;
- clear defensive feedback.

Visual effects must not imply a cut where no authoritative voxel mutation happened. Conversely, if a cut succeeds, feedback should be anchored to the actual hit region.

Avoid adding elaborate combo systems before one attack is reliable end-to-end.

## Server and client responsibilities

Client:
- captures input;
- predicts cosmetic animation and local anticipation;
- sends a compact attack request with sequence number and permitted input data;
- displays provisional feedback only when clearly marked as provisional.

Server:
- owns attack state and cooldowns;
- validates request timing and movement constraints;
- computes or verifies weapon sweep;
- queries authoritative target voxel data;
- applies mutations;
- determines structural components and physics consequences;
- publishes ordered mutation results.

Never trust client-supplied target identity, hit position, damage amount, voxel IDs, or claimed cut result without server verification.

## Required tests

At minimum, test:
- stationary blade against a target;
- fast blade crossing a thin target between samples;
- diagonal and edge-on cuts;
- target moving during the swing;
- attacker and target moving in opposite directions;
- self-hit rejection;
- duplicate contacts from multiple blade samples;
- attack outside active window;
- attack beyond reach;
- stale target revision;
- two attacks arriving close together;
- cut near a voxel-grid boundary;
- cut producing multiple disconnected components.

Tests should assert exact voxel IDs changed, not merely that a hit effect appeared.

## Implementation workflow

1. Read the project CLAUDE.md and voxel-engine skill.
2. Inspect existing attack, weapon, character, and voxel APIs. Do not invent parallel systems.
3. Write down current interfaces and missing capabilities.
4. Implement one basic attack from input to authoritative voxel mutation.
5. Add deterministic tests for hit geometry and mutation.
6. Add server validation and replay/duplicate protection.
7. Connect structural consequences only after the mutation is correct.
8. Profile worst-case attack cost.
9. Add feedback and tune feel.
10. Report files changed, tests run, performance measurements, known limitations, and next smallest task.

## Definition of done for the first combat prototype

- One sword attack has explicit startup, active, and recovery phases.
- The server rejects invalid or mistimed requests.
- A swept blade query does not tunnel through a thin target in the tested speed range.
- Actual intersected voxel IDs are mutated.
- No predefined limb detach logic is used.
- Repeated samples do not apply duplicate damage.
- At least the required hit-detection tests pass.
- The result is measurable and reproducible in Studio test sessions.

## Further references

- `references/swept-hit-detection.md`
- `references/attack-state-and-feel.md`
- `references/combat-test-matrix.md`
- `references/roblox-combat-integration.md`

If a task crosses into canonical voxel storage, connected-component analysis, physics debris, or replication, consult the voxel-destruction-engineering skill rather than duplicating its design.
