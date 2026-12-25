---
name: body-integrity-survival
description: Design and implement voxel-derived character survival, vital structure evaluation, limb functionality, movement adaptation, weapon eligibility, and death rules for the voxel melee destruction Roblox game. Use whenever damage changes what a character can do or whether they survive.
---

# Body Integrity & Survival Engineering

## Mission

Determine whether a character is alive and which gameplay capabilities remain after actual voxel destruction. This system must derive its decisions from the canonical voxel structure and structural connectivity. It must not depend on conventional health alone, predefined detachable limb objects, or scripted limb-removal events.

The game's survival rules are intentionally simple. Do not add crawling, a downed state, limb regeneration, medical systems, or extra survival states unless the user explicitly requests them.

## Authoritative survival rules

These are design requirements, not suggestions:

| Structural condition | Required result |
|---|---|
| One leg is lost / nonfunctional | Character survives and uses hopping locomotion |
| Both legs are lost / nonfunctional | Immediate death |
| One arm is lost / nonfunctional | Character survives; two-handed weapons are unavailable |
| Both arms are lost / nonfunctional | Character survives; kicking remains available |
| Head is destroyed or structurally severed | Immediate death |
| Torso is split into fatal upper/lower sections | Immediate death |

Arms are never a death condition under the current design. A character with no arms can still kick. Do not infer death from total limb count.

Both legs lost means immediate death. Do not implement crawling or continued combat in that condition.

## Non-negotiable architecture

1. **Voxel source of truth:** canonical voxel occupancy and damage are authoritative.
2. **Structural evaluation:** use voxel connectivity and integrity analysis to determine whether anatomical functions remain viable.
3. **No predefined limb detachment:** do not make a `LeftArm` Part, `RightLeg` Model, limb hitbox, or scripted detach event the authority for survival.
4. **Anatomical metadata is allowed:** voxels may carry semantic region labels or be classified by spatial masks (head, torso, left arm, right arm, left leg, right leg). These labels describe functional anatomy; they are not detachable limb objects or predetermined fracture seams.
5. **Damage is not automatically loss:** a partially damaged but still connected and functional limb is not necessarily lost.
6. **Connectivity matters:** a region counts as present only if enough of its relevant voxels remain structurally connected to the appropriate body anchor and meet its configured integrity criteria.
7. **One evaluator:** derive a single body-status snapshot after a batch of voxel mutations. Movement, weapons, animation, and death consume that snapshot; they must not each invent their own damage rules.
8. **Deterministic transitions:** identical voxel state and configuration must produce identical survival and capability results.
9. **No unnecessary complexity:** implement only the rules in this skill. Do not add speculative medical or survival mechanics.

## Conceptual model

Keep these concepts separate:

### Anatomical regions

Semantic classifications of voxel coordinates:
- head;
- torso;
- left arm;
- right arm;
- left leg;
- right leg.

The classification should be generated from the character's voxel layout or authored voxel mask. It must not require six separate physical limb models.

### Structural connectivity

Connectivity determines which occupied voxels form components. Use the voxel engine's canonical adjacency convention. Do not introduce a second incompatible connectivity algorithm in this skill.

### Functional anchors

Each anatomical region needs a defined functional connection or anchor:
- head: connection to the upper torso / neck attachment region;
- each arm: connection to the shoulder region of the torso;
- each leg: connection to the hip region of the torso;
- torso: critical internal structural connection between upper and lower torso regions.

Anchors are logical voxel regions or coordinate masks, not physical joints or fixed cut planes.

### Integrity thresholds

A region may be considered nonfunctional if too much of its required structure has been destroyed, even if a tiny voxel bridge remains. Thresholds must be explicit, configurable, and tested. Do not invent final percentages without a prototype and tuning evidence.

The initial implementation should prefer simple, explainable rules:
- required anchor connection exists;
- a minimum fraction or minimum count of required voxels remains;
- critical local structures remain intact where applicable.

Avoid sophisticated biomechanical simulation unless later requested.

## Evaluation rules

After authoritative voxel mutations and structural connectivity updates, produce one `BodyStatus` snapshot. Suggested fields:

- `IsAlive`
- `DeathReason`
- `HeadFunctional`
- `TorsoFunctional`
- `LeftArmFunctional`
- `RightArmFunctional`
- `LeftLegFunctional`
- `RightLegFunctional`
- `ArmCount`
- `LegCount`
- `CanUseTwoHandedWeapons`
- `CanUseOneHandedWeaponLeft`
- `CanUseOneHandedWeaponRight`
- `CanKick`
- `LocomotionMode`
- `VoxelRevision`

Use project naming conventions and Luau types. The fields above are a conceptual contract, not a demand to duplicate existing project structures.

### Evaluation order

Use a documented, deterministic order:

1. Read a consistent canonical voxel revision.
2. Obtain connected components from the voxel engine.
3. Classify surviving voxels by anatomical region.
4. Evaluate head viability and head-to-torso connection.
5. Evaluate fatal torso continuity.
6. Evaluate left/right arm functionality.
7. Evaluate left/right leg functionality.
8. Apply death rules before deriving non-death capabilities.
9. Derive movement and weapon capabilities.
10. Publish one immutable or versioned status snapshot.

