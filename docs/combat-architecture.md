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
| S.Obstacles [combat] | world geometry against blades and contacts |
| S.Lead [combat] | where the body of a striking player is by now, while the server still has it where it was |
| S.World [main] | structures, contacts, the cut transaction, fragments, dropped weapons |
| S.Character [main] | one posed body: motion, history, supports, held weapon |
| S.Arena [main] | fighters and the order of one simulation step; reports events |
| S.Grabs [destruction] | taking hold of a body, carrying it, letting go of it: every way in which it ends |
| S.Harm [main] | shapes and attacks without a hand: what hazards hand to the arena |
| S.Legs [movement] | Locomotion for fighters the server drives: walls, ledges, distance to others |
| S.AI.* [ai] | archetypes, what an opponent has noticed, tactics, brain, spawning |
| N.Protocol [netcode] | byte layouts, encode/decode, ids |
| S.Net.* [netcode] | replication, request validation, movement validation, player binding |
| P.Mover [movement] | the player's capsule: Humanoid on two legs, hops by velocity on one |
| P.CombatInput, CombatClient, CombatFeel, CombatSound | input, local bodies, hit-stop, trails, camera, sound |
| UnitTest.*, Bench [qa] | acceptance tests, invariants, benchmarks |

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

### Integrity
A plan lists parts. Each has a region, the fraction of it that must remain, a working end (hand, foot) and a link: two cell
boxes whose connection strength is the smallest number of voxels that would have to go to separate them. A link weaker than
its fraction of the intact strength breaks at that weakest place, wherever the damage put it, and connectivity then sees a
real separation. A search that finds a link strong enough also finds separate voxel paths that prove it. Each structure
remembers those cells per link; while all of them exist the proof holds and the search is skipped. This is exact, not an
approximation, and tested against the full search. `Integrity.evaluate` returns one `Status` per mutation batch:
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
own fighters with the same module, and `MovementGuard` refuses anything a hop cannot do.

**Rolls and dashes of players** (`Net/Follow`): a capsule reaches the server late and drawn out (a dash of 0.18 s was seen to
take a second), so a ride is the server's own path. It leaves from where the body stands, is held up by the same walls and
bodies as an opponent's (`Legs:travel`), and blade and body are on it in the active window. At its end the body waits for the
capsule (at most 1.2 s); what is left between the two is walked off at 8 studs/s, and more than 4 studs puts the capsule
right. A dash's direction stands 0.18 s before it starts (`Locomotion`), so that client and server have the same one. The
client steers its capsule to where the ride should be by now, not by speed alone (`Mover`). A roll's message brings the way
the player looks (protocol 5), and the ride starts where the player is by then, as far as `Lead` can tell. Frames are not as
long as the clock says, so a ride's time never goes back, and the capsule goes back to the Humanoid only in a step that holds
nothing of the ride any more: either mistake was worth a stud and more on a busy machine.

**A player in somebody's hand** (`Grabs`, message `held` of protocol 6): the server alone says where the body is. The client
draws its own body from the server's motion, like everybody else's, and puts its capsule there every frame (`Mover.hang`), so
the camera goes along and a throw begins from the right place. `Follow` takes the capsule for where it is (`MovementGuard.trust`)
as long as the body is held, thrown or falling: it comes a round trip later. A throw is a ride like a dash and ends the same
way; whoever is more than 4 studs off then is put where the body is. A body whose capsule is gone falls all the same
(`Follow.alone`).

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
0.3 s for whoever wants to get to somebody. ArenaPlace tells the map what breaks and stands again, `Hazards` what is active (`danger`).

**Which arena, and how it is laid out** (`VoxelLab/Arenas`). `Schema` is the contract; an arena is data. `Rotation` says which one comes,
`Configure.pick` draws layout, traps and entrances from a seed and from what was played lately, `Check` refuses what is unfair and says
which rule and where. What was refused is drawn again, up to 20 times, then it is the layout as drawn by hand. A new layout is right when
`U_Arenas_Test` is green: as drawn, with every group of entrances, and with 200 seeds.

