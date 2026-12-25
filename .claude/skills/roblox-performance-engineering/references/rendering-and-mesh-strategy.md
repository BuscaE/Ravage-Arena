# Rendering and Mesh Strategy

## Separate truth from representation

The canonical voxel grid is authoritative. Render meshes are derived representations and can be rebuilt. A rendering optimization must never become the only record of which voxels exist.

## Candidate representations

### Individual Parts
Advantages: easy to inspect and prototype. Disadvantages: high instance count, replication overhead, and physics/collision cost if used indiscriminately. Suitable for a tiny diagnostic prototype, not automatically suitable for a full character.

### Greedy meshing / surface extraction
Merge adjacent exposed voxel faces into larger surfaces. This can reduce geometry and draw overhead while preserving the underlying grid. Rebuild only affected chunks or regions where possible.

### EditableMesh
Can support runtime mesh editing, but API availability, permissions, memory, vertex/triangle limits, and collision behavior must be checked against current Creator Hub documentation and target experience settings. Do not assume visual mesh updates automatically update collision.

### Hybrid
A likely candidate for experimentation: canonical voxel data, chunked render meshes, simplified collision proxies, and selectively physicalized detached components. This is a hypothesis to test, not a predetermined architecture.

## Mesh update discipline

- Mark dirty chunks after mutation.
- Coalesce multiple mutations before rebuilding.
- Rebuild only affected surfaces.
- Avoid rebuilding the entire character after every voxel change.
- Track mesh generation time and memory.
- Keep revision numbers so stale asynchronous rebuilds cannot overwrite newer state.
- Ensure seams between chunks do not create holes or duplicate faces.

## Collision

Render geometry, collision geometry, and authoritative voxel intersection are different concerns. A simplified collision proxy can be acceptable for general movement if combat still uses the required voxel-level query. Document which system answers which question.
