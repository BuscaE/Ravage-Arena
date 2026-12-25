# Weapons

Each weapon is built by a script from exact boxes, wedges and cylinders, saved as a `.blend` and exported to Luau data.
The game's parts are the Blender geometry. Space and axes: `docs/asset-contract.md`.

| file | does |
|---|---|
| `<Name>/build.py` | builds the model, written in grip space with Roblox axes; writes `<Name>/Source/<Name>.blend` |
| `weaponkit.py` | the part builders and the conversion to Blender space |
| `export_weapon.py` | `.blend` -> `src/ReplicatedStorage/VoxelCore/WeaponModels/<Name>.luau` (generated, do not edit) |
| `review.py` | `<Name>/Documentation/<Name>_Review.jpg`: flat, edge, angled, close-ups, held at 40 studs |

From this folder, with `blender` 5.3:

```
blender --background --factory-startup --python-exit-code 1 --python Katana/build.py
blender --background --factory-startup --python-exit-code 1 --python export_weapon.py -- Katana
blender --background --factory-startup --python-exit-code 1 --python review.py -- Katana
```

A change made by hand in the `.blend` is exported too, but the next run of `build.py` overwrites it.

The exporter refuses anything that is not an exact Block, Wedge or Cylinder: modifiers, parents, object scale, moved
vertices, fewer than 12 or more than 30 parts. A wedge has a full bottom and a full back (+Z) face and slopes from the
bottom front edge to the top back edge; a cylinder lies along X. Both were checked in Studio.

Hit boxes are not part of the model: they live in `VoxelCore/Weapons.luau`, and `I_Weapons_Test` fails if one leaves
the visible blade, head or haft. Change a blade and its boxes together.
