# BaseHumanoid: Character Specification

Generated from `Framework/Species/base_humanoid.json`. Every number below was measured by the build and is stored in `QC_Report.json`.
Status: built and checked in Blender 5.3.1. **Not yet imported into Roblox Studio.**

## 1. Dimensions

| Item | Value |
|---|---|
| Height | 6.000 studs |
| Width in A-pose (hand to hand) | 5.168 studs |
| Depth | 1.276 studs |
| Volume | 4.52 cubic studs |
| Mesh | 3,330 vertices, 3,328 quads, 6,656 triangles (Roblox limit is 20,000 per mesh) |

Joint positions (studs, character's left side, Blender axes): hip (0.28, 0.00, 2.81), knee (0.37, -0.03, 1.59), ankle (0.41, 0.06, 0.38), shoulder (0.75, 0.02, 4.40), elbow (1.37, 0.04, 3.75), wrist (1.93, -0.03, 3.16), neck (0, 0.02, 4.66), head (0, -0.01, 4.93).

## 2. Scale and coordinates

- 1 Blender unit = 1 stud. The scene unit system is *None*, as Roblox recommends.
- The origin is on the ground, midway between the feet. The soles are flat at z = 0. The Root bone is at the origin.
- Blender character space: +Z up, faces -Y, the character's left is +X.
- FBX and OBJ exports: Y up, **faces -Z** (Roblox forward). Conversion: `(x, y, z) -> (-x, z, y)`.
- GLB exports: Y up, **faces +Z**. The glTF exporter fixes this axis, so GLB faces the opposite way from the FBX.
- All object transforms are identity, and the saved file is in the rest pose.

## 3. Skeleton (30 bones: 27 deforming, 3 control)

```
Root (control, never weighted, never animated)
  LowerTorso
    Spine
      UpperTorso
        Neck > Head
        LeftClavicle > LeftUpperArm > LeftLowerArm > LeftHand
            LeftHand > LeftHandFingers1 > LeftHandFingers2
            LeftHand > LeftHandThumb1
            LeftHand > LeftGrip (control: weapon socket, points out of the fist along the blade)
        RightClavicle ... (mirrored)
    LeftUpperLeg > LeftLowerLeg > LeftFoot > LeftToeBase
    RightUpperLeg ... (mirrored)
```

- The 15 core bones use Roblox R15 names. This is a **custom skinned rig, not an R15 avatar**: the mesh is one piece, and Spine and Neck sit between R15 parents.
- `Left`/`Right` prefixes also work with Blender's own mirror tools.
- Skinning: at most 4 influences, all vertices weighted and normalized, no weight on Root or the grips, mirrored left to right.
- Preview uses plain linear skinning ("Preserve Volume" off), because Roblox skins that way.

**The skeleton only poses the character. It never decides destruction, and no bone or mesh object is a detachable limb.**

## 4. Mesh and scene organization

`Character_BaseHumanoid`
- `_Geometry`: `BaseHumanoid_Mesh`, the single closed skinned mesh.
- `_Armature`: `BaseHumanoid_Rig`
- `_Materials`: palette swatches
- `_Animation`: `REF_BladeProxy`, a stand-in blade for judging swings
- `_Export`: `BaseHumanoid_VoxelSource`, a static unrigged copy of the same geometry (hidden)
- `_Reference`: the 832-face control cage (hidden), camera, lights, floor

The mesh is baked. Its only modifier is the Armature. No geometry nodes.

## 5. Materials

| Material | Use |
|---|---|
| MAT_Skin | Head, neck |
| MAT_Hair | Scalp, brows |
| MAT_Eye | Eyes (4 faces) |
| MAT_Suit | Body suit |
| MAT_Panel | Chest, back and knee panels |
| MAT_Gear | Belt, gauntlets, boots |

Plain colours, no textures and no UV layout. Each voxel should take the colour of its nearest surface face. Linear colour values are in `VoxelMeta.json`.

## 6. Animations

30 fps, in place, keyed on every frame. **Root motion policy:** Root is never keyed; only LowerTorso translates. The game moves the character.

| Clip | Frames | Seconds | Loop | Suggested priority | Authored speed | Markers |
|---|---|---|---|---|---|---|
| Idle (combat guard) | 0-60 | 2.00 | yes | Idle | - | - |
| Walk | 0-26 | 0.87 | yes | Movement | 3.37 studs/s | LeftPlant 0, RightPlant 13 |
| Run | 0-18 | 0.60 | yes | Movement | 8.53 studs/s | LeftPlant 0, RightPlant 9 |
| Attack_Slash (right shoulder to left hip) | 0-24 | 0.80 | no | Action | - | WindupEnd 9, ActiveStart 10, ActiveEnd 16 |
| Attack_Recover (back to guard) | 0-18 | 0.60 | no | Action | - | - |

- Attack_Recover starts on the last pose of Attack_Slash and ends on the first pose of Idle.
- Scale playback by `moveSpeed / authoredSpeed`, or the feet will slide. Roblox's default 16 studs/s would play Run at about 1.9x.
- Markers are authoring notes. Attack timing belongs to server combat logic. They are **not** in the FBX files, so re-create them in Roblox if needed.

## 7. Exports

| File | Purpose |
|---|---|
| `BaseHumanoid_Rigged.fbx` | **Primary import:** mesh, skeleton, weights, materials |
| `BaseHumanoid_Anim_<Clip>.fbx` | One clip each. Roblox accepts a single animation track per file |
| `BaseHumanoid_Rigged.glb`, `_AllAnimations.glb` | Alternative, and for other tools |
| `BaseHumanoid_VoxelSource.obj` / `.mtl` | Closed triangulated solid for voxelization |
| `BaseHumanoid_VoxelMeta.json` | Rest bones, region labels, anchors, colours, dominant bone per OBJ vertex (same order) |

**Why FBX first:** Roblox's docs describe FBX as the full-feature route. A glTF mesh becomes one MeshPart *per primitive*, so this six-material character would import as six skinned MeshParts.

FBX settings: Apply Scalings = FBX Unit Scale, Forward = Z, Up = Y, no leaf bones, simplify 0, only the rig and mesh selected.

All 13 round-trip checks passed (`Framework/verify_exports.py`): hierarchy, weights, materials, rest shape, and every clip at four frames. The largest position error was 0.000005 studs.

### Studio import check (still to do)

1. Import `BaseHumanoid_Rigged.fbx` with **Scale Unit = Stud**, **Rig Type = Custom**, and **Keep Zero Influence Bones = on**. That last setting is off by default, and without it Root and both grips are removed.
2. Confirm the height is 6.0 studs. If it is 100x off, the unit scale was read differently, so change Scale Unit.
3. Confirm it faces -Z, 30 bones exist with these names, and the materials survived. A MeshPart may not keep several plain colours.
4. Import each animation FBX, then check that the feet stay planted and the pelvis moves. If the pelvis is static, its translation was dropped on import.

Sources: Roblox creator docs, *Importer*, *General specifications*, *Export settings*, *Blender*, *Character body specifications* (read 2026-12-25).

## 8. Voxelization

### Source checks

One connected component, 0 non-manifold or boundary edges, 0 self-intersections in the rest pose, consistent outward normals, no zero-area faces, Euler characteristic 2 (one solid without tunnels), mirror error under 0.000001 studs.

### Method comparison

| Method | Verdict |
|---|---|
| **Evaluated mesh + ray-crossing parity at cell centres** | **Recommended.** Marks solid interior cells directly, is simple and deterministic, and works because this mesh is closed. Run it along all three axes as a self-check. |
| Signed distance field | Same requirement for a closed mesh, more work. Useful later for thickness or smooth blending. |
| Surface voxelization + flood fill | Tolerates bad meshes but thickens the body by up to a cell and can seal gaps. Keep as a fallback. |

### Measured occupancy (offline test only, not the game voxelizer)

| Voxel size | Grid | Occupied | Exposed | Interior | Volume error | Silhouette match front / side |
|---|---|---|---|---|---|---|
| 0.25 | 22x6x24 | 274 | 246 | 28 | -5.4% | 0.78 / 0.83 |
| 0.20 | 26x7x30 | 546 | 442 | 104 | -3.5% | 0.85 / 0.84 |
| 0.15 | 36x9x40 | 1,342 | 896 | 446 | +0.1% | 0.89 / 0.89 |
| 0.125 | 42x11x48 | 2,317 | 1,350 | 967 | +0.0% | 0.91 / 0.90 |
| 0.10 | 52x14x60 | 4,529 | 2,226 | 2,303 | +0.1% | 0.93 / 0.93 |

At every size there is one face-connected body, no enclosed voids, and no disagreement between the three ray axes. See `Images/VoxelResolutions.png`.

**Practical range: 0.15 to 0.10.** At 0.20 and above the face is lost, and at 0.25 a forearm averages under 3 cells in cross-section, so one hit can sever it. The final size depends on Gate 0 performance results.

### Expected pipeline

1. Voxelize `VoxelSource.obj` **once, offline, in the rest pose**. Cell `(i,j,k)` is centred at `origin + (i+0.5, j+0.5, k+0.5) * size`. Put x = 0 on a cell boundary for symmetry, and the ground at y = 0 in file space.
2. For each solid cell, use the nearest surface point for its colour and skin weights, and take the region label from its dominant bone.
3. Store that as canonical data. The mesh is no longer needed for gameplay truth.

### Transferring animation to voxels

The canonical grid always stays in the rest pose. Animation only decides where a cell is drawn or tested.

| Approach | Trade-off |
|---|---|
| **Rigid:** each cell follows its dominant bone | Cheap (one CFrame per bone group), cubes stay cubes, but cracks open at joints |
| **Blended:** each cell centre uses linear blend skinning | Fewer cracks, but one transform per cell |
| **Hit testing:** move the blade into each bone's rest space and test the grid there | Avoids posing every cell. Cells with mixed weights near joints need padding or an exact posed test |

Measured at 0.125 during the slash: 1.9% of neighbouring cell pairs open past 1.5 cells when rigid (worst 4.6 cells), and 0.3% when blended (worst 2.2). So neighbours in the canonical grid can look slightly apart at bent joints. **Connectivity must be computed on the rest grid, never on posed distances.**

### Special treatment

- **Ears, nose, brows, thumbs:** about one cell or less at 0.15 and above. Cosmetic; do not base rules on them.
- **Fingers:** one mitten block per hand on purpose. Separate fingers would vanish or fuse.
- **Inner thighs:** the legs are close near the crotch, so cells can touch across the gap at coarse sizes. Do not count a left-leg to right-leg contact as structural support.
- **Region labels** (`Head`, `Torso`, `LeftArm`, `RightArm`, `LeftLeg`, `RightLeg`) classify function only. The Neck counts as Head. Anchor names in the metadata are starting hints; the survival work must define the real anchor cells and thresholds.

## 9. Joint tests

20 poses in `Images/JointTests.png`, left to right, top to bottom:
Neck_Forward35, Neck_Turn60, Spine_Forward50, Spine_Turn50, Pelvis_Tilt20 / Shoulder_Down, Shoulder_Side90, Shoulder_Overhead, Shoulder_Forward90, Elbow_90 / Elbow_130, Wrist_45, Fist, Hip_Forward90, Hip_Side45 / Hip_Back30, Knee_90, Knee_130, Ankle_Point40, Toe_Bend45.

- Volume stays within 98-102% of rest in every pose, and 96-98% at the worst frame of each clip.
- Thickness kept at the joint: elbow 94% at 90 degrees and 89% at 130; knee 88% and 78%; shoulder overhead 80%.
- No detached vertices: the mesh is one connected surface, and every vertex is weighted.
- Skin does touch or overlap itself in tight bends (fist, 130 degree elbow and knee, arms at the sides, hip crease). That is normal for skinning, and is why voxelization must use the rest pose.

## 10. Known limitations

1. Roblox import is untested: scale, facing, materials, bone retention and animation playback.
2. Linear skinning thins the knee to 78% at 130 degrees and creases the hip at 90.
3. Soles dip up to 0.014 studs below the floor while the heel lifts.
4. Hands are mittens, so there are no individual finger poses.
5. No facial rig, UVs, textures or armour layers.
6. Walk and Run swing the sword arm freely; there is no weapon-carry variant. No kick, hop, one-armed or death clips exist, although the survival rules will need kick and hop.
7. Rebuilding overwrites `BaseHumanoid.blend` and `Exports`. See the framework README before editing by hand.
