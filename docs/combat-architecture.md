# Combat architecture

Status: design agreed 2026-12-25 after the Phase 1 investigation. `docs/combat-progress.md` says what is built and verified.

## Principles
1. The voxel grid is the truth. Everything a fighter can do is derived from it by one evaluator.
2. The server decides. Clients send intentions (which move, where they aim) and never a target, a voxel or a damage value.
3. A pose is a pure function of `State`. Server hit tests, lag compensation and client rendering all use that function.
4. No anatomy in the engine. Body plans, limbs and poses are kit data; World, Character, Arena, Integrity see only data.

## Defects this design fixes (all reproduced in Studio before any change)
| id | defect | fix |
|---|---|---|
| D1 | An attack's contacts were lost if another attack split the target first; the result depended on list order | contacts follow their voxels into fragments; attacks finishing together are committed as one batch |
| D2 | A torso held by 2 of 15 voxels stayed "alive": only single-voxel bridges could break | links break at their weakest cross-section (minimum vertex cut) below a set fraction |
| D3 | Losing only the soles of both feet dropped the body | support comes from functional legs and their lowest remaining voxels, not from grid layer 0 |
| B2 | A disarmed attacker lost cuts it had already made | an interrupted swing commits what it already cut |
| B3 | A long server hitch sampled the wrong pose | action time is not clamped; the simulation step is capped |
| W1 | The held slash only reached heights 3.24-3.84 | aim pitch, and a two-bone arm solve that puts the blade where the player aims |
| D4, D7, D8, D9 | fragment budget removed the piece just cut; dropped swords, abandoned attacks leaked; attack ids repeated | see World |

Rejected finding: bridge strength "depends on resolution". The rule is a stress limit: strength grows with area (size^2),
load with volume (size^3), so a limit of `BridgeStrength / voxelSize` voxels is correct.

## Modules
`R` = ReplicatedStorage.VoxelCore (client and server), `N` = ReplicatedStorage.VoxelNet, `S` = ServerStorage.VoxelLab,
`P` = StarterPlayerScripts. Owner in brackets.

| module | responsibility |
|---|---|
| R.VoxelGrid, Connectivity, VoxelView, Rig, Mannequin, Config [main] | canonical cells, components, parts derived from cells, skeleton |
| R.Pose [main] | `State`, `Action`, `Kit`, `Limb` types; interpolate a State; State -> body corner and bone poses |
| R.Integrity, R.HumanoidBody [main] | body plan -> links, weakest cross-section, `Status` |
| R.BladeSweep, R.Attack [combat] | swept box against cells; attack timeline as path segments |
| R.Weapons [combat] | weapon, move and damage-profile data |
| R.SwingPose, R.Humanoid [combat] | aim + arc -> limb rotations; the block mannequin used by older tests |
| R.Impact [weapons] | what a blunt head does: crushes a core, cracks around it, stops |
| R.Kit, R.Kits.* [lead, characters] | generated voxel characters (Player, Raider, Brute) and the loader that makes kits of them |
| R.WeaponModel, R.WeaponModels.* [lead, weapons] | generated weapon models; looks only, hit boxes stay in R.Weapons |
| R.Anim.* [animation] | posture channels, clips, gait, moves, strain: `kit.animate` of every biped |
| R.Locomotion [movement] | pure movement: walk, lunge, hop (load, take-off, flight, landing), falls |
| R.CombatState [combat] | pure state machine: requests, buffer, chain, cancel, cooldown, guard, stagger |
| R.ClashSweep [combat] | blade against blade; which swings stop, and when |
| S.Climbs | the wall beside a body that it could go up |
| S.Obstacles [combat] | world geometry against blades and contacts |
| S.Lead [combat] | where the body of a striking player is by now, while the server still has it where it was |
| S.World [main] | structures, contacts, the cut transaction, fragments, dropped weapons |
| S.Character [main] | one posed body: motion, history, supports, held weapon |
| S.Arena [main] | fighters and the order of one simulation step; reports events |
| S.Grabs [destruction] | taking hold of a body, carrying it, letting go of it: every way in which it ends |
| S.Harm [main] | shapes and attacks without a hand: what hazards hand to the arena |
| R.Work [destruction] | counts what one step had to look at: the same on every computer, so tests can hold it to a limit (T_Work) |
| S.Legs [movement] | Locomotion for fighters the server drives: walls, ledges, distance to others |
| S.AI.* [ai] | archetypes, what an opponent has noticed, tactics, brain, spawning |
| N.Protocol [netcode] | byte layouts, encode/decode, ids |
| S.Net.* [netcode] | replication, request validation, movement validation, player binding |
| P.Mover [movement] | the player's capsule: Humanoid on two legs, hops by velocity on one |
| P.CombatInput, CombatClient, CombatFeel, CombatSound | input, local bodies, hit-stop, trails, camera, sound |
| N.HudModel, N.MenuModel, N.Spectate [systems] | what HUD, menu and results say, and whom one watches: words and numbers, no instances |
| N.ShopModel, N.Portrait, N.Earned [systems] | what the shop page says and offers; the small pictures on its cards; what a match has brought |
| P.CombatShop, ShopStage [systems] | draw the shop page, and the body on the stage behind it |
| P.CombatHud, CombatMenu, CombatOffer, CombatCurtain, CombatResults, Look [systems] | draw that; `Look` has the plates, letters and buttons of all of them |
| N.Shoulder, N.Veil, P.CombatVeil [systems] | where the lens is, and what becomes see-through in front of it |
| N.InStep [systems] | the own feet at the same step as the server's |
| UnitTest.*, Bench [qa] | acceptance tests, invariants, benchmarks |
| UnitTest.StepClock [destruction] | where the time of one long server frame went, by function; used by the scenario `leaps` |

## Contracts