If head or torso death conditions are met, mark the character dead immediately. If both legs are nonfunctional, mark the character dead immediately. Do not briefly apply hopping or weapon capabilities after a fatal result.

## Detailed rule interpretation

### Head

Death occurs if the head's vital voxel structure is destroyed below its configured viability threshold or the head becomes structurally severed from the torso. A small cosmetic chip should not automatically kill the character. Define the minimum viable head structure and attachment mask explicitly.

### Torso

The torso is the central vital structure. Death occurs when a cut creates a fatal separation between upper and lower torso structure, or destroys the required critical torso integrity.

Do not implement this as a fixed horizontal fracture plane. Evaluate actual voxel topology and continuity between logical upper-torso and lower-torso anchor regions. A one-voxel bridge should not necessarily preserve life if it falls below the configured structural integrity threshold.

The prototype must demonstrate:
- a shallow torso cut that is nonfatal;
- a complete upper/lower separation that is fatal;
- a narrow accidental voxel bridge that does not incorrectly preserve life when below the configured threshold.

### Arms

An arm is functional when its required voxel structure and shoulder connection remain above configured viability thresholds.

- Exactly one functional arm: survive; disable two-handed weapons.
- Zero functional arms: survive; disable arm-dependent weapons; keep kicking available.
- Do not kill the player for losing either or both arms.

### Legs

A leg is functional when its required voxel structure and hip connection remain above configured viability thresholds.

- Two functional legs: normal locomotion.
- Exactly one functional leg: hopping locomotion.
- Zero functional legs: immediate death.

Do not add crawling when both legs are lost.

## Capability integration

Combat and movement must consume the same status snapshot.

### Weapons

Weapon definitions should state their required capabilities, such as:
- `TwoHands`
- `LeftHand`
- `RightHand`
- `Kick`

The evaluator determines whether the character satisfies the requirement. Do not hardcode special checks for every weapon in separate scripts.

Required behavior:
- one missing arm disables two-handed weapons;
- both missing arms disable hand-operated weapons;
- kicking remains available with zero functional arms.

If a one-handed weapon supports either hand, the weapon system may choose an available hand according to its own rules.

### Movement

Use a locomotion mode derived from leg functionality:
- two legs: normal;
- one leg: hop;
- zero legs: dead.

The hop controller should be a movement implementation, not a second survival evaluator. Do not let animation state decide whether the player has a leg.

### Animation and presentation

Animations and effects represent the current authoritative status. They do not determine it. When status changes, update the relevant animation and weapon availability from the same status revision.

## Update timing and consistency

A single sword swing may remove many voxels. Do not recalculate body status after each voxel one by one. Apply the mutation batch, update structural connectivity, then evaluate body status once for the resulting revision.

Use revision numbers so stale asynchronous calculations cannot overwrite a newer body status. If structural analysis is temporarily pending, define a safe and deterministic policy; do not allow clients to decide survival locally.

## Testing requirements

Test at least:
- minor head damage that remains above threshold;
- head destroyed below threshold;
- head detached from torso;
- shallow torso damage;
- torso fully separated into upper/lower sections;
- torso with a weak one-voxel bridge;
- one arm lost;
- both arms lost;
- one leg lost;
- both legs lost;
- partial limb damage that remains functional;
- limb still present visually but disconnected;
- multiple voxels removed in one attack;
- two attacks that mutate the same character in close succession;
- stale body-status result arriving after a newer voxel revision.

Assert both survival state and capability state. For example, after both arms are lost, assert `IsAlive == true` and `CanKick == true`.

## Implementation workflow

1. Read project `CLAUDE.md`, voxel destruction skill, and combat skill.
2. Inspect the existing voxel representation and connectivity API.
3. Identify how anatomical voxel regions and anchor masks are currently represented.
4. Propose the smallest status evaluator that can implement the rules.
5. Agree provisional thresholds and document them as tuning parameters.
6. Implement pure evaluation logic separated from Roblox presentation.
7. Add deterministic tests for all required cases.
8. Connect the status snapshot to movement and weapon eligibility.
9. Verify behavior in Studio with actual voxel cuts.
10. Report exact tests, thresholds, changed files, and unresolved edge cases.

## Definition of done

- Survival is computed from actual voxel state and connectivity.
- No predefined limb detach event or limb model is authoritative.
- The six required survival rules work exactly as specified.
- One leg produces hopping; two missing legs cause immediate death.
- One missing arm disables two-handed weapons; two missing arms still allow kicking and do not kill.
- Head destruction/severance and fatal torso separation cause immediate death.
- Status updates are revision-safe and evaluated after mutation batches.
- Automated tests cover the required cases.
- Thresholds and limitations are documented.

## References

- `references/anatomical-voxel-classification.md`
- `references/torso-and-head-vitality.md`
- `references/capability-contract.md`
- `references/test-cases.md`
