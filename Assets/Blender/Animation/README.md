# Animation

Body animation of all kits: key poses in Python -> `.blend` -> Luau, played by `VoxelCore/Anim` alike on server and clients.

| file | does |
|---|---|
| `clips/*.py` | the clips by weapon or theme (`move.py` holds all weaponless sets), `stances.py` their poses. **Source of truth** |
| `animkit.py` | the pose language (documented at its top), the reference body, conversion to runtime axes |
| `build_anim.py` | clips -> `Source/BipedAnim.blend` (one action each), then exports |
| `export_anim.py` | `.blend` -> `src/ReplicatedStorage/VoxelCore/Anim/Clips/<Set>.luau` |
| `preview/` | film strips of the game's own modules; scenes in `scenes.py` |

From this folder, with `blender` 5.3 (`LUNE` = path of lune; `preview.py --list` names the scenes):

```
blender --background --factory-startup --python-exit-code 1 --python build_anim.py
blender --background --factory-startup --python-exit-code 1 --python build_anim.py -- --only Katana
blender --background Source/BipedAnim.blend --python-exit-code 1 --python export_anim.py
LUNE=<path> python preview/preview.py crosscut lose_arm --kit Brute --shots 14 --out <scratch>
```

The first rebuilds everything, the second exports one set and leaves the `.blend` alone, the third exports hand edits of the
`.blend` (the next build overwrites them). Unchanged clips export byte for byte; the `.blend` differs after every build.

**A clip** is a list of `(seconds, pose)`; a pose names only what it moves, so hips, chest and hand can be offset in time.
A blow has three stretches (windup, active, recovery) that the game fits to the move's own times; other clips have one, hops
three of their own. Lengths are leg lengths (hips, feet) or arm lengths (hands), angles degrees here and radians in Luau.
Everything is written for the right hand; the runtime mirrors it. While `arc=1` the weapon follows the arc in `Weapons.luau`.

| set | clips |
|---|---|
| `Longsword` | `Idle`, `Walk`, `Run`, `Guard`; `Slash` level from the right, `Backslash` back again, `Chop` straight down |
| `Katana` | `Idle`, `Walk`, `Run`, `Guard`; `Kesa` falling diagonal, `Rise` back up along it, `Crosscut` one-handed lunge |
| `Hammer` | `Idle`, `Walk`, `Run`, `Guard`; `Swing` level, dragging the body along, `Smash` from overhead; `Rest` with nobody near |
| `Cleaver` | `Idle` on the shoulder, `Walk`, `Run`; `Execute` slanting from overhead and `Reap` level, both with a step back, `Cleave` diagonal with a step forward |
| `Unarmed`, `OneArm`, `Armless` | `Idle`, `Walk`, `Run` each: fists up; right arm gone, good shoulder first; low, balancing |
| `Move` | `Walk`, `Run`: how the feet lift and roll, for all sets |
| `Hop` | on the right leg: `Idle` armed, `Unarmed` lower with hands up, `Cycle` landing, push and flight |
| `Kick` | `Kick` with the right leg, `Leap` the same with only one leg left |
| `React` | pushed `Back`, `Front`, `Side` (left); knocked off its feet `DownBack`, `DownFront`; `Parried`; `ArmLost`, `LegLost`, `WeaponLost`; `Draw`; `Refused` blow |
| `Death` | falling `Back`, `Front`, `Side` (left) until physics takes over |

**Blows: the clip is how it looks, `Clips/Strike.luau` where the weapon goes.** During the active window (and shortly before and
after) the hand of whatever body the clip poses is brought to where the body stored there has it, so a clip can be redesigned
without moving a single hit. `J_Animation_Test` holds middle and tip of the weapon against `VoxelLab/BladePaths.luau` (0.1 studs).
The clip still has to get its shoulder within reach: where the arm is too short the hips are pulled along. A move without a
`_Strike` takes that of the move it is modelled on (`MOVE_LIKE` in `Library.luau`), or goes where its clip goes. Another way for a blow is a decision about the fight: delete its `_Strike` and write the paths
anew with `strikes.luau`. Stances matter to hits as well, as the target: keep head and trunk where they are (0.1 studs).

**A new weapon or move:** 1. Its data in `VoxelCore/Weapons.luau`. 2. A stance, and `clips/<weapon>.py` with `<Weapon>_Idle`,
`_Walk`, `_Run`, `_Guard` and one clip per move, with that move's times and `lunge`; `Library.luau` refuses to load without.
3. Build; add a scene and look at its strip on all three kits. 4. Add it to the lists in `I_Weapons_Test`, `J_Animation_Test`
and `N_Strikes_Test`; these, `D_Combat_Test` and `tools/check.sh` must pass. **Never edit `Anim/Clips/*.luau` by hand.**