### Pose
```lua
export type Action = {              -- never mutated; a change is a clone with the same id
	id: number, kind: "Attack" | "Guard" | "Stagger" | "Death",
	weapon: string, move: string?, limb: string, pitch: number,
	startup: number,                -- effective windup (shorter when chained)
	duration: number,               -- total seconds; Guard: math.huge
	stopAt: number?,                -- action time at which a clash, wall or parry stopped it
	releasedAt: number?,            -- Guard: action time at which it was lowered
	from: Action?, fromT: number?,  -- the action whose pose this one blends out of
}
export type State = {
	frame: CFrame, time: number, phase: number, walk: number,
	vel: Vector3, turn: number,     -- as the body sees them, smoothed
	air: number, rise: number,      -- height of the feet; below 0 they are on the ground and the body has sunk by that much
	landed: number, flinch: Flinch?,
	rested: number?,                -- seconds it has stood still with nobody in sight; counted by the client alone (nil = 0 on the server)
	action: Action?, actionT: number,
	held: { by: number, limb: string, at: number }?, -- somebody carries it: id, their limb, State.time when it closed
	weapon: string?, hand: string?, -- held weapon and the limb holding it
	missing: { [string]: boolean }, -- limbs that no longer work
	supports: { Rig.Support },
}
export type Limb = {
	kind: "Arm" | "Leg", upper: number, lower: number,   -- bones
	root: Vector3, mid: Vector3, tip: Vector3,           -- shoulder/hip, elbow/knee, grip; cells at resolution 1
	side: number,                                        -- +1 right, -1 left (arcs are mirrored)
}
Pose.mix(a, b, t): State
Pose.solve(kit, rig, center, state): (CFrame, Poses, Grips?)   -- body corner, bone poses, how each limb holds something
kit.animate(state): (Rig.Poses, number?, Grips?)          -- second value: height above the ground, studs (hop)
kit.grip(state, limb, baseVoxelSize): CFrame              -- grip in the rest space of limb.lower, for a single question
```
Actions start and end only between steps. `mix` never interpolates between two different actions.

A step asks for the same poses many times (every attacker, every target, every 240 Hz tick). `Character.poseAt(alpha,
rewind)` solves each instant once and shares the result until the character's pair of states (`prev`, `now`) is replaced.
States are never mutated, so that pair identifies the step and no other invalidation is needed.

