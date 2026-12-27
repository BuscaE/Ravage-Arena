# Module inventory

Folders under `src/` match the services of the place `combbat testing` (placeId 74696878649606). `*.server.luau` is a Script,
`*.client.luau` a LocalScript, everything else a ModuleScript. Files and Studio do not synchronise by themselves: a commit is
pushed on purpose and afterwards every module's length and Adler-32 are compared with its `Source` in Studio.
The first export (18 modules, all matching) is commit `6ca10cc`. How the parts work together: `docs/combat-architecture.md`.

## ReplicatedStorage.VoxelCore: rules and geometry, same code on server and client
| Module | Purpose |
|---|---|
| Config | sizes, sweep clock, limits |
| VoxelGrid | the canonical voxels: occupancy, durability, region, bone per cell |
| Connectivity | which cells hang together; weak bridges |
| Rig, Pose | bones; pose of any kit at any instant, hop and walk included |
| Humanoid, HumanoidBody, Mannequin | the humanoid kit: voxels, bones, postures; its body plan; a plain test body |
| Integrity | body status (arms, legs, head, torso) from voxels and connectivity |
| Weapons | weapon data: boxes, moves, arcs, cut profiles, guard lines |
| SwingPose | arm and weapon pose along an arc |
| Attack | one swing: phases and the blade's path in fixed sweep segments |
| BladeSweep | which voxels a moving box really touches |
| ClashSweep | weapon against weapon, guard and wall, from the real paths |
| CombatState | attack, feint, guard, stagger; what may start when; choice of the guard line |
| VoxelView | drawing: merged boxes welded to one root |

## ReplicatedStorage.VoxelNet
| Module | Purpose |
|---|---|
| Protocol | encoding of every message, both directions, and its validation |
| ClientWorld | the client's picture: bodies, interpolation, own swing predicted |
| Census, ProbeClient | diagnosis in test sessions; the bot that plays |
| Still | trails and sparks that stand still for a photograph (Studio only) |

## ServerStorage.VoxelLab
| Module | Purpose |
|---|---|
| World | structures, sweeps, the cut transaction, fragments and their clean-up |
| Character | a posed fighter: history for rewinding, weapon in hand |
| Arena | the fight: requests, step order, clashes, consequences, dropped weapons |
| Obstacles | walls between blade and target |
| Net.PlayerBinding | a player's capsule and its fighter |
| Net.RequestGuard, Net.MovementGuard | rate and sequence limits; speed and teleport limits |
| Net.Replicator | what each client is told, and when |
| Net.Probe | server side of the diagnosis |
| Bench | repeatable load measurements |

## Entry points
| Script | Purpose |
|---|---|
| ServerScriptService.CombatServer | runs the arena and the network layer |
| StarterPlayerScripts.CombatClient, CombatInput | drawing loop, camera; Input Action System bindings |
| ServerScriptService.VoxelLabServer, ArticulationLabServer | the two earlier laboratories |

## ServerStorage.UnitTest
RunUnitTest runs Cases A (logic), B (cuts), C (posed bodies), D (weapons, states), E (body status), F (network), G (whole
fights). Support holds shared checks. Multiplayer and MultiplayerChecks drive sessions with real clients.
