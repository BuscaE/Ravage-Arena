# Anatomical Voxel Classification

## Purpose

Map canonical voxel coordinates to functional anatomical regions without creating detachable limb objects.

## Region labels

A voxel can be classified as one primary region:
`Head`, `Torso`, `LeftArm`, `RightArm`, `LeftLeg`, `RightLeg`.

Optional subregion labels can identify logical anchors:
`NeckAnchor`, `LeftShoulderAnchor`, `RightShoulderAnchor`, `LeftHipAnchor`, `RightHipAnchor`, `UpperTorsoCore`, `LowerTorsoCore`.

These labels are metadata on the voxel representation or generated from a stable coordinate mask. They are not independent physical body parts.

## Classification options

- Authored voxel mask: most predictable for a designed character shape.
- Coordinate-space volumes: easy for a prototype but may be too crude around shoulders, hips, and neck.
- Hybrid masks: broad coordinate regions with manually defined anchor voxels.

Choose one method and document boundaries. Classification must be stable across rebuilds and must not depend on the current render mesh.

## Avoid region-count mistakes

A region's raw voxel count alone is insufficient. A disconnected pile of arm voxels should not count as a usable arm. Evaluate both:
- remaining integrity within the region;
- connection to the appropriate torso anchor through occupied voxels.

The exact threshold is a tunable parameter. Start with a simple baseline and test it against real cuts.