### Weapons and attacks
Types `Box, DamageProfile, Arc, Move, Guard, Weapon` as proposed by combat; `DamageProfile` adds `maxCells: number?`
(blunt hits break at most that many, first contacted first) and `shove: number` (studs/s). An `Attack` carries
`id, boxes, profile, owner, gripAt, rewind, visible?` and still yields 240 Hz segments from `advance(dt)`.
`Attack.SWINGS` stays for the scripted lab and tests.
A `Move` says two more things about itself, and its attack carries them: `light`, whatever cuts or stabs within 0.3 s of the key
(Slash, Backslash, Kesa, Rise, Crosscut, the Gladius' Cut, Cleave and Stab, RightCut, LeftCut, Cross, Dart; not the Chop and the
Spear's Thrust, which are seen coming, no blunt blow, nothing of a monster, not while the weapon is grown), and `firm`, the cubic studs of wound that it takes to break this blow where that is more than the body
behind it needs. No weapon has `firm` yet.
`DamageProfile.dent` is what a heavy blade does to the iron that holds it (only the Longsword's Chop has it): it goes on cracking
for 0.03 s instead of `Config.BladeBite`, and the plates 0.2 studs around the edge crack too. A helmet is two voxels thick and a
body breathes, so without it every blow met a new column and the Chop needed four to get in; now the second one does.

### Order of one step (Arena:step)
1. `dt` capped at 0.1 s: a hitch slows the fight instead of skipping through it.
2. State machines: time-driven transitions, buffered and chained actions start.
3. Every body moves.
4. Every active swing yields its segments. Clash, guard and wall events for the whole step are sorted by time and accepted
   only if both swings are still running at that moment. A stopped swing's path is truncated there.
5. Truncated paths are swept against every structure. Nothing has been damaged yet, so list order cannot matter.
6. Swings that finished or were stopped, and of running ones what they have left behind, are committed together: one
   mutation batch, one connectivity pass, one status evaluation per struck structure. Before that it is decided which blows
   are broken by a wound (see Decisions).
7. A fighter who lost the weapon limb or died has its running swing ended and committed the same way (step 6 again,
   each swing at most once).
8. Shoves, staggers, drops, deaths; then events are reported to the network layer.

Ultimates (`Ultimates.luau`) take part in the same step. A wave is an attack without a hand: it is swept like a blade, meets no
weapon, and ends at its third body, at its range or at anything solid. A dash is a swing whose blade goes with the body. A
grown weapon is tested against each body as a capsule and destroys a bounded ball of its voxels; whoever dies of that bursts
into chunks (`World:shatter`) in the next step, one body in a step. The chunks of a body have at most 300 parts, those of
all bodies within 5 s at most 900 (`Config.Shatter*`): `Rubble` paints specks of colour over, and what is still too much
breaks off as loose cubes. All three go past guards.

### Dangers of the arena
What harms without a hand behind it comes in through two doors, and is committed like every blow (`VoxelLab/Harm.luau`):
```lua
arena:strike(solid): stop       -- a solid thing that moves by a formula `at(t)`: press, pillar, stone, beam
arena:harm(fighter, shape): number   -- what a shape holds of a body now: spikes, fire, steam; the voxels it took
```
A solid danger is swept like a blade. Each body has its own end of it: when the thing has left the body, at the armour that
holds it back there, or when a blunt blow is spent on that body; after that the same activation never harms it again. What stays
in a body longer takes it piece by piece (`Config.DangerCut`). Whoever is in the evading window of a roll is untouched, and may
meet it after that. Dangers pass through loose pieces. They push away from their own middle, and their impacts have the kind of danger
as `weapon` and no `by`. A shape is a function from a point in the world to a rank: the lowest ranks are taken first, up to `most`; `skin`
takes only what lies open. Damage below the toughness of a voxel adds up, so fire of 25 needs four touches for flesh and eight for iron.
**A voxel that has lost half no longer holds anything together**: fire all around a neck or an ankle severs it after two of the four.

A `HighPress` hangs high enough for a Colossus with his arms up (18.5 studs) and comes to rest on him: `Trap.held` is the share of its
way at which what stands under it has used up its force (durability, volume, `dense`), looked at from 0.15 s before it falls until it
rests. Server, blow and view all go through `HazardMotion.share(..., held)`; the view reads the attribute `Held`. `DamageProfile.jars`
staggers whom it harms whatever they weigh, and `Trap.Kind.giants` tells opponents that a giant has to mind it as a man does.

`Hazards:cast(spot)` puts a danger at a place that is known only now: its one round begins at once with the whole warning, and then the
trap, its model and its marks are gone (attribute `Cast`, so that the view plays the warning of something it has never seen before).
nil while the dangers sleep. `HurledStone` is made for it: it comes over from the front of its place on a quarter of a circle and
lands from straight above, because on a straight slant it would meet people beside its sign.

Opponents (`AI/Ground.heed`) go round a trap that rests and stay on the side they began with; if that leads nowhere they try the
other, and after both they walk over it for a few seconds as long as it rests. From the warning on they get out, those who can run at
a run, and whoever carries the head far before the body gets that out as well. A kind with `passage` is a door: it is a way like any
other until it warns.

### Being held and thrown
Two moves of a weapon (`VoxelLab/Grabs.luau`): one with `Move.grab` takes hold of the first body its hand meets, on a contact with
the volume of the body and not its voxels, and turns by itself into the one with `Move.throws`, which carries the body through its windup
and lets go of it. Neither harms anybody. No guard helps against it; a roll, a wall between them, being on the same side, or a
weight above 1.2 does. Whatever ends that second move opens the hand too: a stagger, a wall, death, or `throws.breaks` cubic studs cut out of
the arm. For 3 s nobody can seize them again.
- **Held is a state and not an action**, because whoever is held may strike, and that has its own action with a clock that runs on.
  `State.held` says who holds them; `frame` and `air` come from the hand (`Character.carried`), in the same step, after the holder has moved.
  The feet do not walk. Everything but `Attack` is refused, ultimates as well.
- **Let go of, they fall by a formula** that every client works out alike: the staggers `Thrown` (`Locomotion.THROW`: 17 studs in 0.7 s, then
  `Knockdown`) and `Dropped` (straight down, on their feet). `Locomotion.carried` gives the way, `Locomotion.lifted` the height of the feet.
  Whoever moves the body reports a wall once; that sets `stopAt`, and they fall straight down from there. Nothing else ends such a fall.
- `Listener.held(fighter, by?)` tells when it begins and when it ends (`by` nil). The impact `Grab` comes once, with `on`.

### Moves that carry their body along
`Move.rush = { distance, lift, crash }`: through its active window the body covers `distance` straight ahead, in an arc `lift` high. Its boxes
are in the frame of the body, from the ground between its feet, not in that of a hand. It aims while it warns and holds its line
shortly before it starts. It goes through other bodies and strikes each of them once and at once (`World.hold`, as with a danger).
- `DamageProfile.fells`: whoever is struck lies on their back (`Knockdown`), except from a weight of 2 on.
- **A wall ends it**: the driver of the body reports less than half of the way it should have made, `stopAt` is set, and the body stands there for
  `crash` seconds, with one impact `Wall`. `Anim/Daze` shows it, out of `stopAt` and `duration` alone. At an edge it only stops.
- **A barricade does not**: `ArenaPlace.step`, before the bodies move, breaks what a dash or a throw is about to run into, from its first step on.
  The rule is `VoxelNet/Breach`, because the client needs it too: a player's own dash opens the barricade on their screen at once (`Mover`),
  where it stands until word of it arrives. What the server has not broken after a second is solid again there.
- A long frame costs nothing of the way: the arena never steps further than `Config.MaxStep`, so the fight slows down instead. `Legs.travel` goes a
  long way in pieces of half a stud, so walls and edges end a dash where they would have ended it without the hitch.
- With a leg lost it is refused ("needs all legs").
- It can be struck all the way (`CombatState.evading` spares only rolls, the dashes of ultimates and whoever falls). Whatever breaks a leap
  while it is in the air becomes `Dropped`, and then `Knockdown`.
- **Up a wall first**: `rush.climb = { height, gap }` (the Stalker's `Drop`). Within its windup the body rears up, turns, runs `height` studs up the
  wall beside it, hangs there looking over its back, and then leaps off with the way of the rush. `VoxelLab/Climbs` looks for the wall with plain
  rays: any flat upright surface within reach that goes on high enough above it, so an arena need not know about it. The request asks
  for it itself and is refused with "no wall"; `Arena:climbable(fighter, move)` tells beforehand. The only thing that travels is the yaw of the
  wall, in the action's `yaw`; `Locomotion.climbed` and `lifted` say the rest on every side. The frame stays at the foot of the wall.

### Integrity
A plan lists parts. Each has a region, the fraction of it that must remain, a working end (hand, foot) and a link: two cell
boxes whose connection strength is the smallest number of voxels that would have to go to separate them. A link weaker than
its fraction of the intact strength breaks at that weakest place, wherever the damage put it, and connectivity then sees a
real separation. A search that finds a link strong enough also finds separate voxel paths that prove it. Each structure
remembers those paths per link; while all of them exist the proof holds and the search is skipped. When some are cut, only for
those another way is looked for, and a link that is severed is never searched again. This is exact, not an approximation, and
tested against the full search.

**A head cut in two is a dead head.** A part can name flesh that must also hang together by itself (`whole`): what counts is its
largest piece, which has to be `keep` of all of it. Two halves that only the neck or a helmet joins are two halves; the cause is
then `HeadSplit`, and the halves are pushed apart. A skull that is still whole holds the first cutting blow that would part it side
by side (`Integrity.sticks`): the blade stops in it and leaves a cleft, the second one kills. So it is for everybody on two legs,
the player too, for the Ravager and for the Stalker; the Colossus lives in its chest.

**A player's body holds the first light cut** (`Plan.holds`, given in `Kit`; a skin does not change it). Light is a property of the
cut (`Weapons.Move.light`), whoever strikes it. Its edge stops when half of a way that the body cannot live without is left: head to
hips, chest to hips, and the last leg that carries (`Integrity.holds`). A cut that takes one leg leaves the other unhurt: whoever
has just lost a leg cannot answer for a moment. A way counts as unhurt while three quarters of it stand (of a leg 0.6) and
nothing has gone into the skull, so what was cut halfway protects nobody a second time, and neck and skull are one wound. There is
no counter: all of it is read from the voxels. Heavy blows go through at once, arms and the first leg come off as ever, opponents
hold nothing. Whatever holds a blade, neck, skull or the flesh of something large, is told to everybody as `Stuck`.

`Integrity.evaluate` returns one `Status` per mutation batch:
```lua
export type Status = {
	revision: number, alive: boolean, cause: string?,
	limbs: { [string]: boolean }, arms: number, legs: number,
	locomotion: "Normal" | "Hop" | "Dead", canKick: boolean, integrity: { [string]: number },
}
```
Weapon rule: `alive and #working hands >= weapon.hands`. Kick: alive (at least one working leg follows from being alive).

### Characters and weapon models
Made in Blender (`Assets/Blender/Characters`, `Assets/Blender/Weapons`), exported as Luau data (`docs/asset-contract.md`),
so nothing has to be uploaded and the game reads the same cells the artist sees. A character is cells of 0.2 studs with a
bone and a paint index each. The loader derives region, body plan, feet and limbs from them. A new biped is data only.

### Animation
Clips are key poses written in Blender's coordinates (`Assets/Blender/Animation/clips`), exported to `Anim/Clips`. A clip
moves hips, chest, legs and the hand; the weapon itself follows the arc of the move, so the blade passes where the player
aims and the server cuts exactly what is seen. No AnimationTrack is involved: a track cannot be evaluated on the server
at 240 Hz, nor rewound for latency. Layers of a pose: gait or hop, action clip, aim, strain (missing limbs, flinch).
A clip's time is the phase of its action (windup, active, recovery), never seconds, so tempo and chains stretch it.

### Movement
Two legs: the Roblox Humanoid walks. One leg: the Humanoid's states are off and `Mover` moves the capsule in hops made by
`Locomotion`: load, take-off, ballistic flight, landing. There is no travel while the foot is down. The server moves its
own fighters with the same module, and `MovementGuard` refuses anything a hop cannot do. A server that hangs sees all that was
walked meanwhile at once. What such a hang was worth beyond the allowance's ceiling counts one time, for 0.25 s, up to 1.5 s, and
only if the server has measured it itself (`PlayerBinding.wake`, `MovementGuard.hung`); a line that stalls gets nothing.

**Rolls and dashes of players** (`Net/Follow`): a capsule reaches the server late and drawn out (a dash of 0.18 s was seen to
take a second), so a ride is the server's own path. It leaves from where the body stands, is held up by the same walls and
bodies as an opponent's (`Legs:travel`), and blade and body are on it in the active window. At its end the body waits for the
capsule (at most 1.2 s); what is left between the two is walked off at 8 studs/s, and more than 4 studs puts the capsule
right. A dash's direction stands 0.18 s before it starts (`Locomotion`), so that client and server have the same one. The
client steers its capsule to where the ride should be by now, not by speed alone (`Mover`). A roll's message brings the way
the player looks (protocol 5), and the ride starts where the player is by then, as far as `Lead` can tell. Frames are not as
long as the clock says, so a ride's time never goes back, and the capsule goes back to the Humanoid only in a step that holds
nothing of the ride any more: either mistake was worth a stud and more on a busy machine.

**A player in somebody's hand** (`Grabs`, message `held`): the server alone says where the body is. The client
draws its own body from the server's motion, like everybody else's, and puts its capsule there every frame (`Mover.hang`), so
the camera goes along and a throw begins from the right place. `Follow` takes the capsule for where it is (`MovementGuard.trust`)
as long as the body is held, thrown or falling: it comes a round trip later. A throw is a ride like a dash and ends the same
way; whoever is more than 4 studs off then is put where the body is. A body whose capsule is gone falls all the same
(`Follow.alone`). When it is let go of, the server says where that was and which way it looked (`held` without a hand, `from`,
protocol 7), together with the fall: the way of a throw is told from the body's own facing, and in the hand that turns half
round in a tenth of a second. A client that went by its own picture, one long frame old, threw the capsule 32 studs away.

**Over an edge** (`VoxelCore/Falling`): whoever has no ground within 2.5 studs under their feet falls, every body by the same rule
and with the gravity of throws. `Legs` does it for opponents (option `falls`; the labs have no floor), `Follow` for players on the
server and `Mover` on their own screen. `character.fell` tells the arena, which breaks off what they are doing (stagger "Falling")
and ends that on the ground: they go on, stagger, or lie there if they were thrown. What a body does by itself stops at an edge
(an opponent on foot goes along it, as along a wall), and
so does a push of less than 4 studs/s (shove / weight); walking, players may go over. The server lets a player's body fall by its own
clock as soon as the capsule has no ground, so a capsule that stays in the air holds nobody up. Ground is only what belongs to the
arena (`Arena.ground`, set by `Scene` from `ArenaPlace.floor`; the client takes the same parts from the folder `Combat`): a floor a
place comes with, terrain, a severed limb or another arena under an edge holds nobody up. `Hazards` takes whoever is 54 studs down,
which in the Nexus is under the dark ground, or has been falling for 2 s, for whoever struck or threw them last (3 s), and clears away
what else falls there. That takes the whole body apart, but a limb counts for the results only if a blow took it (`what` of the
listener's `damaged`). It is heard as air that closes behind them, lower each time, and a dull end (`Feedback.AWAY`, `GONE`), and `Host`
tells every client of every death (`SessionModel.Fell`; `edge`: over an edge).
`FallEye` keeps the camera up, and lets it go out over the edge after them: from 12 studs behind it the ground hid them after 0.45 s.
It does so for whoever the camera is with, the own body or one that is watched (in the picture in 74 of 74 frames, without it in 25);
whether they fall deep both ask of `Mover.hollow`. When it is done it puts the camera behind whoever it is with then.

**What comes off a body** (`Remains`, `Pieces`): the message about a cut is on the client before the engine's parts are. It
says how many pieces came off (`pieces`) and which of the cells that went are in them (`fates`, one bit each); the client
draws those, a corpse or a dropped weapon itself until the real ones are complete (attribute `Parts`), at most 0.8 s.

**Sessions and matches** (`VoxelLab/Modes`). `Session` is the only one that starts and ends a match: Hall, Gather, Loading,
Match, Results, and from there once more or back. It knows no engine; what everybody may know of it, what a client may ask and
who may do what stand in `VoxelNet/SessionModel` (attributes of the net folder, asks over the remote `Session`). A match is a
`Course`: `Endless`, `FreeForAll`, `Duel`, pure as well. `Host` joins them to players and remotes, `Scene` is what they need of
the world: the arena that stands, gates, opponents, dangers. The next arena is built on a second site 400 studs away while the
last one is still played in (`Scene.prepare`, `ready`, `swap`). `CombatServer` brings all of it together and steps it.
The workspace attribute `Auto`, set before the start, says what begins without a menu ("Endless", "Endless:Hard", "Menu", "Free").

**Encounters** (`VoxelLab/Encounters`) is the course of an endless run: Breath, Fight, Won, Move, Lost. Who comes is asked of
`Modes/Waves`, wave by wave. An opponent that has had nothing to do with any player for 25 s comes in by another way; after 60 s,
if the player has stayed where they were, it is taken out and written to the log. Opponents go for a player 3 s after its client
has said that it shows the body (`Protocol.encodeSeen`), or once it strikes.

**The arena and its gates.** `Scene` builds `ArenaPlace` from a Configuration at one of its two sites; the workspace attribute `PlainFloor = true`
(set before the start) or a test session gives a bare floor instead. `Gates` (pure) chooses who comes from where: the gate in
view and 40 to 60 studs from the players, never the one behind a lone player as long as there is another; one gate in the first act,
two in the second, three later. 3 s before a fight (`Encounters.CALL`) the opponents stand behind the bars and the clients
are told which gates to point to (attributes `Gate1` to `Gate4` of the net folder); with the fight the bars rise. Whoever comes in runs to
the nearest player and is itself from 25 studs on; only the very first opponent walks (`Director`, `Spawn.entrance`).
Whoever loses sight of everybody hears after 1.5 s where the nearest player stands.

**Ways round things.** `Route` turns the wish of somebody who walks (`Legs:steer` with `ahead`) by the least angle at which rays
of the body's width pass, and keeps to that side. It needs no map, so barricades may break and stand up again. It does not
find the way out of a maze: obstacles must bulge towards whoever comes. Giants go through barricades instead (`Options.through`).
`Legs` slides along whatever it touches and keeps the speed that goes along it. Where walls, pits or platforms lie between, the wish
is turned before that by a map: `Arenas/Grid` (cells of 2 studs, one node for every ground in them, room to the next wall for men and for
giants) reckons once for each target which node is next from everywhere, `ArenaPlace.way` asks it in the world, `Arenas/Guide` does so every
0.3 s for whoever wants to get to somebody. ArenaPlace tells the map what breaks and stands again, `Hazards` what is active (`danger`)
and what of it is solid at this moment (`bar`). Of a danger only what always stands is a wall of the map, its posts and frames, from the
same data that makes them solid (`Footprint`). What is active costs a detour of about 14 studs. What is shut, a bulkhead, a barrier, a grille, a
press that is down, is a wall for everybody who has any other way, however long; who has none goes up to it and on when it opens. It is
told when the part itself comes and goes, so never while somebody stands in it.

**Which arena, and how it is laid out** (`VoxelLab/Arenas`). `Schema` is the contract; an arena is data. `Rotation` says which one comes,
`Configure.pick` draws layout, traps and entrances from a seed and from what was played lately, `Check` refuses what is unfair and says
which rule and where. What was refused is drawn again, up to 20 times, then it is the layout as drawn by hand. A new layout is right when
`U_Arenas_Test` is green: as drawn, with every group of entrances, and with 200 seeds.

**The player's camera** (`Shoulder`) looks over the left shoulder and 20 degrees down; that view strikes level. It is moved, never
turned, so facing and aim do not depend on the offset, and beside a wall the offset shrinks. With a wall at the back the lens goes up
along it and looks down more steeply. A new capsule turns the camera to where the body looks, not the body to the camera.

**What stands before the lens** (`Veil`, `CombatVeil`). Pieces of the arena with the tag `ArenaCover` become see-through as a whole. What
shines on them (Neon, flames) is gone altogether within 10 studs of the lens and as it is from 13 on, whether it hides anything or not
(`Veil.glares`): at a start in The Grid the picture over a console was a pale blot in a corner although it was 95 % clear. Dangers keep their light. Of
a body only the parts that cover the player do, as if there were a window in it, and those close beside at half: what a monster is about to
do is told by arms, head and shoulders, and they stay solid. The limb it strikes with never fades by more than half, nothing within 0.6
studs of the player does at all. From the lens a part and the window are compared as two rectangles; 27 sight lines
for each part cost 14 times as much. The camera does not step aside for a body: that would move the view with every step of the opponent.
What comes within 5 studs of the lens is gone altogether, wherever in the picture it is (`Veil.AT`), and the window of a great body is up to
3.2 times as wide (`Veil.wide`, by its height). Corpses and what was struck off get the same window (`CombatVeil.lies`), only that nothing
beside the player fades by half; the camera goes through all of it, a corpse in its way would push it to the ground. Ornaments of a skin are
no cells of the body, they are told to the window by `Adorn` (`hung`, `follow`).
What shines by itself is as clear as the parts around it, so no heart hangs in the air. A weapon in a hand clears like the body, and like
the arm not while it strikes. Only what stands on this side of the player, measured level, clears: from above, the chest of a giant in
front of them is nearer to the lens than they are.

**HUD, menu, results** (`HudModel`, `MenuModel`). They know the state of the session (`SessionModel.read`) and nothing else, so every page
can be laid out and drawn without Studio: `UnitTest/Pages` lists them, `Q_Screens_Test` looks for letters that are too small, cut off or
lie over others, `tools/look.sh` makes pictures. What a player presses is asked of the server (`Ask`); the page changes only when the
session does. While the menu lies over a fight the keys of the fight are off and the feet stand (`Mover.still`).
A `ScreenGui` begins below Roblox's own bar (58 points) and between the notches. The HUD is laid out in that part (`CombatHud.layout`, `area`),
not in `ViewportSize`; what points at the world, like the marks of the gates, is reckoned with the whole screen and moved by `from`. The
runner has both (`GetInsetArea`, two of the phones with a notch). On a phone nothing to read or press may lie on the own body
(`Q_Screens_Test`): what is announced stands right under the line at the top, or in its place while a great opponent has a bar.
It takes that place too when both would say the same. The mark of a gate goes under whatever there is to read where it would stand.
For a finger the menu gives its buttons what height the screen has left, up to 44 points (`MenuModel.measure`); on the shop page the cards give way
to that.
Being ready for the next wave (`HudModel.ready`) is offered while at least 2 s are won by it. A gamepad and two thumbs have no button left for
it: the one for a feint says it as long as the own body does nothing, and on a phone it reads READY then. `InputContext.Sink` is not used for that, its reference leaves open whether it
takes only the shared key from the fight or all of them.

**An offered duel** (`MenuModel.offers`, `CombatOffer`; the rules are `SessionModel`'s). On the page of the duel, "Ask somebody" shows
everybody who has no fight to go to; so does one's own duel as long as nobody has come, with room for three. Whoever is asked gets one
line with the name, the terms, the seconds left, Refuse and Accept; whoever asks gets one with Take back. It lies where nothing can be
pressed: over the title of the menu, in the shop above the figure (`Q_Screens` compares both with every button behind). It cannot be
pressed in its first 0.6 s, because it may have come under a finger that was after something else. It selects nothing on a gamepad by
itself: the key of the menu, which it names, leads to Refuse and the answer leads back. A No and no answer read the same for the one who
asked. While a page of results is open or others have the arena, nothing is drawn.
**What a gamepad has selected** is chosen by a page only when nothing is selected that can be seen (`Look.seen`).

**The shop page** (`ShopModel`, `CombatShop`, `ShopStage`). Shop and inventory are one page. `ShopModel` holds the account as `Counter` has
sent it and works out cards, state (worn, yours, within reach, beyond it, closed), actions and sentences; whatever can be pressed is what
`CounterModel.can` grants, and nothing on the page changes before the server has answered. Buying takes two presses, and the second button
is not where the first one was. A button that gets no answer is let go after 12 s and the account asked for anew. As long as
`Catalogue.DECIDED` is false the tab for coins says that they cannot be bought, and has no button; a price in Robux only ever comes from
`GetProductInfoAsync`. The pictures on the cards are worked out from the data of a skin or a weapon (`Portrait`: front or flat side, on a grid
of the body's own cells, about 50 rectangles each), one in a frame, so a new skin needs no picture. The stage is a niche 76 studs under the
middle of the arena with walls all round and lamps of its own; the body in it is a second `ClientWorld` with one fighter that thinks it is the player's own,
so kit, skin, ornaments, weapon and poses are those of the game, and its strikes are predictions that nobody confirms. While the page is
open the camera is `Scriptable`, every frame of the game still goes on from where the player had it (`level`), and the body does not follow
it (`Mover.away`). The page can be opened by whoever nobody can strike (`MenuModel.idle`): in the hall, while players gather, or without a body.
It shuts by itself when a match begins or the body comes back. What a match brings in coins stands in the list of who fell and on the
results (`Earned`), there with the reason if it was less than it could be, also of a single wave; the gift for somebody new on the button that
leads to the shop. Of what one cannot afford yet the nearest card says how many coins are missing, if they are of the kind one earns.
The light of the stage is there to show colours. In Studio two lamps behind the body coloured its face as well, as if nobody asked which way
a surface looks (a conclusion from the picture; no reference says so). So nothing relies on it: everything that falls on the body is white, whatever side it comes from, and as much as in an arena; the
orange behind the gate ends before it. `Q_Shop_Test` adds up all lamps for every cell (the first set of lamps gave five times as much, half of
it orange). `Lighting.Ambient` is changed on this client while the page is open, so that there is light before the lamps are worked out
somewhere. It is given back afterwards, also when the server has set another meanwhile. Roblox's touch controls are off for as long
(`GuiService.TouchControlsEnabled`).
Where the stage stands, and when, is a matter of its lamps. Seen in Studio with the stage 3000 studs up: its lamps shone five seconds and more
after the first picture. Roblox says of `Camera.Focus` that light is worked out first around it and that lamps "may not render at distances far
from the focus". So the stage is near the focus that the player has in the hall, and in the world, lamps lit, from the moment a page is open
that leads to the shop (`ShopStage.wait`); in a fight nothing of it is there. Under the ground, because its walls have to be real while it
waits (without them the place would count as open sky) and above the arena they would throw a shadow into it. No floor, pit or lamp of any arena
reaches it; `Q_Shop_Test` looks at all layouts. When it opens only the fire behind the gate changes: it flares up, and flickers.
Tests: `V_Page_Test` (what it says), `Q_Shop_Test` (with the real client and server), `Q_Screens_Test` (whether it can be read and hit).

Who felled whom stands at the right for 4 s (`HudModel.told`, `kills`, out of `SessionModel.Fell`), the newest first, at most 3 lines and on a
phone as many as there is room for above the round buttons, which is one. When there are too many the oldest goes, but not what the player did
or suffered as long as there is another. The coins of a wave come in the same moment as its last kill. The kill is the event, so
the coins have a row of their own below (`HudModel.gain`), never one of the kills'; where there is only one row they wait until the kill has had
its time, at most 8 s, and then have theirs. They do not move up when a kill goes.

**The curtain** (`CombatCurtain`) falls while a place is changed (stage Loading, phase Move) and rises when the own body stands there,
after 6 s at the latest. Only then does the client say that it sees its body (`encodeSeen`): countdown and opponents wait for that.
Until Fight nobody leaves their place (`SessionModel.still`): the client predicts no step, roll or blow then, but may turn and change
the weapon.

### Opponents
An opponent sends the same intents as a player to the same state machine and gets no information a player would not have: it
perceives after a delay, forgets, misjudges distance, and may not attack while too many others already do.
`Caps.tempo` makes its windups longer so that they can be read. Losing limbs changes its plan through the same `Status`.

### Severed pieces
One connected component = one assembly: parts are greedy boxes of equal colour welded to one root
(`docs/presentation-results.md` has the comparison). `Config.MaxFragments` pieces at most, for `FragmentLifetime`
seconds; pieces of up to `CrumbVoxels` cells go first and after `CrumbLifetime`.

What is cut is cut in the step of the blow. Only the parts of a piece or a corpse may come later: with `Arena.new(…, spread = true)`,
as the game's server has it, one step builds `Config.BuildParts` of them, `BuildMore` more in every further step that has work left, at
most `BuildMost`. A corpse of 227 parts is there after about nine steps. Until then clients show the piece that they cut out of their own
copy of the body. Velocity, impulse and network owner are given when it enters the world. Without `spread`, as in tests, all is built
at once.

### Replication
Live bodies exist as parts on the server only (container: a server-created `Camera`; verified not to replicate in this
engine build, and guarded at run time). Clients build their own body from kit + occupancy bitmap and pose it with
`Pose.solve`. A cut sends the **whole occupancy bitmap** (75 bytes for the mannequin; Player 499, Raider 760, Brute 1350), not a delta: a later message always
supersedes an earlier one, so a gap cannot corrupt a client. Fragments and corpses are ordinary replicated physics parts.
Measured reason: engine replication of posed bodies costs about 28 KB/s per body per client (452 KB/s for 16 bodies).

### Latency
`A = clamp(rtt/2, 0, 0.06)`: an attack starts A seconds in. `Rw = clamp(rtt - A + 0.07, 0, 0.15)`: the attacker's swing is
tested against targets as they were Rw ago, using current voxels. Swing against swing is never rewound. A guard blocks if
it was up in the attacker's view **or** is up now: losing a limb is permanent, so doubt favours the defender. A guard counts
as raised A seconds before its message arrived, as an attack does.
The attacker's own body arrives `A + 0.06` seconds behind that swing (0.06: what the engine takes to hand on the motion of a
capsule, measured). While a player strikes, the blade is therefore moved on with `Lead`: at the last speed and turn for that
time, at most 0.15 s, 1.4 studs and 1.2 times the walking speed, less while either is changing, never into a wall or over an
edge, not in a dash and not within 0.1 s of a roll or a stagger. `Character.led` applies it to the grip only: the body
stands, is seen and is struck where it has arrived.
While a blade cuts its body turns by 300 degrees a second at most (`Locomotion.CUT_TURN`, the only place to change it; math.huge: no
limit), and is back at its full speed 0.15 s later. Windup and recovery are free, and the camera always is: the body comes after it. It
holds for every body (`Locomotion.turning`), for a player on both sides: the server measures it 0.06 s and the latency later, for that is
how old what arrives of the capsule is (`Follow`). A quarter turn thrown into a cut set the blade that is seen 4.3 studs apart from the
one that cuts, now 1.7 (150 ms: 5.6, now 2.3). One at the end of the windup still does by 3 to 4.
The own body on the screen runs ahead of the server's by the same time, but has to stand in the same pose at the same place, or the
blade on the screen is not the one that cuts. Its breath and its steps are therefore drawn to the server's (`ClientWorld.CATCH_UP`,
`InStep`), the steps by at most a quarter of their pace; what hitches took apart, 1.9 rad of a stride in the test, is gone after two strides
at most. The breath hurries the more the farther it is off, up to three quarters: a server that hangs for 1.4 s is met again after 1.9 s
(4.3 at a fixed quarter).

**When the server hangs** it leaves out all but `Config.MaxStep` of that time, and the screen does not. `ClientWorld.motion` sees it in a
packet whose time went on by more than the body's clock in it, and `acts` keeps what somebody else does in step with that: it stands
still 0.1 s after the newest packet, which is as far as the server gets in its long frame, and begins later by what was left out
(`later`; the action, a hold, the traced grip and a grown weapon together, and only what was said before the hang). A heavy blow
strikes as long before or after its picture as without a hang (0.08 s, `tools/gap.luau`); it was 0.22 s off at 0.4 s, 0.72 at 0.9.
What one has begun oneself is not given up as long as nothing is heard (`QUIET`, `PATIENCE`), so it is seen once. Not solved: the wound
of one's own blow comes later than the blade by as long as the server hung, and others stand and then take half a stud in one frame.
On a line that loses every seventh packet a hole of more than 0.17 s looks like a hang: 6 frames of 1602 stood still, none at 5 %.

### Guard
A blade can only be on one side of a body, so a guard is a *line* (Left, Right, High, Diagonal for the katana's Kesa), each
a set of arm and blade poses over aim in `Weapons`, fitted per weapon against recorded swings. Blocking is still blade against blade; nothing is reduced by a number. A raised guard that moves to
another line stays up on the way and cannot parry again. An attacker with latency meets the guard they saw.
The parry window counts from the press, but a guard only stands after its `raise`: what is left for a parry is the window less
the raise. `Weapons.validate` asks for at least 0.05 s of it (`Weapons.PARRY`). Hammer, Spear, Shield and Cleaver had nothing
left until December 2026 and could never parry.
- The player holds one key. The server picks the line that meets the nearest swing coming from the front, as far as that
  player can have seen it (half their round trip ago), and moves the guard when a new swing starts. An explicit line wins.
- A guard counts only against attackers in the defender's front half: nobody braces against a blow from behind, even where
  the raised blade happens to stick out into its path. Towards the flanks it blocks less and less by geometry alone. Both are
  assumptions of the lead, not decisions of the user.

- A kick (any profile marked `unblockable`) goes past a raised guard, and the stagger ends the guard: the answer to somebody
  who only guards. It still meets a live swing.
- Without an arm that could hold a weapon the same button kicks in earnest: `Weapon.armless` names the move that takes the place
  of all others (`Kick`/`Drive`: 18 cells instead of 6, 0.42 s of warning instead of 0.3, and whoever it harms goes down, not twice
  running). `CombatState.choose` decides, for the server and for the client's prediction. Who has only dropped the weapon keeps
  the ordinary kick, and nobody can ask for the other.
- A blow or a guard that the client showed and the server refuses is drawn back like a feint (0.15 s, only on that screen); a stagger that
  arrives meanwhile starts from the pose shown. Nothing the player does next waits for it (`P_Refused_Test`).
- A blow asked for while another runs waits on both sides (`CombatState.BUFFER`) and begins by one rule, `CombatState.follows`: as soon as it
  may, but not before the key went down; the server gives back the way of the request, at most `Config.MaxAdvance`. The client begins it by
  itself on the server's clock (`late`), so nothing of the windup is skipped. Out of a guard a blow begins with the key, a riposte with
  its short windup. What the client could not foresee starts from the pose shown and catches up within the windup (`catching`).
- **Heavy stays heavy.** A quick key asks for whatever can follow the running blow, so that the same key makes a series; the heavy key
  always asks for the heavy blow (`CombatState.meant`). Where that cannot follow (a Chop after a Chop, a Crosscut out of a Kesa) it
  waits for the whole rest of the running blow instead of `BUFFER` seconds, and begins with its full windup (`CombatState.kept`). A guard,
  a roll or a quick blow asked for meanwhile takes its place.

**With a shield.** `CombatState.guards` says what a body guards with: the plate `Shield` as long as it has that and a free arm to raise it,
else the weapon in its hand. The action then names the weapon `Shield` and the limb that carries it, so server, clients and replication need
no field for it. A weapon with `strapped` sits on the lower bone of its limb whatever the wrist does (`Weapons.strap`); its box is
the shield one sees and 0.1 studs more on every side, so that a blade is stopped before it touches a voxel.
- It has two lines: `Front`, at the height of the blow, and `High` over the head. The names of a blade's lines mean one of them.
- It holds light blows from the front and from its own side. It is told, heard and seen as `Shield`, a parry as `Parried`.
- It leaves open the side of the weapon hand, also from straight ahead (`Weapons.open`), and the back. That is geometry, not a rule: the
  lines are fitted so that such blades meet the body first (`tools/guardfit/shield.luau`).
- It does not hold heavy blows (`CombatState.holds`). They go into its voxels, which crack and break as any iron, and push it aside: for
  0.75 s he is open, long enough for the next light blow of whoever recoils 0.4 s and is ready. Unless the shield is raised into the
  blow in time: that is a parry, as with a blade. Raised `High` 0.12 to 0.2 s before Smash and Swing are live (Chop: 0.16 to 0.2) it
  costs him nothing; a frame later the blow is in the iron already. A kick and an ultimate go through even then.

Four blows of a longsword at a Sentinel, voxels lost without his guard and with it: Slash 59 and 0, Backslash 72 and 35, Chops with a
Slash among them 47 and 160 (the shield is gone).

### Sides, and who answers for a death
Whoever runs a match sets two fields of a fighter, between any two steps: `side` (two of one side cannot harm each other; nil:
everybody can) and `safe` (no fighter can harm it: just back, countdown, hall). One rule reads them, `CombatState.spares(by, on)`, on
the server and on every screen. For a blow that is spared nobody stands there: no contact, no stop, no `Evaded`, no place among
a wave's targets, no giant's blow, no quake, no guard, no parry; two swings pass each other only if both are spared. Hazards ask neither.

`Arena.culprit(fighter)` is whoever struck, shoved or parried that body in the last 3 s and is still there; `Listener.died` tells it.

A quake throws everybody on the ground within its radius, except who is in the air or has rolled: from `evadeFrom` of a roll until
0.35 s after it. Such blows are announced for about a second, so the roll that answers them is over when they land.

### What a blow shows
`Feedback.KINDS` has one recipe per kind; `CombatFeel` carries it out on every screen, with the direction of the blow. Heavier weapons
sound lower and louder and hang longer (x 0.75 at heft 0, x 1.25 at 1). `Q_Feedback_Test` holds any two kinds apart: always by ear, and by
eye or hand as well, in at least 3 of 8 ways.

| what happens | ear (recording at its speed) | eye | the weapon hangs | camera of the striker | struck body, if nothing came off | shown to the striker |
|---|---|---|---|---|---|---|
| light blade, flesh | cut 1.15 | 3 sparks, the wound itself | 45 ms | in, 0.5 | - | at the touch |
| heavy blade (heft from 0.5) | cut 0.85, crush 1.3 | 5 sparks, 3 dust | 90 | in, 1 | - | at the touch |
| hammer | crush 0.9 | 2 sparks, 10 dust | 110 | in, 1.3, ground 0.15 | - | at the touch |
| armour | clash 1.35, snap 1.5 | 14 sparks, small ring | 50 | thrown back, 0.9 | sways 0.25 | at the touch |
| plate breaks off | snap 0.7, crush 1.15 | 12 sparks, 16 chips, 10 dust, wide ring | 80 | in, 1.1, ground 0.25 | - | server |
| shield | crush 1.25, clash 0.7 | 5 sparks, 8 dust | 70 | back, 1 | sways 0.45 | at the touch |
| block | clash 0.85, step 0.8 | 10 sparks | 60 | back, 0.7 | sways 0.35 | when steel meets steel |
| parry | clash 1.75, snap 1.7 | 18 sparks, ring, the brightest flash | 120, both | back, 0.8 | stagger of the striker | as a block, then the server |
| clash | clash 1.15, draw 1.5 | 22 sparks, flash | 80, both | back, 1 | both sway 0.3 | when steel meets steel, else server |
| limb off | cut 0.7, crush 1.55, snap 0.8 | 30 chips, 5 dust, ring | 140 | in, 1.5, ground 0.35 | - | server |
| stuck in a monster | crush 0.75, draw 0.55 | 4 chips, 4 dust | 130 | back, 0.9 | - | as a cut, then the server |
| danger of the arena | as its kind, and a thud no weapon has; what burns hisses | as its kind, 8 dust more, ground 0.15 more | - | - | - | server |

Whoever is struck gets the jolt with 1.7 instead of 1, along the blow. Watchers see and hear the same, without a jolt; the ground's part
fades over 45 studs, sound over 90. Everybody but the striker is shown a blow in the moment in which the blade is drawn touching.

**The striker does not wait.** `Contact` looks for the first body, armour, shield, guard or live blade on the way of the drawn weapon since
the frame before, and that is shown at once. A guard that is still rising here, but will be up when the blow is judged, counts as
steel. Then:
- At what will most likely stop it (steel, iron that endures it, a blunt blow, flesh that clings) the weapon hangs until the
  server's word, at most 0.12 s. A word that says otherwise lets it go on, and it makes good the time.
- If the server says the same kind, nothing is shown again. If it says another, only what that has more is shown: sounds not heard yet,
  the missing sparks, the rest of the jolt. A blow that throws back jolts in full even after one that fell in.
- A swing that was stopped has gone on here for a moment. The recoil starts from where the weapon is drawn, and the difference
  is lost in it over 0.2 s.
- What cannot be taken back is never guessed: a wound, a limb, a broken plate, a parry come from the server only.
- A loose piece is heard at half volume and holds nothing: a blow that missed must not feel like a hit.
Hanging, swaying and recoil are pictures; no time of the server moves.

## Decisions
Taken by the lead where the specification left room; none was confirmed by the user. Each can be changed on its own.
| question | decision |
|---|---|
| Who aims the guard? | The server, in line and height; the player only times it |
| What beats a guard? | A kick, a second attacker, coming from the side or behind; a shield also a heavy blow, and any from the side of the weapon hand |
| Does a flesh hit interrupt the victim? | Its blow, yes: a wound of `steady` cubic studs (the opponent's, else its kit's, else 0.25) or the loss of a limb breaks a windup or a swing for 0.25 s, unless that blow touched the other within 20 ms. Not twice in a row: no blow is broken for 1 s after that stagger, and the first one begun within 3 s is struck however slow it is (`CombatState.SPARED`). The stagger is divided by weight, so a giant strikes on; `steady` is a value of its own because weight would shorten the stagger of a parry as well, and the parry is the answer to the heavy ones. It ends no guard and no walk. Else only by consequence: losing the hand, dying, or a profile with stagger (kick) |
| When have two blades met? | When their flanks pass within 0.4 studs, for two who face each other and have not touched each other yet; else only when they touch |
| Kick with one leg? | Yes, a hop kick. The survival contract says kick is available while alive |
| One-handed sword after losing the right arm? | It drops; it can be picked up with the other hand |
| Do windup or recovery blades clash? | No, only active swings and guards |
| Static contact | `minSpeed`: a resting blade does not cut |
| Server Authority mode | Not now. It needs a place setting only the user can change and cannot predict voxel bodies. Movement stays on a standard capsule, so adopting it later replaces only MovementGuard |
