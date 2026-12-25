---
name: roblox-performance-engineering
description: Profile, budget, and optimize Roblox voxel destruction, combat, rendering, physics, networking, and server workloads without weakening authoritative voxel-level destruction. Use before and during performance work.
---

# Roblox Performance Engineering

## Mission

Keep the game responsive and scalable while preserving the defining mechanic: individual voxels are authoritative and individually destructible. Performance work must not quietly replace voxel truth with predefined body parts, fake cuts, or visual-only damage.

This skill is a measurement and optimization discipline, not permission to redesign core gameplay without evidence.

## Core rules

1. Measure before optimizing.
2. Profile the actual bottleneck, not the most visually obvious subsystem.
3. Preserve canonical voxel state and exact mutation semantics.
4. Optimize representations and work scheduling before removing required gameplay fidelity.
5. Set explicit budgets for CPU, memory, physics bodies, draw calls, network traffic, and debris.
6. Test on representative low-end devices and realistic multiplayer scenarios.
7. Treat worst-case destruction as a first-class benchmark.
8. Every optimization needs a correctness regression test.
9. Keep debug instrumentation available behind a development flag.
10. Report before/after measurements, test conditions, and tradeoffs.

## Performance budgets

Create a project budget document before broad implementation. At minimum, track:
- client frame time and frame-time spikes;
- server frame time and simulation step cost;
- memory by subsystem;
- active character voxel count;
- visible voxel surface complexity;
- number of rendered instances / mesh parts;
- active physical debris bodies;
- collision query time;
- connectivity analysis time;
- mutation time;
- replication bytes and event frequency;
- join, spawn, and cleanup time.

Do not invent target values without knowing target platform and desired frame rate. Establish provisional targets, measure a representative baseline, then agree final gates.

## Separate four costs

### 1. Authoritative data cost
Voxel storage, mutation, damage state, chunk lookup, connectivity, and snapshots.

### 2. Visual cost
Mesh generation, mesh updates, materials, transparency, effects, and draw submission.

### 3. Physics cost
Collision geometry, moving assemblies, loose debris, constraints, contacts, and solver work.

### 4. Network cost
Attack requests, mutation deltas, snapshots, replication frequency, and client correction.

Do not assume that reducing one cost improves another. For example, one mesh can reduce rendering overhead while collision and mutation remain separate.

## Preferred optimization order

1. Instrument and reproduce the slow case.
2. Remove accidental repeated work and redundant allocations.
3. Restrict operations to affected chunks or local regions.
4. Batch visual updates.
5. Use a compact authoritative representation.
6. Use efficient surface extraction / greedy meshing where appropriate.
7. Separate visual mesh from collision representation.
8. Schedule expensive connectivity or rebuild work under explicit limits without making state inconsistent.
9. Pool short-lived effects and reusable objects where profiling justifies it.
10. Introduce distance/visibility tiers for non-authoritative visuals.
11. Reduce debris simulation using documented fidelity tiers.
12. Reassess architecture only with measurements and correctness evidence.

## Fidelity tiers

A tier may change how a result is rendered or simulated, but not what the authoritative voxel mutation means.

Acceptable examples:
- distant debris uses simplified visuals;
- debris beyond a range is represented by a low-cost effect and then cleaned up;
- collision is simplified for a detached cluster while the voxel record remains accurate;
- visual mesh updates are batched for a short interval while authoritative state changes immediately.

Not acceptable:
- distant hits secretly remove whole limbs;
- a cut is shown but canonical voxels remain unchanged;
- the server replaces actual voxel intersection with a predefined limb hitbox;
- optimization changes which voxels a validated attack is allowed to destroy without documenting a gameplay rule change.

## Roblox-specific discipline

- Use MicroProfiler and Developer Console statistics to identify frame spikes and subsystem costs.
- Measure both client and server.
- Test with multiple clients and realistic latency.
- Treat BaseParts, assemblies, constraints, collision, and network ownership as separate costs.
- Avoid one physical BasePart per voxel as an assumed final architecture without profiling.
- Evaluate EditableMesh and other mesh approaches against current platform restrictions, memory limits, permissions, and collision requirements.
- Keep collision geometry independent from render geometry when appropriate.
- Use streaming and visibility approaches only where they fit the game's authoritative simulation model.
- Re-check current Roblox Creator Hub documentation before depending on limits or API details.

## Required benchmark scenarios

1. Idle character, no destruction.
2. One character receiving a small cut.
3. One cut creating multiple disconnected voxel components.
4. Several characters fighting simultaneously.
5. High debris count after a large destruction event.
6. Repeated attacks against already damaged structures.
7. Respawn and cleanup after destruction.
8. Multiplayer replication under latency.
9. Worst-case view with multiple destroyed characters visible.
10. Low-end client device or conservative emulation profile.

For each scenario capture:
- device / Studio settings;
- client and server frame time;
- memory;
- instance / mesh counts;
- physical body count;
- voxel count and mutations;
- connectivity duration;
- replication volume;
- visible artifacts or correctness failures.

## Optimization review checklist

Before accepting an optimization, answer:
- What exact metric was bad?
- What trace or measurement proves the cause?
- What changed?
- Which correctness tests were added or rerun?
- Does authoritative voxel state remain unchanged in meaning?
- What is the measured before/after result?
- What new failure mode or fidelity compromise was introduced?
- Does it improve the worst-case scenario, not just an easy scene?

## Definition of done

An optimization is complete only when:
- the original bottleneck is reproduced and measured;
- the change improves the target metric under the same test conditions;
- correctness tests pass;
- no unapproved gameplay-fidelity shortcut was introduced;
- regression measurements are recorded;
- limitations and platform scope are documented.

## Further references

- `references/profiling-and-budgets.md`
- `references/rendering-and-mesh-strategy.md`
- `references/physics-and-debris-budgets.md`
- `references/multiplayer-performance.md`
- `references/benchmark-report-template.md`
