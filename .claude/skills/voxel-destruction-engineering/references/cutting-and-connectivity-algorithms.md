# Cutting and Connectivity Algorithms

## 1. Sword movement is a swept-volume problem

A sword is not a point. It has length, width, thickness, and moves between poses. A single ray from the handle or blade tip is insufficient for robust cutting.

Track at least the previous and current weapon transforms while an attack is active. Define a blade-local cutting volume (for example, a thin box, capsule, or set of blade-edge segments). The sweep between previous and current poses approximates the volume traversed during that frame.

The exact method is a design choice:
- Multiple swept segments/capsules along the blade: straightforward approximation; tune sample spacing and thickness.
- Swept oriented box / convex volume: better geometric coverage, more complex intersection math.
- Substepped poses: useful when rotational motion is large; must be bounded and measured.

Do not confuse Roblox Workspace shapecasts with custom voxel-grid intersection. Workspace casts query BaseParts/Terrain; they do not automatically enumerate cells inside a logical voxel array. Use engine casts for world obstacles where appropriate, and custom math for the voxel model.

## 2. Broad phase and narrow phase

### Broad phase
Compute a world-space or grid-space AABB enclosing the swept blade volume. Convert it to a conservative voxel-coordinate range, clamp to model bounds, and enumerate only candidate cells.

A broad phase may return false positives. It must not produce false negatives.

### Narrow phase
Test each candidate voxel's axis-aligned cell box (in model-local grid space) against the swept blade volume.

Possible approaches:
- Segment/capsule vs AABB tests for sampled blade segments.
- OBB vs AABB separating-axis tests for a blade box at sampled poses.
- Conservative swept-volume approximation with validated error bounds.
- Continuous collision math for a more exact swept shape if the project requires it.

Document tolerances and voxel boundary semantics. If a blade exactly touches a cell boundary, define whether that counts as a hit. Avoid nondeterministic floating-point edge behaviour.

### Tunnelling
Fast weapon movement can pass through thin voxels between frames. Use a sweep or bounded substeps based on movement/rotation and voxel size. Test worst-case attack speed and frame-time spikes.

## 3. Damage resolution

Separate geometric intersection from gameplay outcome.

For each intersected voxel:
- Check it is occupied.
- Determine material and durability rules.
- Apply damage once per attack/mutation ID.
- Remove only when the damage rule says it is destroyed.
- Record the cut direction/contact point for debris impulse and effects.

Do not let rendering or particle effects decide damage. Avoid applying duplicate damage when a sweep reports the same cell across adjacent substeps.

## 4. Connected-component labeling

After removals, label connected sets of occupied cells.

### Adjacency rule
Choose one explicitly:
- **6-neighbour / face adjacency:** cells connect only through shared faces. Strictest and easiest to reason about for cube blocks.
- **18-neighbour:** face and edge adjacency.
- **26-neighbour:** face, edge, and corner adjacency.

These produce different results. A diagonal corner touch is disconnected under 6-neighbour but connected under 26-neighbour. Choose based on desired visual/structural behaviour and test it. Do not silently mix adjacency rules for gameplay and rendering.

### Breadth-first search / flood fill
For a correctness baseline:
1. Mark all occupied cells unvisited.
2. Scan occupied cells.
3. For each unvisited cell, start a queue.
4. Visit occupied neighbours under the chosen adjacency rule.
5. Collect cells into one component.
6. Compute bounds, count, mass and center of mass.

Use compact visited storage and an efficient queue (head/tail indices rather than repeated front-removal). Avoid allocating a new large table for every neighbour visit.

### Support classification
Connected does not necessarily mean supported. A component may be connected to the root but not physically supported by the ground, or it may touch the ground while detached from the character.

Define gameplay support explicitly:
- Root-connected component: connected to designated core/root voxels.
- Ground-supported component: contacts a support surface under a defined rule.
- Detached component: neither root-connected nor otherwise supported.
- Player-critical component: contains required locomotion/control voxels or a configured core.

Do not simply keep the largest component without validating the gameplay consequences. A small head/core component may be more important than a large foot/leg mass.

### Incremental algorithms
Deleting vertices from a connectivity graph is harder than adding them. Do not assume a simple local flood fill is always correct. Start with a full recomputation for correctness. Consider region-limited recomputation, union-find rebuilds, or chunk-level summaries only after profiling and with tests against the full baseline.

## 5. Determinism

For reproducible tests:
- Use stable coordinate ordering.
- Sort candidate cells before applying changes if mutation order could matter.
- Use stable component ordering.
- Keep random debris variation seeded or isolated from logical state.
- Ensure clients do not independently invent authoritative component outcomes.

## 6. Required geometry tests

- Horizontal, vertical, and diagonal cuts.
- Oblique / shallow-angle cuts.
- Blade tip, middle, and base contacts.
- Thin and thick blade volumes.
- Fast attacks with large frame-to-frame rotation.
- Grazing contact and exact cell-boundary contact.
- Repeated overlapping sweeps.
- Multiple cuts in one update window.
- Cut through a narrow bridge.
- Cut that removes no cells.
- Cut that removes the entire model.
