# Asset and animation contract

Binding for everything that goes from Blender into the game. Change it only through the lead.

## Pipeline
Blender source (`.blend`, built or edited by scripts kept next to it) -> exporter (Python, headless) -> generated Luau data
module -> the same runtime code on server and client. Nothing is uploaded to Roblox: the data modules are the import, they are
in git, and server hit tests and client drawing read the same numbers. FBX/GLB exports are made as well, for later use as
meshes, and are not committed (rebuildable).

## Space and scale
| | Blender | Roblox |
|---|---|---|
| unit | 1 unit = 1 stud, no unit system | 1 stud |
| up | +Z | +Y |
| a character faces | -Y | -Z |
| a character's left | +X | -X |

One conversion for everything: `roblox = (-x, z, y)`. It is a rotation, not a mirror. Origin of a character: on the ground, between
the feet. Origin of a weapon: the centre of the main hand's grip.

## Runtime skeleton (bipeds), 16 bones, this order
`Pelvis, Torso, Neck, Head, LeftUpperArm, LeftForearm, LeftHand, RightUpperArm, RightForearm, RightHand, LeftThigh, LeftShin,
LeftFoot, RightThigh, RightShin, RightFoot`. Parents: Pelvis is the root; Torso, thighs <- Pelvis; Neck, upper arms <- Torso; the rest down
each chain. A pivot is the joint at the bone's upper end.
- Mapping from the Blender framework: LowerTorso -> Pelvis; Spine, UpperTorso, clavicles -> Torso (joint at Spine); Neck, Head;
  UpperArm; LowerArm -> Forearm; Hand, fingers, thumb -> Hand; UpperLeg -> Thigh; LowerLeg -> Shin; Foot, ToeBase -> Foot.
- **Rest pose of the runtime (I-pose):** standing upright, arms hanging straight down, palms towards the body, legs straight, feet
  flat and pointing forward. A source mesh in another pose is posed into this one before it is voxelised, so that limbs run along the grid.
- Other anatomies use other bone lists; nothing outside `Anatomy` and the animators may assume these names.

## Monsters: bones, order, sizes
Kit data names its anatomy: `anatomy = "Ravager"` (without it: `"Biped"`). Parents come before children, a pivot is the joint at the bone's
upper (nearer the root) end, axes and exporter as above. Bones may be added at the end of a list, never renamed or moved.

**Ravager**: 10 to 12 studs, voxel 0.4, at most 2600 cells. The 16 biped bones in their order, so every biped clip fits, then
| # | bone | parent | for |
|---|---|---|---|
| 17 | `Jaw` | Head | roar |
| 18, 19 | `LeftFingers`, `RightFingers` | LeftHand, RightHand | closing around what `Seize` takes; the thumb stays with the hand |

Rest pose is the I-pose of the bipeds: legs straight, arms hanging, although the arms are long (hands end above the ground, between knee and
ankle) and the head sits in front of the chest. The stoop belongs to the animation. `grips`: `LeftHand`, `RightHand` = centre of the fist.

**Colossus**: 14 to 17 studs, voxel 0.5, at most 3200 cells, plates included. The 16 biped bones in their order, then
| # | bone | parent | for |
|---|---|---|---|
| 17 | `Core` | Torso | the vital part: 3 x 3 x 3 cells or a little more in the middle of the chest, directly behind the plate `Chest`, all of its cells and nothing else on this bone; pivot = its centre |

Plates (below) one cell thick, each one connected patch lying on flesh: `LeftShin, RightShin, LeftThigh, RightThigh, Chest, LeftShoulder,
RightShoulder, Back`. Bare flesh shows at knees, hips, waist, elbows and neck. `grips`: `LeftHand`, `RightHand`.

**Stalker**: 4 to 5 studs at the back, 7 to 9 long, voxel 0.25, at most 2600 cells (finer than the other two: at 0.4 a leg would be 2 x 2 cells).
| # | bone | parent |
|---|---|---|
| 1 to 3 | `Pelvis, Spine, Chest` | root, Pelvis, Spine |
| 4 to 6 | `Neck, Head, Jaw` | Chest, Neck, Head |
| 7 to 9 | `Tail1, Tail2, Tail3` | Pelvis, Tail1, Tail2 |
| 10 to 12 | `FrontLeftUpper, FrontLeftLower, FrontLeftPaw` | Chest, then down the chain |
| 13 to 15 | `FrontRightUpper, FrontRightLower, FrontRightPaw` | Chest, ... |
| 16 to 18 | `BackLeftUpper, BackLeftLower, BackLeftPaw` | Pelvis, ... |
| 19 to 21 | `BackRightUpper, BackRightLower, BackRightPaw` | Pelvis, ... |

Rest pose: standing on four straight, vertical legs, spine level, neck and head straight forwards (-Z), tail straight backwards (+Z), jaw
closed. The hind paw carries heel and toes. Pivot of `Pelvis`: between the hips; of `Spine` and `Chest`: where they bend, on the spine's line.
`grips`: `FrontLeftPaw`, `FrontRightPaw` = middle of the claws; `Jaw` = between the front teeth.
The body turns around the middle of its grid: pad the grid with empty cells in x and z until that is the point between the four paws (1 cell off is
fine).

For all three: an empty column separates the legs from each other, and arms from the trunk, below the joint. A limb hangs on by at least
9 cells of flesh (plates do not count), the neck by at least 12. One connected body, as ever.

## Voxel characters
- Cell size **0.2 studs** for every character. Budget: player and fighter up to 1600 occupied cells, brute up to 3200.
- One connected body (faces only). Below the shoulder an empty column separates each arm from the torso; an empty column separates
  the legs. Limbs hang on by a solid cross-section (shoulder and hip at least 6 cells, neck at least 6).
