# Character Framework

Builds a rigged, animated, voxel-ready character from one species JSON file. It is a small builder with a fixed set of joining operations, not a creature generator.

## Approach: data-driven builder + rig described in the species file

| Option considered | Result |
|---|---|
| Hand-model each creature | Best detail, but every proportion change means re-rigging and re-weighting |
| Fixed modular rig templates | Fast for humanoids, but assumes a limb count |
| **Species file + builder** | Chosen. Joints, rings and weights come from the same data, so proportions change without distortion, and limb count is just data |

## Where each concern lives

| Concern | Location |
|---|---|
| Species definition, proportions, anatomy, skeleton, geometry, materials, voxel metadata | `Species/<name>.json` (separate sections) |
| Skeleton maths and validation | `charkit/species.py` |
| Cage building: `port`, `split`, `cap` | `charkit/topology.py` |
| Blender objects, baking, skinning | `charkit/build.py` |
| Posing and IK, biped clips | `charkit/posing.py`, `charkit/anim_biped.py` |
| Export configuration | `charkit/export.py` |
| Measurements | `charkit/qc.py` |

## Commands (run from this folder)

```
blender --background --factory-startup --python-exit-code 1 --python build_character.py -- --species Species/base_humanoid.json --out ../Characters/BaseHumanoid
blender --background --factory-startup --python-exit-code 1 --python verify_exports.py  -- ../Characters/BaseHumanoid BaseHumanoid
blender --background --factory-startup --python-exit-code 1 --python tests/test_framework.py
```

**A build overwrites the .blend and the exports.** The JSON is the source of truth. If you sculpt by hand, save under another name, or that work is lost on the next build.

## Game characters (voxel kits)

The game does not use meshes. `export_kit.py` turns a skinned source into `src/ReplicatedStorage/VoxelCore/Kits/<Name>.luau` (format: `docs/asset-contract.md`).
Each character is rebuilt, saved and exported by one script, `../Characters/<Name>/Source/build_<name>.py`.

```
blender --background --factory-startup --python-exit-code 1 --python ../Characters/Raider/Source/build_raider.py
blender --background --factory-startup --python-exit-code 1 --python export_kit.py -- --blend ../Characters/Raider/Source/Raider.blend
blender --background --factory-startup --python-exit-code 1 --python render_kit.py -- --kit <Raider.luau> --out <sheet.jpg> --others <more.luau>
blender --background --factory-startup --python-exit-code 1 --python pose_kit.py -- --kit <Raider.luau> --out <joints.jpg>
```

- `charkit/voxparts.py` models closed, rigidly weighted parts in cells of 0.2 studs. Raider and Brute are built only from them; Player takes its skeleton and trunk from the `player.json` species, with limbs and head as parts (`kit_hide`).
- Cells are mapped back through each bone's I-pose transform into the rest mesh, so a source in any pose voxelizes without holes.
- The inner cells just below each elbow, knee and hip go to the upper bone, to fill the notch a bent joint opens (`--no-joint-cores` to compare).
- `paint(name, rgb, material, toughness, plate)`: the last two are for armour (contract: Toughness, Plate). Model flesh on a high `layer` and put the
  armour around it on lower ones: then every plate lies on a whole body, which the exporter checks (one patch, one bone, nothing else falls with it).
- `stance.py -- --out <sheet.jpg> Raider:Katana Assassin:TwinBlades*2 ...` stands kits side by side with their weapons: front, back, from 40 studs, silhouettes.
  `Player+IronVanguard:Longsword+Daybreak` is a skin and a weapon look.
- The exporter removes cells that would join limbs anywhere but at their joints, and fails on a broken contract rule. `Documentation/Kit_Report.json` records what it removed and how the character fares at 0.25 and 0.15 studs, its plates, and the parts the game draws it with.

## Skins

A skin is other paint on the cells of a kit and ornaments on top, which only the screens draw (rules and format: `docs/ravage-shop-plan.md`, part 2). One script
each, `../Characters/Player/Skins/<Id>/build.py`, on `dresskit.py`; it checks the rules and refuses to write what breaks one.

