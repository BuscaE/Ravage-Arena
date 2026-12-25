# Architecture and Voxel Data Model

## 1. Canonical model

The voxel grid is the source of truth. Do not store the only copy of voxel existence in Parts or a mesh.

A voxel model needs:
- A local grid origin and orientation.
- A fixed voxel edge length in studs.
- Integer dimensions or a documented sparse-coordinate domain.
- Stable mapping from integer coordinate `(x, y, z)` to world/local position.
- Occupancy state.
- Material/appearance identifier.
- Optional per-voxel durability, temperature, damage, team/owner, or gameplay tags only when required.

Define the cell convention precisely. For example, coordinate `(i,j,k)` identifies a cell whose center is at `origin + basis * ((i+0.5, j+0.5, k+0.5) * voxelSize)`. Choose one convention and use it everywhere.

Use integer coordinates internally. Convert to floating-point world coordinates at system boundaries. Avoid using floating-point Vector3 positions as dictionary keys.

## 2. Storage options

Evaluate based on model size, density, mutation frequency, and query patterns:

### Dense flat array
Good for bounded, mostly filled humanoid volumes. Predictable memory and fast indexing. Requires careful bounds checks and index mapping.

Example mapping (choose and document axis order):
`index = x + sizeX * (y + sizeY * z)`

### Sparse map
Good for irregular or mostly empty volumes and large coordinate ranges. Higher per-entry overhead and potentially slower iteration.

### Chunked/hybrid
Partition the grid into fixed-size chunks. Useful for larger destructible environments or localized updates. Requires chunk boundary handling for connectivity and cuts.

Do not choose based on fashion. Prototype representative data and measure memory, iteration, and lookup cost.

## 3. Voxel identity and state

A voxel can be represented implicitly by its coordinate plus parallel arrays for occupancy/material/health, or explicitly by a record. Avoid one heavyweight Luau table per voxel if compact arrays meet the need.

Minimum logical states:
- `Occupied`
- `Removed`

Possible future states (only if gameplay needs them):
- `Damaged`
- `ReservedForMutation`
- `PendingRepresentationUpdate`

Prefer a small explicit state machine. A voxel must not be simultaneously removed and occupied.

For deterministic replication, assign a model ID and a stable integer cell index. Version mutations so old updates cannot overwrite newer state.

## 4. Transactions and mutation batches

A sword cut may affect many voxels. Treat it as one logical mutation batch:

1. Validate the model and attack.
2. Query candidate cells.
3. Determine exact intersected cells.
4. Resolve durability/material rules.
5. Apply removals in a controlled batch.
6. Increment model revision.
7. Recompute affected connectivity.
8. Commit visual/collision changes.
9. Emit a replication delta / presentation event.

If an operation fails after logical mutation, the canonical state must remain valid. Representation rebuilds should be recoverable from the canonical data.

Avoid yielding halfway through an inconsistent mutation unless the model has an explicit transaction/locking strategy.

## 5. Stable cluster identity

A connected component needs an identity for the destruction event. A simple prototype can use a canonical representative such as the minimum linear voxel index, but be aware that IDs can change after future cuts. For long-lived references, use generated component IDs plus a model revision and remapping table.

A component record should include:
- Component ID.
- Model revision.
- Voxel indices or a compact membership representation.
- Voxel count and bounds.
- Center of mass (weighted if materials differ).
- Whether it is connected to the supported/root region.
- Representation and physics handles (not canonical data).

## 6. Localized recomputation

Full-grid connected-component labeling is the correctness baseline. Optimize only after measuring.

Potential incremental strategy:
- Determine the cut's affected bounds.
- Expand the region enough to include possible connectivity paths.
- Recompute connected components in the affected region while preserving valid boundary connectivity.
- If the local algorithm cannot prove boundary correctness, fall back to a full scan.

Do not use a naive local flood fill that incorrectly declares a region detached because its connection path exits the local window.

## 7. Data/representation separation

Keep three models distinct:

1. **Logical model:** exact per-voxel state; authoritative.
2. **Visual model:** meshes/Parts/instances used to display the current state.
3. **Physical model:** assemblies/collision proxies used to simulate motion.

The visual and physical models may be coarser than the logical model only when the chosen fidelity mode permits it. The system must be able to regenerate visual and collision representations from logical state.

Document any temporary discrepancy during asynchronous rebuilds and prevent gameplay from relying on stale collision.
