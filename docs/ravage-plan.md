# Ravage Arena: plan and contracts

Branch `ravage-arena`, started 2026-12-26 from `9003fd4`. Builds on `combat-architecture.md` and `asset-contract.md`; both stay valid
unless a line here says otherwise. State of the work: `ravage-progress.md`.

## Audit: what exists, what is missing
| area | works and stays | missing or wrong |
|---|---|---|
| Hits | 240 Hz swept boxes against posed voxels, rewind for latency, one contact per voxel, walls, unique attack ids | **A cut lands late.** Contacts are collected at the moment of touch, but `Arena:step` commits a blade's swing only when its active window ends: up to 0.16 s after the blade went through. The hammer already ends its blow at the body |
| Impact | hit-stop, trail, camera, sparks, sound, drawn from the client's own guess of a contact | the server never says what kind of hit it was: flesh, armour, block, parry and clash cannot be told apart reliably |
| Lifecycle | windup, active, recovery, chain, feint, cancel, buffer | no thrust, no roll, no knockdown |
| Parry, clash | parry window, parry stagger, clash by weight, all server side | the defender gains nothing of his own; feedback is guessed |
| Injury | limbs, hop, death, dropped weapons, all from voxels | nothing for pairs of blades or shields |
| Stamina, ultimates, HUD | none | all of it |
| Opponents | perception with delay, tactics, turns, two archetypes | personality is welded to the archetype; no adaptation; four fighters missing |
| Anatomy | bone lists are data, `Integrity` knows no anatomy | `Kit.load`, the plan and the animator are for bipeds only |
| Toughness | per-voxel durability exists | every voxel is equally soft and a blade destroys all it touches: no armour |
| Place | an 80 x 80 platform | an arena worth fighting in, and a reason for the next fight |

## Decisions
| question | decision | why |
|---|---|---|
| When does a cut land? | When the weapon **leaves** a body (or the swing ends); its motion is followed 50 ms ahead, so a gap between arm and chest is not the end. First contact is reported at once | pieces part as the blade comes out; still one mutation batch, one connectivity pass and one verdict per body and swing |
| Armour, shields, plates | One mechanism: **toughness per paint**. A weapon that meets a voxel it cannot destroy stops there | the Brute's iron, the Sentinel's shield and the Colossus' plates are the same rule, and it is geometry, not a damage multiplier |
| A shield | Voxels of its bearer, on the forearm bone | it blocks where it is, breaks piece by piece, and goes with the arm, without any code that says so |
| Monsters | the same Arena, state machine, sweeps and integrity; their limbs are natural weapons, like the kick | no second combat system |
| Who has the ultimate? | A meter per weapon carried. Damage of an ultimate itself charges nothing | otherwise one weapon earns another one's ultimate, or an ultimate pays for the next |
| Flash Dash of 3 studs | default 9 | two bodies stand 2.2 studs apart: 3 studs end inside the first enemy and cannot pass through one. One number in `Weapons` |
| Roll | any direction, one motion turned by `yaw`; needs two working legs | the same skill covers left, right and the rest; losing a leg costs something |
| Movement authority | capsule of the client, `MovementGuard` on the server, as now | Server Authority needs a place setting only the user can change, and voxel bodies cannot be predicted by it |

## Contracts
Types are in `Pose.luau` and `Weapons.luau` already. Change a contract only through the lead.

**Actions.** `Attack`, `Guard`, `Stagger`, `Roll`, `Death`. A stagger's `move` names its cause: `LimbLost`, `WeaponLost`, `Feint`,
`Draw`, `Parried`, `Knockdown`, `ArmorBreak`, `Thrown`, `Dropped`, nil for a plain blow. Knocked down is a stagger with a prone pose: 1.3 s, may be hit, cannot act.
A roll: 0.55 s, travel 7 studs, evades from 0.06 to 0.30 s; the curve is one pure function `Locomotion.roll(t)` used by client, guard and
server. Evading means: no weapon contact counts, if the body was evading in the attacker's view or in its own (as with a guard).
Being held is no action but `State.held = { by, limb, at }`: whoever hangs in a hand may still strike, and an action would have to end for that.
A stagger is divided by `kit.weight`; below 0.12 s there is none. A lost limb staggers everybody.

