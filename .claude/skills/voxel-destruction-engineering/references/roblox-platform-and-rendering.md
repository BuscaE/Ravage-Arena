# Roblox Platform and Rendering Notes

## 1. Verify current platform behaviour

Roblox APIs, capabilities, limits, and security settings can change. Before implementation, check current Creator Hub documentation for:
- EditableMesh and AssetService.
- MeshPart collision and mesh generation.
- BasePart assemblies and constraints.
- WorldRoot raycasts and shapecasts.
- Network ownership and server/client security.
- MicroProfiler and performance tools.
- Experience security settings and API permissions.

Do not treat this file as a substitute for current API documentation.

Useful official starting points:
- EditableMesh: https://create.roblox.com/docs/reference/engine/classes/EditableMesh
- Physics: https://create.roblox.com/docs/physics
- Assemblies: https://create.roblox.com/docs/physics/assemblies
- Network ownership: https://create.roblox.com/docs/physics/network-ownership
- Security and network ownership: https://create.roblox.com/docs/scripting/security/network-ownership
- Raycasting: https://create.roblox.com/docs/workspace/raycasting
- WorldRoot: https://create.roblox.com/docs/reference/engine/classes/WorldRoot
- Performance optimization: https://create.roblox.com/docs/performance-optimization
- MicroProfiler: https://create.roblox.com/docs/performance-optimization/microprofiler

## 2. Representation candidates

### A. Individual Parts
Best for:
- First correctness prototype.
- Debug visualization of each cell.
- Small voxel counts.
- Individual debris pieces when the count is bounded.

Risks:
- Instance count, physics, collision, replication, and rendering overhead.
- Large numbers of active unanchored parts can be expensive.
- Not a production choice until benchmarked.

### B. Greedy meshing / merged surfaces
Best for:
- Rendering intact voxel surfaces efficiently.
- Rebuilding affected regions or chunks.
- Reducing visible geometry while preserving exact logical voxels.

Risks:
- Rebuild cost after cuts.
- Material/color boundaries can prevent merging.
- Internal faces and normals must be correct.
- A merged mesh cannot be the only source of voxel identity.

### C. EditableMesh
Potentially useful for runtime mesh creation/manipulation. Verify current restrictions before depending on it:
- Published experiences may require enabling Mesh/Image APIs in experience security settings.
- Asset ownership/sharing permissions may constrain loading/editing existing assets.
- Client memory budgets and geometry limits apply.
- Current documentation describes limits and batch APIs; verify the exact current values at implementation time.
- Visual edits and collision updates are distinct concerns; collision regeneration may have a different cost and workflow.
- Do not assume edits automatically replicate to every client.

Treat EditableMesh as one candidate, not the predetermined solution.

### D. Hybrid
Likely worth testing:
- Logical voxel array is canonical.
- Intact body uses merged visual geometry.
- Active cut region updates incrementally or rebuilds in batches.
- Detached chunks use one or more physical representations.
- Small debris may use individual cube Parts if visual fidelity needs it.
- Far/settled debris may be simplified or pooled under explicit rules.

The hybrid must be evaluated against the actual target look. If a cluster is represented as one rigid body, its cubes move together. That may be acceptable for some fragments but may not reproduce individual cube scatter. Test both.

## 3. Collision representation

Do not assume the visual mesh must also be the gameplay collision mesh.

Options include:
- Per-voxel collision during the prototype.
- Coarse collision proxies for intact characters.
- Per-cluster collision after separation.
- Short-lived individual voxel collisions for nearby debris.

Collision must update consistently with the logical cut. Stale collision that still blocks a sword or player after voxels are removed is a correctness bug.

## 4. Roblox physics concepts

Roblox simulates BaseParts as rigid bodies; connected Parts can form assemblies through joints/constraints. Assemblies are useful for efficient rigid motion, but an assembly behaves as one rigid body. If individual cubes must scatter independently, they cannot all remain welded into one rigid assembly after separation.

Use physics assemblies intentionally:
- One assembly per connected rigid fragment when fragment cohesion is desired.
- Independent Parts or smaller assemblies when cube-by-cube scatter is required.
- A mixed approach if tests show it best balances fidelity and performance.

Do not rely on `Touched` alone for authoritative sword hit detection. Validate attacks and hit geometry on the server.

## 5. Platform constraints are architecture inputs

Before locking a design, record:
- Required experience security toggles.
- Runtime permissions/capabilities.
- Editable geometry limits.
- Mesh collision update costs.
- Client/server memory budgets.
- Network ownership behaviour.
- Whether required operations run on server, client, or both.
- Whether the chosen geometry can be replicated or must be reconstructed from data.

If a required capability is unavailable in the target experience, stop and redesign before building dependent systems.
