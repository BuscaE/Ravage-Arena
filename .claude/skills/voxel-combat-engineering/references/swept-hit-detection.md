# Swept Hit Detection

## Why a single ray is insufficient

A sword is an extended object moving through space. A ray from the hilt, tip, or centerline can miss the volume occupied by the blade. Sampling only the current frame can tunnel through thin targets when the blade travels farther than a target thickness between samples.

Use a conservative broad phase and a precise narrow phase.

## Practical hierarchy

1. Record the previous and current weapon transforms for the simulation step.
2. Construct a swept broad-phase volume that encloses the blade at both poses and the path between them.
3. Query candidate target bounds or voxel chunks.
4. Transform candidate geometry into the target voxel grid's local coordinates.
5. Test candidate voxel AABBs against the swept blade representation.
6. Deduplicate voxel IDs.
7. Sort results by a stable key (for example, contact parameter then voxel ID).
8. Submit candidates to authoritative damage resolution.

A capsule chain along the blade is often a useful first prototype. It is an approximation, so measure its false positives and false negatives against known geometry. Increase sample density or use a more exact swept volume if required.

## Moving target consideration

If the target moves during the same interval, a test in only the target's current pose can be wrong. Choose and document one policy:
- evaluate both weapon and target at a common authoritative simulation timestamp;
- use relative motion to sweep the blade against target motion;
- use a conservative expanded bound, then refine.

Do not silently mix client render time and server simulation time.

## Coordinate and boundary rules

Use a single voxel coordinate convention. A voxel at integer coordinate `(i,j,k)` occupies a defined half-open or closed interval relative to the grid origin. Choose boundary behavior deliberately so a blade exactly on a face does not randomly alternate between adjacent voxels due to floating-point noise.

Use one documented tolerance scaled to voxel size. Test near-face, near-edge, and near-corner contacts.

## Cost controls

- Reject targets outside maximum reach before voxel traversal.
- Query only chunks intersecting the broad phase.
- Cap candidate count and define overload behavior.
- Cache stable target transforms only for the duration they remain valid.
- Avoid allocating a large temporary table for every blade sample.
- Profile candidate count, narrow-phase time, and mutation count independently.

## Correctness fixtures

Create simple deterministic fixtures:
- one isolated voxel;
- a one-voxel-thick wall;
- a flat plane;
- a diagonal staircase of voxels;
- a hollow shell;
- a target with two separated components.

For each fixture, record expected intersected voxel IDs for known weapon paths. These become regression tests.