**Vitals** (`VoxelCore/Vitals.luau`, pure): stamina and meters of one fighter. `max 100, roll 30, regen 22/s after 0.7 s without use`; hooks for
guard and parry costs exist and are 0. `charge` = share of the meter per cubic stud destroyed by validated contacts on living, hostile
bodies; at 1 it stays until used. Server only; the owner's client gets a `vitals` message on change and extrapolates regeneration.

**Impact events.** `Listener.impact(e)` with
`{ kind, point: Vector3, direction: Vector3, power: 0..1, by: number?, on: number?, weapon: string?, swing: number? }`, sent to clients as `impact`.
`swing` is the attacker's action id, by which a client recognises its own blow.
Kinds: `Flesh, Heavy, Crush, Armor, ArmorBreak, Shield, Blocked, Parried, Clash, Wall, Sever, Evaded, Quake, Grab, Ultimate, Stuck` (a blade held by the flesh of a monster). At most one per
attack, body and kind. The client may show its own swing's contact before the server says so and must then not show it twice.

**Toughness and plates.** Palette entry: `{ r, g, b, material, toughness?, plate? }`, toughness 1..255 (100 = flesh). Blades do 130 per contact: flesh
goes at once, armour of 200 cracks and stops the blade, a second blow at the same place goes through. `plate` names an armour plate: all cells of that
paint name form one part of the plan of kind `Plate`; when less than its share remains, the whole rest falls off as one piece. Plates and shields
do not count as flesh for limbs and charge nothing.

**Depth and density: why a monster is not cut in two.** Two numbers of an anatomy, nil for everybody of a man's size, whom every blade goes through as
before. `clings`: a cut sticks after `DamageProfile.depth / clings` square studs of flesh in that body (voxels touched x one face), its swing ends there
like at armour, and the impact is told as `Stuck`. `dense`, by bone: each voxel there takes that many times its share of a blunt blow (the Colossus: trunk 3, core 10, legs 1). `depth` belongs to the weapon
(longsword 4, katana and gladius 3.6, twin blades 2.4, spear 3 to 4, cleaver 7); ultimates have none, nothing holds them. One number per weapon alone
would not do: among men a Chop touches up to 14 square studs and a cleaver 24, and the waist of a Ravager has 11.
`Anatomy.firm` multiplies `clings` by bone: the Ravager stands on his arms and is hit there most, so they hold a blade 2.5 times as firmly.
Clean blows at one place until an arm goes: longsword 3 to 5, hammer Swing 2 to 3 (4 from two of 8 places), katana 3 to 8 with 4 or 5 as the middle, but Kesa up to 14, and from 2 of 24 places the arm was still on after 14. Never one blow, but for a hammer Smash squarely on the shoulder.
The Stalker's trunk is `firm` 4.5: one Chop from the side split it, now it takes 3 to 6 at one place; three clean blows still take its head. On three limbs he goes on fighting.
Measured, blows in a row until dead: longsword Slash at a Ravager 4 to 9 (7 on average, it was 1 to 2), hammer Swing 1 to 6 (3).

**Anatomy.** `VoxelCore/Anatomy/<Name>.luau` describes a body: bone -> region, plan, limbs, feet, natural weapons, animator, body constants (radius,
eye height). Kit data names it with `anatomy = "..."`; without it the body is a `Biped`. Outside `Anatomy` and the animators nobody uses bone names.
Limb names of monsters: Ravager as bipeds; Stalker `FrontLeftLeg, FrontRightLeg, BackLeftLeg, BackRightLeg, Jaw`; Colossus as bipeds.

**Weapons** (ids, reach from the grip in studs, moves; the numbers are starting points):
| id | hands | reach | moves (Primary, Secondary, Heavy, extra) | bearer |
|---|---|---|---|---|
| Longsword, Katana, Hammer | 1, 1, 2 | as now | as now + `AirSlash`, `FlashDash`, `Titan` as ultimates | player, Champion |
| Gladius | 1 | 3.2 | Cut, Cleave, Stab | Gladiator |
| TwinBlades | 1, dual | 2.4 | LeftCut, RightCut, Cross, Dart (a lunging stab) | Assassin |
| Spear | 1 | 5 | Thrust, Sweep | Sentinel |
| Shield | natural, LeftArm | the shield | Bash | Sentinel |
| Cleaver | 2 | 5.5 | Execute (overhead), Reap (level), Cleave (diagonal) | Executioner |
| RavagerFists | natural | arm | Maul (sweep), Slam (quake), Seize (grab), Ram (charge) | Ravager |
| StalkerClaws | natural | leg, jaw | Claw, Bite, Pounce, Drop | Stalker |
| ColossusFists | natural | arm, foot | Sweep, Crush (quake), Stomp (quake), Strike | Colossus |

