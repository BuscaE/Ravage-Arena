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
- Other anatomies use other bone lists; nothing outside the biped animator may assume these names.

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
	palette = { { 198, 162, 134, "SmoothPlastic" }, ... },  -- sRGB 0-255 and Enum.Material name; at most 100 entries
	flesh = 7,                                       -- palette entry shown where a cut opened the body
	cells = "120 0 0 3 1 4 ...",                     -- runs of count, bone, paint; 0 0 = empty; x fastest, then y, then z
}
```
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
  free arm, head, the wind-up and the follow-through.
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