```
../blender.sh dresskit.py -- 58,40,34 255,236,170:Neon                       # how far colours are from an open wound: 20, Neon 40 on the screen
../blender.sh ../Characters/Player/Skins/IronVanguard/build.py -- --draft    # writes the module in spite of broken rules, to look at it
../blender.sh ../Characters/Player/Skins/IronVanguard/build.py               # module, Source/<Id>.blend, Documentation/Skin_Report.json
../blender.sh dressviews.py -- --out sheet.jpg Player+IronVanguard:Longsword # in the game's camera and poses, from afar, beside all opponents, cut apart
```

`--views outline` puts every skin and every opponent in black, from behind, as from 30 studs, and prints which are closest: two that look alike there
need another form, not another colour. `--views hides` measures how much of the own blade (at most 10 %) and of an opponent at 8 studs (at most 15 %) the
ornaments hide, and names those that do. `--views kick` shows whether what hangs on a leg stays believable when it swings. `--quick` is for drafts. `kind="cloth"` is what hangs or is carried behind (2 cells deep, a blanket or a shield too); `near=` lets a plate that
stands off still hold on to the cells under it, so that it goes with them and hides no wound.

**Colours that glow.** Neon does not show the colour in the file: what is bright gets brighter, what is dark goes out. The pictures of `dressviews.py` show it as on the screen; those of all other tools as in the file. Measured on the
screen in Studio, in the Pump Hall:

| in the file | on the screen | |
|---|---|---|
| 255,92,36 | 248,120,0 | a wound |
| 200,130,0 | 248,224,0 | gold (BrimstoneTyrant) |
| 180,160,0 | 248,248,0 | exactly the yellow of the signs before a trap |

`measure_wounds.neon` is the line through the first two, channel by channel. It also foretells what was only looked at: (110,255,160) white, (168,110,255) pinkish white,
(60,220,120) turquoise, (130,60,230) magenta, (75,20,150) blue, and the two that are right, (0,170,80) green and (100,30,200) violet. Between those points it is a guess.

So Neon is judged by its colour **on the screen** (CIE 1976, as measured there): at least 40 from a wound, at least 10 from the signs. `dresskit.py -- 200,130,0:Neon` says both. (200,120,0)
is the last gold that passes, 44; (200,115,0) has 36. Choose the weakest channel near 0 and the strongest between about 170 and 200, and let it look too dark in the renders. Only where
nearly white is wanted (Daybreak) may it be paler; both exporters then say so (`SKIN_NOTE`, `LOOK_NOTE`), and write it all the same. What light falls on keeps the old rule: 20, CIEDE2000.

Look at the camera view first: its owner sees nothing else for the whole match. Looks of weapons: `../Weapons/README.md`.

## Making a new species

1. Copy `Species/species_template.json` (it explains every field) or `base_humanoid.json`.
2. Same anatomy, new build: change `overall_height` and `proportions`.
3. New anatomy: add bones, then add a segment that starts with a `port` on an existing tube.
4. Build, then read `QC_Report.json`. Self-intersections, non-manifold edges and components above 1 must be fixed in the JSON.

### What proportions do

- Joint positions, ring radii and weights are all derived from the scaled bones, so no weight painting is redone.
- `overall_height` is applied last as one uniform scale. For example, a larger `leg_length` at the same height gives relatively longer legs.
- Do not use object scale for a new body type. It scales every feature equally and breaks the 1 unit = 1 stud convention.
- Clips are solved again for the new skeleton. Do not play one species' exported clip on another with different proportions.

## Tested coverage

`tests/test_framework.py` builds these in memory and saves none of them:

| Case | Result |
|---|---|
| Base; 12-stud heavy giant; 3-stud big-head; 8-stud thin | Pass, with all five clips regenerated |
| Humanoid with tail; humanoid with four arms | Pass, with biped clips |
| Template (one limb pair + tail); quadruped with tail | Pass, geometry, rig and voxels only |

Each case must be one closed, outward-facing, all-quad solid without self-intersections, correctly skinned, at the right height, and voxelize into one connected body.

## Limits

- `split` makes one mirrored pair at the first ring of a tube. Other limbs use `port`.
- A port needs free rows and columns on its parent. Its edge vertex count must equal the child tube's columns.
- Shapes made only of tubes suit bodies and limbs. Wings, horns, cloth and armour plates need their own approach.
- Only the `biped` animation set exists. A quadruped needs its own module.
- Extreme proportions are not guaranteed. The QC report shows when one fails.
- The survival rules in `CLAUDE.md` cover humanoids only. Decide them for other anatomies before building those creatures.
