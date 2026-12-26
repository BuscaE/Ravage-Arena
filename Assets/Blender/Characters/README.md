# Characters

Every folder is a voxel kit: the game reads `src/ReplicatedStorage/VoxelCore/Kits/<Name>.luau`, not a mesh.
Format: `docs/asset-contract.md`. Tools: `../Framework` (see its README). All fighters side by side with their weapons: `Roster.jpg`.

| Kit | Studs | Cells (budget) | Told apart by | Iron plates (toughness) | Where he is open |
|---|---|---|---|---|---|
| Player | 6.0 | 1493 (1600) | blue and steel, bare head | none | |
| Raider | 6.2 | 1453 (1600) | crimson hood, bone spikes | none | everywhere |
| Gladiator | 6.0 | 1377 (1600) | bronze and teal, crest from brow to neck, one great guard | Helmet, LeftShoulder, LeftShin (200) | the bare chest |
| Assassin | 5.6 | 837 (1200) | black, pale beaked mask, yellow scarf | none | everywhere, if you hit him |
| Sentinel | 6.2 | 1773 (2000) | steel and green, tower helm, tower shield | Helmet, Chest, both shoulders, both shins, Shield (200) | his back, elbows, backs of the legs |
| Champion | 6.4 | 1777 (2000) | ivory and gold, half a purple cape, one wing | Helmet, Chest, RightShoulder, both shins (200) | waist, thighs, elbows, the caped arm |
| Executioner | 7.0 | 2936 (3200) | black, an iron bell with one red eye, apron of dried blood | Helmet, Chest, both shoulders (210) | arms, belly, back |
| Brute | 7.2 | 3191 (3200) | olive hide, horns, rust | Helmet, Chest, both shoulders (200) | elbows, neck, gut, legs |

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
blender ... --python stance.py -- --out ../Characters/Roster.jpg Brute:Hammer 'Assassin:TwinBlades*2' ...
```

Look at them after any change. `REVIEW=fast` in the environment renders in software, without the graphics card; the sheets here are made that way.

## Tests (repo root)

```
tools/test.sh kits:
tools/check.sh
```

## Leave untouched

- `BaseHumanoid/Source/BaseHumanoid.blend` is the master: never open it to save.
- `Kits/*.luau` are generated: no hand edits.
- The bone names and their order (`Framework/charkit/anatomies.py`), the I-pose, the cell size and the flesh colour are shared with the runtime and other assets.
