# Testing, Profiling, and Acceptance Criteria

## 1. Test layers

### Pure logic tests
Test grid indexing, coordinate transforms, cut candidate selection, intersection, damage resolution, connectivity, component bounds, and serialization without Roblox physics where possible.

### Roblox integration tests
Test actual Parts/meshes, collision, constraints, physics, runtime mesh APIs, cleanup, and Studio behaviour.

### Multiplayer tests
Use multiple clients in Studio or a controlled test environment. Verify server authority, replication order, late join, and consistency.

### Performance tests
Use repeatable scenarios with recorded setup. Do not compare results from different machines or test conditions as if they were equivalent.

## 2. Geometry correctness matrix

At minimum:
- No contact.
- One voxel contact.
- Blade tip / middle / base contact.
- Horizontal / vertical / diagonal cuts.
- Shallow-angle grazing cut.
- Blade exactly on voxel boundary.
- Blade crossing multiple cells in one frame.
- Fast rotation and high translation.
- Repeated overlapping sweep.
- Simultaneous hits.
- Cut outside grid bounds.
- Rotated voxel model.
- Non-cubic grid dimensions.

For each, verify the exact set of removed voxel coordinates against an expected result or a slow reference method.

## 3. Connectivity matrix

At minimum:
- Fully intact model.
- One removed surface voxel.
- A one-cell bridge removed.
- Two equal components.
- One large and one small component.
- Multiple fragments.
- Diagonal-only contact under each selected adjacency rule.
- Internal cavity.
- Narrow tunnel.
- Component connected through a path outside a local recompute window.
- Empty model.
- Single remaining voxel.
- Repeated cuts and component ID changes.

Compare optimized connectivity to a full-grid baseline.

## 4. State consistency checks

After every mutation in tests:
- Count occupied voxels.
- Ensure no duplicate cell identities.
- Ensure removed cells are not rendered/collidable.
- Ensure every rendered voxel maps to occupied logical data.
- Ensure every physical fragment maps to a known component.
- Ensure total mass/voxel count is conserved except for intentionally removed voxels.
- Ensure model revision increments exactly as specified.

## 5. Performance scenario ladder

Do not set arbitrary “good” limits without target hardware and visual quality goals. Build a benchmark ladder:
- Tiny mannequin / low voxel count.
- Medium mannequin.
- High-detail mannequin.
- Several intact characters.
- One character under repeated cuts.
- Multiple simultaneous destruction events.
- Maximum expected arena debris.
- Long-running session with repeated spawn/destroy/reset.

Record:
- Voxel count.
- Candidate cells per cut.
- Cells actually intersected.
- Connectivity time.
- Geometry build/update time.
- Collision rebuild time.
- Number of Instances.
- Number of active assemblies.
- Memory before/after repeated cycles.
- Client and server frame time.
- Network bytes/event and event frequency.

## 6. Profiling workflow

Use Roblox MicroProfiler and other current Studio performance tools. Capture frame-time spikes, not only average FPS. A single long mesh rebuild or connectivity pass can create visible stutter even if average FPS looks fine.

For each optimization:
1. Record baseline.
2. Identify measured bottleneck.
3. Change one major factor.
4. Repeat same scenario.
5. Compare correctness and performance.
6. Keep or revert based on evidence.

## 7. Prototype acceptance gates

### Gate A — Data model
- Generate a simple voxel mannequin.
- Query and remove any chosen cell by coordinate.
- Rebuild visual representation from data.
- Pass coordinate/index invariants.

### Gate B — Arbitrary cutting
- Sweep a blade through the mannequin.
- Correct intersected voxels are removed.
- Fast and diagonal swings do not tunnel.
- No non-intersected cells are removed outside defined tolerances.

### Gate C — Connectivity
- Surviving components are labeled correctly.
- Narrow bridges and diagonal contacts behave according to documented adjacency.
- Results match full baseline tests.

### Gate D — Physical separation
- Detached components visibly separate.
- No double-rendering or stale collision.
- Debris does not explode, teleport, or remain welded contrary to the selected fidelity target.

### Gate E — Combat integration
- Player and enemy use the same destruction rules.
- Damage and hit results are repeatable.
- Combat remains responsive during destruction.

### Gate F — Performance
- Representative multi-character tests meet agreed frame-time and memory budgets on target devices.
- Repeated reset/destruction does not leak Instances or memory.
- Budget limits and degradation policy are documented.

Do not skip gates. If a gate fails, fix the underlying system before adding content.