Clip names stay `<Weapon>_<Move>`; new sets start as `Library.LIKE` of the nearest existing one so that the game always loads.

**Protocol** is version 6 (impacts, vitals, pieces drawn by the client until the engine has them, rides along a server path with the look of the fighter, sides, who holds whom). `MOVES` is append only.

## The roster, and what each one asks of the player
| fighter | the question it asks | the answer |
|---|---|---|
| Gladiator | can you time a guard and use an opening? | the basics |
| Brute | can you wait? Iron on chest and shoulders stops a blade | bait the swing, take the arm at the elbow or the legs |
| Assassin | can you keep him in front of you? | guard, kick, punish the retreat |
| Sentinel | can you get past a shield? | roll to the flank, kick, or break the shield |
| Executioner | can you roll in instead of away? | his blade is slow and long: be inside it |
| Champion | can you vary what you do? He parries what he has seen too often and earns ultimates like you | mix lines, feint, use stamina better |
| Ravager | arms are his strength | take the arms; do not stand still in front of him |
| Stalker | four legs are his speed | take legs, roll under the pounce, watch the walls |
| Colossus | too tall to kill standing | break the shin plates, take the leg, it falls to its knees, break the chest plate, reach the core |

## Phases
| # | content | done when |
|---|---|---|
| 0 | audit, contracts, baseline | this document; baseline numbers in `ravage-progress.md` |
| 1 | hits that land when the blade leaves the body, impact events, toughness | time from contact to commit measured before and after; all old tests pass |
| 2 | roll, stamina, riposte after a parry, knockdown, thrusts, HUD | tests of part 21; played in Studio |
| 3 | AirSlash, FlashDash, Titan | same |
| 4 | personalities, adaptation, Gladiator, Assassin, Sentinel, Executioner, Champion, Brute reworked | every one fought in Studio |
| 5 | anatomies, Ravager, Stalker, Colossus | same |
| 6 | the arena, encounters, balance, multiplayer, performance | sessions with real clients |
| 7 | the loop: find the weakest thing in the game, fix it, measure, write it down, again | never by itself |

The requested list is the minimum. A better idea that serves skill, destruction, distinct enemies or fairness may be built without asking; it is tested
and written down like everything else. Asking the user first is for a change of direction, removing a major system, and anything irreversible.

## Who owns what
| role | files |
|---|---|
| lead and architect | contracts, `docs/`, reviews, merges, the open Studio |
| combat | `Arena, Character, Obstacles, CombatState, Weapons, Attack, ClashSweep, SwingPose, Vitals` |
| destruction | `World, VoxelGrid, VoxelView, Connectivity, Integrity, Impact, BladeSweep, Kit, Anatomy/*, Config, Bench` |
| models | `Assets/Blender/Characters, Weapons, Framework`, `Kits/*, WeaponModels/*, WeaponModel` |
| animation | `Assets/Blender/Animation`, `Anim/*`, guard tables between the markers in `Weapons`, `GuardClearance`, `tools/guardfit` |
| ai | `VoxelLab/AI/*` |
| systems | `VoxelNet/*, VoxelLab/Net/*, StarterPlayerScripts/*, CombatServer, Locomotion, Legs, UnitTest/Multiplayer, tools/` |

Tests belong to whoever owns the module; a new area gets a new file in `UnitTest/Cases`. Somebody else's file: ask its owner, or, if it is a line or
two, change it and say so in the commit.

## How we work
- Everybody has a git worktree in `.claude/worktrees/<role>` on branch `ra/<role>`. **Commit after every step that passes its tests**: a session can
  end at any moment, and what is not committed is lost. Nothing of value lives in a temporary folder.
- `git merge ravage-arena` before a report. The lead merges the other way. Nobody pushes to GitHub.
- `source <main repo>/backups/toolchain/env.sh`, then `tools/check.sh` (types, 0 findings) and `tools/test.sh <filter>`; run the narrowest test
  while working and `JOBS=3 tools/test.sh` once before a report. The computer is shared by everybody: 8 threads, 16 GB.
- Only the lead pushes to Studio and plays. Say what should be looked at there.
- Code: strict Luau, small modules, data over branches, comments that say why. English everywhere.
- Report: what changed, what was measured (numbers, and where), what does not work. Never call something finished that was not run.
