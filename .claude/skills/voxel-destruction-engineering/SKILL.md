---
name: voxel-destruction-engineering
description: Engineer a genuinely voxel-level destructible-character and object system for Roblox. Use for voxel data models, sword/blade cutting, per-voxel damage and removal, connected-component analysis, structural support, debris physics, runtime geometry, replication, profiling, and destruction-system testing. This skill is specifically for arbitrary voxel destruction, not predefined limb detachment or generic damage/death systems.
---

# Voxel Destruction Engineering

## Purpose and fidelity contract

Build a Roblox destruction engine inspired by the *feel* of voxel-based melee destruction: a character is represented by a 3D arrangement of small cells; a weapon cuts through the arrangement; intersected cells are individually affected; surviving cells are re-evaluated for connectivity; detached material visibly separates and reacts physically.

The central contract is:

> **The voxel model is the source of truth. Every occupied voxel is individually addressable and independently eligible for damage/removal. Rendering and physics may be optimized, but they must not replace the voxel model with a handful of predefined body parts.**

Do not implement the feature as:
- A conventional humanoid with detachable head/arms/legs.
- A list of authored fracture seams.
- A death animation that hides the character.
- A health bar that triggers a generic ragdoll.
- A visual mesh that cannot be mapped back to individual voxels.
- A purely cosmetic effect that leaves gameplay collision and damage unchanged.

The goal is not to clone proprietary code or assets. Reproduce the desired gameplay behaviour using an original, Roblox-appropriate implementation.

## Read the right reference before acting

Load only the reference files relevant to the task:
- `references/architecture-and-data-model.md` — system boundaries, voxel representation, invariants.
- `references/cutting-and-connectivity-algorithms.md` — blade sweeps, voxel intersection, connected components.
- `references/roblox-platform-and-rendering.md` — Roblox-specific API constraints and representation trade-offs.
- `references/physics-and-character-behaviour.md` — cluster motion, character support, debris lifecycle.
- `references/networking-security-and-replication.md` — server authority and multiplayer synchronization.
- `references/testing-and-performance.md` — test matrix, benchmarks, profiling, acceptance gates.
- `references/development-workflow.md` — task discipline, review, decision records, completion reports.

Do not dump every reference into context automatically. Read the one(s) needed for the current task.

## Non-negotiable engineering principles

1. **Logical/visual/physical separation.** Keep voxel state independent from Roblox Instances, rendered meshes, and physics assemblies.
2. **Per-voxel identity.** Every voxel has a stable coordinate or ID, state, and material/appearance data. A merged mesh must never become the only record of what exists.
3. **Arbitrary geometry.** Cuts must work at arbitrary positions and orientations within the supported attack model; do not constrain cuts to body-part boundaries.
4. **Correctness before optimization.** Maintain a simple, testable reference implementation. Optimize only against measured bottlenecks and compare results to the reference.
5. **Explicit connectivity semantics.** Choose and document face/edge/corner adjacency. Do not silently change the rule.
6. **Physical result must match logical result.** If the data says a region detached, the visible and collision representations must not remain attached.
7. **No hidden platform assumptions.** Verify current Roblox API availability, permissions, limits, replication behaviour, and runtime restrictions against Creator documentation.
8. **Server authority for gameplay.** Clients may predict presentation, but the server validates attacks and owns authoritative destruction state in multiplayer.
9. **Bounded work.** Every expensive operation needs a budget, instrumentation, and a fallback or staged execution strategy.
10. **Evidence-based completion.** A script existing is not proof that the behaviour works. Report what was actually tested.

## First-use protocol: investigate before building

When entering a new project or starting the system:

1. Inspect the repository, Roblox place, existing modules, Studio connection, and project conventions.
2. Identify whether the task is research, prototype, implementation, optimization, or integration.
3. Read the relevant references in this skill.
4. Check current Roblox Creator documentation for any API used in the proposed design.
5. Produce a short technical proposal with:
   - requirement being solved;
   - candidate approaches;
   - risks and platform constraints;
   - smallest experiment that can disprove the approach;
   - measurements and pass/fail criteria.
