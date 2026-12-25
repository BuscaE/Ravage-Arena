# Characters

`Player`, `Raider` and `Brute` are voxel kits: the game reads `src/ReplicatedStorage/VoxelCore/Kits/<Name>.luau`, not a mesh.
Format: `docs/asset-contract.md`. Tools: `../Framework` (see its README).

## Rebuild one (run from `<Name>/Source`)

```
blender --background --factory-startup --python-exit-code 1 --python build_<name>.py
```

This overwrites `<Name>.blend`, `Kits/<Name>.luau` and `Documentation/Kit_Report.json`, and fails on a broken contract rule.
The script is the source of truth: change it, not the `.blend` or the generated module.

To export a hand-edited copy saved under another name: `export_kit.py -- --blend <copy>.blend` (from `Framework`; it writes the
module for the kit name stored in the file).

## Review sheet and joint check (run from `Framework`)

```
blender ... --python render_kit.py -- --kit <Name.luau> --out ../Characters/<Name>/Documentation/<Name>_Review.jpg --others <the other kits>
blender ... --python pose_kit.py -- --kit <Name.luau> --out <scratch>/joints.jpg
```

Look at both after any change. Budgets at 0.2 studs: Player and Raider 1600 cells, Brute 3200 (it has 15 to spare).

## Tests (repo root)

```
lune run tools/localtest.luau H_Kits_Test
tools/check.sh
```

## Leave untouched

- `BaseHumanoid/Source/BaseHumanoid.blend` is the master: never open it to save.
- `Kits/*.luau` are generated: no hand edits.
- The 16 bone names and their order, the I-pose, 0.2 stud cells and the flesh colour are shared with the runtime and other assets.
