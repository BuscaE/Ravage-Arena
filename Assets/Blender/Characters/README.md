# Characters

Every folder is a voxel kit: the game reads `src/ReplicatedStorage/VoxelCore/Kits/<Name>.luau`, not a mesh.
Format: `docs/asset-contract.md`. Tools: `../Framework` (see its README). All fighters side by side with their weapons: `Roster.jpg`; the monsters: `Monsters.jpg`.

| Kit | Studs | Cells (budget) | Told apart by | Iron plates (toughness) | Where he is open |
|---|---|---|---|---|---|
| Player | 6.0 | 1493 (1600) | blue and steel, bare head | none | |
| Raider | 6.4 | 1554 (1600) | crimson hood, torn cloak, bone spikes | none | everywhere |
| Gladiator | 6.0 | 1377 (1600) | bronze and teal, crest from brow to neck, one great guard | Helmet, LeftShoulder, LeftShin (200) | the bare chest |
| Assassin | 5.6 | 837 (1200) | black, pale beaked mask, yellow scarf | none | everywhere, if you hit him |
| Sentinel | 6.2 | 1784 (2000) | steel and green, tower helm, tower shield | Helmet, Collar, Chest, both shoulders, both shins, Shield (200) | his back, elbows, backs of the legs |
| Champion | 6.4 | 1788 (2000) | ivory and gold, half a purple cape, one wing | Helmet, Collar, Chest, RightShoulder, both shins (200) | waist, thighs, elbows, the caped arm |
| Executioner | 7.0 | 2936 (3200) | black, an iron bell with one red eye, apron of dried blood | Helmet, Chest (around front and sides), both shoulders (210) | arms, legs, back |
| Brute | 7.2 | 3168 (3200) | olive hide, horns, rust | Helmet, Chest (around front and sides), both shoulders (200) | back, elbows, sides of the neck, legs |
| Ravager | 11.2 | 2598 (2600) | plum hide, arms to the ground, tusks, weapons left in its back | none (Sword, Spear, Pike, Dagger only stick in it) | arms: they are its strength |
| Stalker | 5.0, 10 long | 1724 (2600) | dark slate hide, bones growing out, six ice-blue eyes, wide haunches | none | legs: they are its speed |
| Colossus | 17.0 | 3198 (3200) | pale stone on dark flesh, menhirs on its back, a stone club for a left arm, a glowing crack | Chest, Back, both shoulders, thighs and shins (255) | backs of the legs, waist, elbows, then the core behind the crack |

**No bare layer between two plates** on front and sides, or one level slash goes through the body there. Measured on the Brute: 1 to 3 slashes with an iron
square on the chest, 6 to 8 with a cuirass around front and sides. The back is what stays open.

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