- Every cell has one bone (highest skin weight) and one paint. Paint in clean blocks: every colour change costs parts.
- Source meshes: closed, manifold, normals outwards, scale applied.
- Generated module `src/ReplicatedStorage/VoxelCore/Kits/<Name>.luau`:
```lua
return {
	name = "Raider", voxel = 0.2,                    -- studs per cell
	size = { 17, 31, 9 },                            -- cells x, y, z (Roblox axes, from the minimum corner)
	bones = { { "Pelvis", "", 8.5, 14, 4.5 }, ... }, -- name, parent, pivot in cells
	grips = { LeftHand = { 1.5, 13, 4.5 }, RightHand = { ... } }, -- centre of the fist, cells
	anatomy = "Biped",                               -- a module of VoxelCore/Anatomy; may be left out for a biped
	palette = { { 198, 162, 134, "SmoothPlastic" }, ... },  -- sRGB 0-255, Enum.Material name, toughness?, plate?; at most 100 entries
	flesh = 7,                                       -- palette entry shown where a cut opened the body
	cells = "120 0 0 3 1 4 ...",                     -- runs of count, bone, paint; 0 0 = empty; x fastest, then y, then z
}
```
**Toughness**, optional 5th field of a palette entry, 1 to 255: what a voxel of that paint endures. Flesh, cloth and leather: 100, or leave it out. A blade
does 130 per contact, so up to 130 it goes at once; from 131 on it cracks and stops the blade, and the second cut at the same place takes it.
Iron: 200. Stone plates of the Colossus: 255.

**Plate**, optional 6th field: the name of the armour plate that the cells of this paint belong to. Several paints may carry the same name; left and right
are two names, so the same colour needs two entries. When less than its share is left, all that remains of a plate falls off as one piece.
Cells of a plate are not flesh: they hold no limb on and do not count for its health, so there must be a whole body underneath. Names in use:
`Helmet, Collar, Chest, Back, LeftShoulder, RightShoulder, LeftForearm, RightForearm, LeftThigh, RightThigh, LeftShin, RightShin, Shield`. A shield is
a plate named `Shield` on the bone `LeftForearm`. Weapons that stick in the back of the Ravager: `Sword, Spear, Pike, Dagger`. Armour that shall only be hard, and never fall off, has a toughness and no plate.

**Where plates have to be.** A blade goes for whatever lies bare. Leg plates go around the front and both sides and leave the back of the leg open: that is
the weak spot a player is meant to find. No layer of cells may be bare on front and sides, knee and ankle included, so the shin plate reaches down over the
instep (its cells there sit on the foot bone): one bare layer between two plates and a single slash takes the leg off. Keep at least one empty cell between
the plates of the two legs, or the legs hang together. Measured on a stand-in of the Colossus built this way, ten fights each: 2 to 6 slashes of a
longsword for a leg (4 on average), 2 to 4 swings of a hammer (3 on average).

Names: `Player` (from BaseHumanoid, whose source is never changed), `Raider` (standard fighter), `Brute` (heavy).

## Weapons
- Grip space, Roblox axes: **-Z runs from the hand along the weapon, +X is the side that leads the swing** (the edge; on a katana the convex side).
  In Blender the weapon therefore lies along -Y with its edge towards -X.
- Modelled from exact boxes, wedges and cylinders (one object each, transforms unapplied or stored), so the game's parts are the Blender
  geometry, not an approximation. The exporter refuses anything else.
- Generated module `VoxelCore/WeaponModels/<Name>.luau`: parts as shape, size, CFrame in grip space, colour, material.
- Hit boxes live in `Weapons.luau`; a test keeps them inside the visible blade or head.
- `hands` = arms needed. `offhand` = where the second hand holds the handle (studs behind the main grip) when it is free and working.
- Ids: `Longsword`, `Katana`, `Hammer`. `Sword`, `Greatsword`, `Kick` stay (tests, kick).

## Animations
- Authored in Blender on `Assets/Blender/Animation/Source/BipedAnim.blend`: the runtime skeleton in I-pose with foot targets, 30 frames per second.
- Clip names: `<Set>_<Action>`, for example `Move_Walk`, `Longsword_Slash`, `React_HeavyFront`, `Hop_Launch`.
- Exported per key: pelvis offset (in leg lengths) and rotation; rotations of torso, neck, head and arms relative to the parent in Roblox axes;
  foot targets in leg lengths from the point under the hips, with pitch and toe-out. Legs are solved at run time, so one clip fits every
  biped's proportions and feet stay planted.
- A pose is a pure function of `Pose.State`. No clocks, no randomness, no memory inside the animator. No Roblox Animator or uploaded
  animation asset is used: the server must hit-test the pose the player sees, and AnimationTracks cannot be evaluated at a chosen instant.
- During the active window the weapon follows the move's arc (`SwingPose`), so aim and reach stay exact. Clips add the body: legs, hips, torso,
  free arm, head, the wind-up and the follow-through. Where the hand runs meanwhile is stored apart (`Anim/Clips/Strike.luau`), so a
  redesigned clip does not change what a blow hits.
- Clips never decide damage, survival or whether a move may start.

## Folders
```
Assets/Blender/Characters/<Name>/{Source,Documentation,References,Exports}
Assets/Blender/Weapons/<Name>/{Source,Documentation,Exports}
Assets/Blender/Animation/{Source,Documentation}
Assets/Blender/Framework/            shared builders, exporters, checks
```
Exports and rendered images are rebuildable and ignored by git, except one review sheet per asset in `Documentation/`. Temporary files go to
the session scratchpad, never here.