**The player's camera** (`Shoulder`) looks over the left shoulder and 20 degrees down; that view strikes level. It is moved, never
turned, so facing and aim do not depend on the offset, and beside a wall the offset shrinks.

### Opponents
An opponent sends the same intents as a player to the same state machine and gets no information a player would not have: it
perceives after a delay, forgets, misjudges distance, and may not attack while too many others already do.
`Caps.tempo` makes its windups longer so that they can be read. Losing limbs changes its plan through the same `Status`.

### Severed pieces
One connected component = one assembly: parts are greedy boxes of equal colour welded to one root
(`docs/presentation-results.md` has the comparison). `Config.MaxFragments` pieces at most, for `FragmentLifetime`
seconds; pieces of up to `CrumbVoxels` cells go first and after `CrumbLifetime`.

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

### Guard
A blade can only be on one side of a body, so a guard is a *line* (Left, Right, High, Diagonal for the katana's Kesa), each
a set of arm and blade poses over aim in `Weapons`, fitted per weapon against recorded swings. Blocking is still blade against blade; nothing is reduced by a number. A raised guard that moves to
another line stays up on the way and cannot parry again. An attacker with latency meets the guard they saw.
- The player holds one key. The server picks the line that meets the nearest swing coming from the front, as far as that
  player can have seen it (half their round trip ago), and moves the guard when a new swing starts. An explicit line wins.
- A guard counts only against attackers in the defender's front half: nobody braces against a blow from behind, even where
  the raised blade happens to stick out into its path. Towards the flanks it blocks less and less by geometry alone. Both are
  assumptions of the lead, not decisions of the user.

- A kick (any profile marked `unblockable`) goes past a raised guard, and the stagger ends the guard: the answer to somebody
  who only guards. It still meets a live swing.

### Sides, and who answers for a death
Whoever runs a match sets two fields of a fighter, between any two steps: `side` (two of one side cannot harm each other; nil:
everybody can) and `safe` (no fighter can harm it: just back, countdown, hall). One rule reads them, `CombatState.spares(by, on)`, on
the server and on every screen. For a blow that is spared nobody stands there: no contact, no stop, no `Evaded`, no place among
a wave's targets, no giant's blow, no quake, no guard, no parry; two swings pass each other only if both are spared. Hazards ask neither.

`Arena.culprit(fighter)` is whoever struck, shoved or parried that body in the last 3 s and is still there; `Listener.died` tells it.

A quake throws everybody on the ground within its radius, except who is in the air or has rolled: from `evadeFrom` of a roll until
0.35 s after it. Such blows are announced for about a second, so the roll that answers them is over when they land.

## Decisions
Taken by the lead where the specification left room; none was confirmed by the user. Each can be changed on its own.
| question | decision |
|---|---|
| Who aims the guard? | The server, in line and height; the player only times it |
| What beats a guard? | A kick, a second attacker, coming from the side or behind |
| Does a flesh hit interrupt the victim? | Its blow, yes: a wound of `steady` cubic studs (the opponent's, else its kit's, else 0.25) or the loss of a limb breaks a windup or a swing for 0.25 s, unless that blow touched the other within 20 ms. Not twice in a row: no blow is broken for 1 s after that stagger, and the first one begun within 3 s is struck however slow it is (`CombatState.SPARED`). The stagger is divided by weight, so a giant strikes on; `steady` is a value of its own because weight would shorten the stagger of a parry as well, and the parry is the answer to the heavy ones. It ends no guard and no walk. Else only by consequence: losing the hand, dying, or a profile with stagger (kick) |
| When have two blades met? | When their flanks pass within 0.4 studs, for two who face each other and have not touched each other yet; else only when they touch |
| Kick with one leg? | Yes, a hop kick. The survival contract says kick is available while alive |
| One-handed sword after losing the right arm? | It drops; it can be picked up with the other hand |
| Do windup or recovery blades clash? | No, only active swings and guards |
| Static contact | `minSpeed`: a resting blade does not cut |
| Server Authority mode | Not now. It needs a place setting only the user can change and cannot predict voxel bodies. Movement stays on a standard capsule, so adopting it later replaces only MovementGuard |