6. Do not create a large production architecture before the smallest experiment passes.
7. Preserve a working baseline and record decisions.

For the initial feasibility study, explicitly compare:
- Small-scale individual voxel Parts as a correctness prototype.
- Logical voxel data plus greedy-meshed or otherwise merged visual surfaces.
- `EditableMesh`-based rendering where supported.
- Physics representations for detached individual voxels versus detached connected clusters.

Do not declare a winner in advance. The correct approach may be hybrid and may change between intact characters, active cut regions, and debris.

## Core system boundaries

Keep these responsibilities separate, with narrow documented interfaces:

- `VoxelModel`: canonical voxel state, coordinate conversion, bounds, queries, mutations, serialization.
- `WeaponSweep`: weapon pose history and swept blade volume.
- `CutQuery`: broad-phase candidate lookup and narrow-phase voxel intersection.
- `DamageResolver`: damage/material rules and removal decisions.
- `Connectivity`: connected-component analysis and structural support classification.
- `RepresentationBuilder`: visual geometry and collision representation.
- `DebrisController`: detached-region physics, lifetime, pooling, cleanup.
- `CharacterController`: locomotion, balance/support, attacks, stagger, death/recovery.
- `DestructionAuthority`: server validation and authoritative state changes.
- `ReplicationCodec`: compact deltas, snapshots, versioning and resynchronization.
- `Profiler/Telemetry`: timings, counts, memory and budget violations.

These are conceptual boundaries, not a demand to create one ModuleScript per name immediately. Avoid premature abstraction. A prototype can combine modules, but keep the responsibilities conceptually distinct.

## Required invariants

Document and test these invariants:

- Each voxel coordinate maps to exactly one logical cell within a model's grid.
- A removed voxel cannot be damaged or removed again.
- Voxel world position is derived from one documented transform and voxel size.
- Visual geometry is derived from logical voxel state, never the reverse.
- Collision queries and damage use the same authoritative voxel state.
- A cut updates logical state before downstream representations are committed, or uses a clearly defined transaction so observers cannot see contradictory states.
- Every detached component has a deterministic identity for the lifetime of the destruction event.
- Repeated cuts, simultaneous hits, and delayed replication cannot resurrect removed voxels.
- Cleanup removes temporary Instances, constraints, event connections, and cached references.
- Failed mesh/physics generation cannot corrupt the canonical voxel model.

## Implementation quality bar

Use typed Luau where practical. Validate inputs and indices. Avoid hidden global state, magic constants, unbounded loops, and per-frame allocations without evidence. Keep hot paths small and measurable. Make tunable parameters explicit in configuration. Add comments for non-obvious mathematical reasoning, not for every line.

Do not:
- Trust client-supplied hit lists or voxel IDs.
- Assume `Touched` is authoritative weapon hit detection.
- Run a full connected-component scan every frame.
- Rebuild an entire character mesh after every individual voxel mutation unless benchmarks justify it.
- Create one physics body per voxel by default without a measured reason.
- Merge debris into rigid clusters if doing so visibly violates the required cube-by-cube destruction behaviour.
- Use `EditableMesh` without checking current published-experience permissions and limits.
- claim a multiplayer or performance property that has not been tested.

## Definition of done

A feature is done only when:
1. Its behaviour is implemented.
2. Its relevant automated or reproducible tests pass.
3. It has been exercised in Roblox Studio where applicable.
4. Logical state, visible geometry, and collision agree.
5. Performance measurements are recorded for performance-sensitive work.
6. Known limitations and untested cases are reported.
7. The next step is explicit.

At the end of every task, provide:
- Summary of changes.
- Files/modules touched.
- Tests actually run and outcomes.
- Measurements, including test setup.
- Known limitations and risks.
- Whether the result meets the acceptance criteria.
- Recommended next task.

Never state “fully working” when only static inspection or partial testing has been performed.
