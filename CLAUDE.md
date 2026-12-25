# Project Instructions — Voxel Melee Destruction

## Project identity

This is a Roblox melee-combat game inspired by physics-driven voxel destruction. Its defining mechanic is that character bodies are made from individually addressable voxels. Sword contact must affect the actual intersected voxels, and destruction must be visible as pieces breaking away and falling or separating.

The project is not a conventional character-combat game with detachable limb models. Do not replace the core mechanic with predefined body parts, fixed fracture seams, scripted limb removal, a generic ragdoll, or visual-only damage.

## Source-of-truth hierarchy

1. Canonical voxel state is authoritative for voxel occupancy and damage.
2. Server-owned combat and mutation logic decides what changes.
3. Structural connectivity determines which voxel groups remain connected.
4. Physics representations express the consequences of those changes.
5. Render meshes, effects, animations, and sounds communicate the result but do not define it.

If two systems disagree, do not patch the symptom with another representation. Find and fix the source-of-truth violation.

## Installed project skills

Use these skills for their relevant tasks:
- `voxel-destruction-engineering`: voxel data, cuts, connectivity, physics consequences, rendering architecture, replication, tests.
- `voxel-combat-engineering`: melee attack lifecycle, swept hit detection, combat validation, damage profiles, combat tests.
- `body-integrity-survival`: use whenever voxel destruction changes survival, movement, or weapon eligibility.
- `roblox-performance-engineering`: profiling, budgets, rendering/physics/network optimization.

Read the main `SKILL.md` first, then only the reference files relevant to the current task.

## Body integrity and survival rules

Apply these rules exactly:

| Structural condition | Required result |
|---|---|
| One leg lost | Alive; hopping locomotion |
| Both legs lost | Immediate death |
| One arm lost | Alive; no two-handed weapons |
| Both arms lost | Alive; can still kick |
| Head destroyed or severed | Immediate death |
| Fatal torso split | Immediate death |

- Do not add crawling, a downed state, or other survival states without explicit approval.
- Determine limb functionality from canonical voxel integrity and connectivity, not predefined limb models or detach events.
- Evaluate body status once per completed mutation batch and publish a revisioned status snapshot consumed by movement and combat.

## Development philosophy

- Work in small, reviewable tasks.
- Prove feasibility before building a large architecture.
- Prefer one end-to-end vertical slice over many disconnected systems.
- Do not add features merely because they are common in other Roblox games.
- Do not make speculative rewrites.
- Do not install or add another Studio bridge, MCP server, plugin, or framework without checking what is already configured.
- Preserve existing project conventions unless there is a measured or correctness-based reason to change them.
- Use Luau strict typing where practical and keep modules cohesive.
- Avoid unnecessary comments, abstractions, dependencies, and premature generalization.

## Task protocol

For every task:

1. Inspect the current project state and relevant scripts before editing.
2. Identify the smallest concrete objective. If the task is too broad, split it before implementation; do not silently build several phases at once.
3. State assumptions and any missing dependency. When uncertain, ask one focused question rather than making a high-impact assumption.
4. Propose the intended files/modules and interfaces.
5. Implement only the agreed scope.
6. Run the narrowest relevant tests, then broader regression tests if available.
7. Inspect the actual Studio result when the task affects the scene or runtime behavior.
8. Report using the completion report format below.

## Token and context discipline

- Do not repeatedly restate the whole project brief.
- Inspect targeted files; avoid full-repository, full-scene, or full-project scans when a focused inspection will answer the question.
- Keep reports concise but include evidence.
- Do not generate large documentation files unless requested or needed to preserve an architectural decision.

## Engineering gates

### Gate 0 — Feasibility
Before building the full game, prove that the target platform can support:
- a canonical voxel character representation;
- a sword sweep that identifies actual intersected voxels;
- removal of those voxels;
- connected-component separation;
- a convincing physical consequence;
- acceptable performance in a small repeatable test.

If any part fails, report the exact failure and alternatives. Do not hide a failure behind a visual trick.

### Gate 1 — Voxel prototype
A small test character can be represented as voxels, queried, mutated, and rebuilt without corrupting the canonical state.

### Gate 2 — Structural prototype
After a cut, connectivity is recomputed correctly and disconnected voxel groups are identified.

### Gate 3 — Physics prototype
Detached groups receive a physical representation and behave convincingly within a defined budget.

### Gate 4 — Combat prototype
One sword attack has explicit phases, server validation, swept hit detection, and deterministic voxel mutation.

### Gate 5 — Multiplayer prototype
Two or more clients see consistent authoritative outcomes under realistic latency.

### Gate 6 — Performance and content
Only after the core loop works should the project expand into additional weapons, arenas, progression, cosmetics, and larger content systems.

## Architecture constraints

- Keep data, algorithms, Roblox adapters, and presentation separate.
- Avoid coupling voxel truth to a particular render mesh or BasePart layout.
- Use stable voxel identifiers or stable grid coordinates.
- Track revisions when asynchronous rebuilds or network deltas can become stale.
- Keep expensive work local to affected regions where possible.
- Make limits and overload behavior explicit.

## Definition of a good task result

A task is complete when:
- the requested behavior exists in the project;
- the relevant tests or Studio checks were actually run;
- no core invariant was violated;
- performance implications were considered;
- the completion report is delivered.

## Required completion report

Use this structure:

**Result:** completed / partial / blocked  
**Changed:** exact files and modules  
**Verified:** exact tests, commands, or Studio observations and their results  
**Performance:** measurements or “not measured”  
**Risks / limitations:** concrete items  
**Next task:** one smallest useful, unambiguous next step

Never claim something works, or report “all done”, when code was only written but not executed or inspected.
