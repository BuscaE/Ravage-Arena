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

`../blender.sh Katana/build.py` does the same with less noise.

| weapon | bearer | main grip, second hand | what it is |
|---|---|---|---|
| Longsword, Katana, Hammer | player, Champion | see `Weapons.luau` | |
| Gladius | Gladiator | one hand | broad leaf blade, tip at 3.2 |
| TwinBlades | Assassin | one in each hand, same model | bends 17 degrees into the cut (+X), tip at 2.4 |
| Spear | Sentinel | one hand; 2.4 of wood and iron stick out behind | leaf head from 3.5 to 5.0 |
| Cleaver | Executioner | two, the second 1.15 behind | widens to a weighted end at 5.5 |

A change made by hand in the `.blend` is exported too, but the next run of `build.py` overwrites it.

The exporter refuses anything that is not an exact Block, Wedge or Cylinder: modifiers, parents, object scale, moved
vertices, fewer than 12 or more than 30 parts. A wedge has a full bottom and a full back (+Z) face and slopes from the
bottom front edge to the top back edge; a cylinder lies along X. Both were checked in Studio.

Hit boxes are not part of the model: they live in `VoxelCore/Weapons.luau`, and `I_Weapons_Test` fails if one leaves
the visible blade, head or haft. Change a blade and its boxes together.

## Looks

Another look for a weapon: `<Weapon>/Looks/<Id>/build.py`, then `export_weapon.py -- <Weapon>+<Id>`, which writes `VoxelCore/WeaponLooks/<Id>.luau` and
`Documentation/Look_Report.json`. Whoever is attacked has to see the same weapon: the exporter refuses a look whose blade or head leaves the plain outline by more than
0.1 studs, whose guard or haft reaches 0.25 further, that does not cover the hit boxes, or whose colours come near an open wound.
Neon needs darker colours than the renders suggest, or it is white in the game: "Colours that glow" in `../Framework/README.md`.
A look must be told from the plain weapon and from the other looks in black: `--views arms Player:Longsword` puts them all on one sheet
(`Longsword/Documentation/Looks_Outlines.jpg`) and says by how much they differ. `--views guards` measures what guard, grip and end hide of the own blade and of an opponent at 8 studs, next to the plain weapon.
Pictures: `../blender.sh ../Framework/dressviews.py -- --views camera,far,hilt --out sheet.jpg Player:Longsword+Daybreak`.
