# Initial Feasibility and Prototype Brief

## Objective

Determine whether Roblox can support the desired voxel-level melee destruction at the intended visual fidelity and performance. Do not build the full game.

## Required research

1. Inspect current Roblox APIs and security/permission requirements for runtime mesh creation/editing.
2. Compare individual Parts, greedy meshing, EditableMesh, and hybrid rendering.
3. Compare individual cube physics, cohesive connected-component assemblies, and hybrid debris.
4. Explain how canonical voxel data remains independently destructible regardless of rendering.
5. Design swept-blade collision against a logical voxel grid.
6. Design connected-component labeling and support classification.
7. Identify server/client responsibilities and replication constraints.
8. Identify likely bottlenecks and how to measure them.

## Required minimal experiment

Build a small, deliberately low-detail voxel mannequin from a data structure. It must:
- Have a documented grid and voxel size.
- Allow selecting/removing any cell by coordinate.
- Rebuild its visual representation from canonical data.
- Show a debug view of occupied cells and removed cells.
- Run a full connected-component labeling pass.
- Have tests for indexing, removal, and connectivity.

Do not add combat, UI, progression, multiplayer, or final art in this experiment.

## Report

Provide:
- Current official Roblox documentation consulted, with links and access date.
- Candidate architecture and trade-off table.
- Minimal experiment plan.
- Exact tests and pass/fail criteria.
- Risks and unknowns.
- Recommendation with evidence.
- What must be proven before proceeding to sword cutting and physics.

Do not claim arbitrary cutting or realistic debris is proven by this initial experiment.
