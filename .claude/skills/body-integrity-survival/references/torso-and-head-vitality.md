# Torso and Head Vitality

## Head

Treat head viability as two questions:
1. Does enough of the required head voxel structure remain?
2. Is that structure connected to the torso through the logical neck attachment region?

A detached head is fatal. A small noncritical surface chip need not be fatal. Define the minimum viable head mask and integrity threshold with explicit tests.

## Torso

Represent torso vitality using logical upper and lower torso anchor regions, plus a critical continuity test between them. These anchors are spatial/semantic voxel regions, not a fixed fracture plane.

A fatal torso split occurs when the upper and lower torso structures are separated or their remaining connection falls below the configured continuity threshold.

A shallow cut should remain nonfatal if the required continuity remains. A complete split is fatal. A fragile one-voxel bridge should not preserve life by accident.

## Avoid arbitrary health percentages

Do not use a generic health percentage as the only death test. A small number of strategically located voxel removals can be more consequential than a larger number of superficial removals. Use structural topology and explicit critical-region integrity.

## Edge cases to decide during prototype

- diagonal cuts through the torso;
- cuts that remove the neck anchor but leave most of the head;
- a large side cut that leaves upper/lower torso connected by a narrow bridge;
- voxel damage that creates multiple torso components;
- a detached torso fragment that still contains many voxels.

Record the chosen rule and keep it consistent.
