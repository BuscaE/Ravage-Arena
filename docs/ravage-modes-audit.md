# The second mission, demand by demand

Arenas, variations, traps, Endless, Free For All, Duel: what the user asked for on 2026-12-26 against what the code does on
2026-12-27: `443955e`, and what `ra/hazards` (`3ef281b`) and `ra/modes` have repaired since, which is said in the line. After the merge of `d4284e6` I have looked again only at the ways of opponents and at the coins. In the mission's order and in our own words; the mission itself is not in the repository.

**How to read it.** `met`: the code does it and a test tries exactly that, or somebody has looked at it in Studio. `partly`: what is
missing stands there. `missing`. `otherwise`: decided differently, with the place where that is written. A name like `U_Arenas` is a test
module; "progress" is `ravage-progress.md`, the lead's own looks and sessions. I have read the code, and what the tests named here really ask; I have
not been in Studio: what only "progress" says is marked so. Tests run in the local runner, which has no engine physics, no real light, no
real network and no real store.

## Part 1: the team
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| a real team of specialists, who agree on interfaces and do not write in the same file | met | one branch and worktree per role, owners of files in the plan, contracts in `Arenas/Schema`, `Modes/Course`, `Hazards/Trap`, `SessionModel` |
| architect; arenas; variations; modes; waves and opponents; traps; screens | met | lead; models; variation; modes; ai; hazards; systems |
| somebody for tests, misuse, several players, frame times | partly | nobody has this alone: the lead runs the sessions, every role tests itself. No review by somebody who has not built it (plan, step E; progress, phase 7: not started) |

## Part 2: look first, then plan
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| look through arena, spawns, opponents, damage, bodies, network, screens, saving, limits | met | `ravage-modes-plan.md`, section 1, measured at `c83b360` |
| plan before building; keep what works; explain large changes | met | same; the only thing thrown away is the fixed list of acts, with the reason |

## Part 3: four arenas
### All four
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| own architecture, ground plan, props, obstacles, entrances, light | met | `Arenas/{Colosseum,Underground,Nexus,Wasteland}`: ring of 100; hall 120 by 72 with galleries; octagon over a shaft; ten-sided basin. `ArenaLight` has a light and air for each. Pictures from Blender; in Studio by the lead (progress: "Arenas finished") |
| own dangers and mechanisms | met | 16 kinds in `Hazards/Kinds`; only `Spikes` is in two arenas |
| own chances to stand well | partly | by design (pillars, lanes, edges, height). That they play differently has not been compared by anybody |

### Underground
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| concrete, steel, machines, large doors, lamps, walkways, pipes, markings; no neon | met | kit `underground.py`: HallWall, HallDock, HallDoor, Gallery, PipeRun, Pump, Conveyor, Hoist, Container. How it looks: Studio list 1 |
| rooms with machines seen from inside | met | `HallWindow`, `HallFurnace`: outside of the walls |
| dark corridors | partly | only the rooms behind the entrances; nobody fights in a corridor |
| spikes out of the floor: warning, time, retract, rest, for everybody | met | `Kinds/Spikes`, times as data; U_Trap (life), U_Hazards "spikes: ..." with man, Brute, Stalker, Ravager, Colossus |
| machine that crushes | met | `Crusher`; U_Hazards "crusher" with man, Brute, Ravager, Colossus |
| press | partly | `Press`; nothing is left of man and Brute. It does **not run while a Colossus stands on it** (see Part 6) |
| doors that shut ways and can shut somebody in | met | `Bulkhead`; U_Hazards "bulkhead", "walls". Only in Container Yard |
| more of the same kind | met | `Steam`, which pushes |

### Nexus
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| metal, energy, glass, large platforms, believable and not all neon | met | kit `nexus.py`; Studio list 1 |
| screens that float in the air (holograms) | partly | `Console` has a lit screen; nothing hangs in the air |
| raised and hanging platforms, bridges, generators, middle mechanism, doors by themselves | met | Core, Twin Decks, The Grid; `Core`, `Generator`; the doors are entrances only, not in the fight |
| **moving platforms** | **missing** | no kind of it. Decided: not for now (plan, 8.6) |
| floor that is charged | met | `ElectricFloor`; U_Hazards "floor", and since `3ef281b` "floor, fire and crust: monsters are met as well" with Brute, Stalker, Ravager, Colossus |
| energy barrier, stops bodies and flying blows, never without warning | partly | `Barrier` is solid while it stands, and `Arena` stops a flying blow at everything solid; that a flying blow meets **this** barrier no test tries. Man and Brute are tested |
| beam that sweeps | met | `Sweep`; "sweep": man, Brute, Ravager, Colossus; a roll goes under it |
| more of the same kind | met | the edge: U_Falling, progress "Bodies fall over edges"; repaired further on `ra/hazards` |

### Colosseum
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| ancient: sand, stone, arches, stands, worn | met | kit `colosseum.py`, `ColosseumRing`; Studio, progress |
| spectators' stands | partly | stands are there, nobody sits in them |
| pillars, broken columns, walls, raised places, gates, ruins | met | FallenArena has a platform 5 high with ramp; Q_Arena "nobody is out of reach on a platform"; P_Place "way: opponents of every build" (Gladiator, Assassin, Ravager; no Colossus) |
| entrances from under the ground | missing | `Schema` knows `Hatch` and `Drop`; no arena has one |
| pits with spikes | met | `SpikePit`; "pit" (man, Brute, Stalker, Ravager), U_Falling "a pit that opens". Only in The Execution Grounds |
| rising spikes | met | as above |
| pillars that can be broken and fall on somebody | met | `FallingPillar`; three tests "pillar", credit for whoever broke it |
| stones that fall on marked ground | met | `FallingStone`; "stone" with five kinds |
| gates that part the ground | partly | `RingGate`; only in The Execution Grounds, and it does **not rise under a giant** |
| more of the same kind | missing | the five the mission names, no other |

### Wasteland
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| ruins, burnt ground, dead machines, rock, smoke | met | kit `wasteland.py`; `ArenaLight.smoke`; Studio list 1 |
| broken walls, tower, wrecks, rock, higher ground | met | the three layouts; shelf 4 high, crater 4 deep |
| broken bridges | missing | none |
| fire that comes and goes | met | `FireVent`; U_Hazards "fire", and with four monsters as above |
| ruins that drop stones | met | `Ruin`; "ruin"; at most three times |
| ground that gives way and can be recognised | met | `CrumblingGround`; U_Hazards "crust", and with four monsters as above; whether one recognises it: Studio list 2 |
| things that explode, with a warning | met | `Drum`: 1.6 s of hissing, sets off the next one, credit; "drum" with a Colossus beside it |
| pits and steep drops | partly | a slope and two heights; nobody can fall to death here (only in the Nexus) |
| more of the same kind | missing | none beyond those named |

## Part 4: variations
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| 4.1 identity apart from configuration | met | `Schema.Definition` and `Schema.Configuration`; `ArenaPlace.build` takes any |
| configuration: traps, kinds, places, entrances, layout | met | `Configure.pick` |
| ... rhythm of the traps | partly | a site can have its own times; they do not differ between two draws of the same set |
| ... places of obstacles | met | differ between layouts, and inside each of the thirteen since `ra/modes-sets`: 58 plots (`Schema.Plot`), most with three or four sets. From one time to the next at least one thing differs that hides somebody or closes a way (`Configure.differs`). Not yet seen in Studio |
| ... things that can be moved | missing | nothing in the game can be pushed. Decided: not for now (plan, 8.6) |
| ... things that break | met | barricades, pillars, drums, ruins, crust |
| ... events of the arena | partly | one per arena is planned (plan, section 6). The first, the old engine of the Wasteland, is on `ra/modes-events` and tested outside Studio only; three to go |
| 4.2 at least three layouts per arena, by hand, really different | met | 4, 3, 3, 3; U_Arenas "layouts: as they were drawn they are right". Really different to play: nobody has compared it |
| several sets of traps and groups of entrances per layout | met | 3 or 4 sets, 5 or 6 groups each |
| 4.3 more places than are used, a part of them each time, never all | met | a set names its sites and `least` to `most`; U_Arenas "hardly ever the plain one" (200 seeds per layout) |
| 4.4 several zones to come from: gates, side doors, machine doors, ruined ways, from above | met | `Gate`, `Door`, galleries 6 high, clefts |
| ... hidden or underground ways | missing | see Colosseum |
| chosen by configuration, number, wave, where players stand and look, safety | met | `Gates.pick`, `Fight.entrances`; Q_Encounter "gates: one in view and not far" |
| **chosen by size of who comes** | met since `32518a6`; it was **a fault** | 51 of 100 great opponents were called to a door of 6 by 9 for men (measured: 3951 of 7680 draws, 12 of 13 layouts) and walked through its frame: a Colossus is 13.5 wide and 17 high. No test saw it, because each looked only whether the arena *has* a large gate. Q_Encounter "scene: in every arena a great opponent stands behind a gate it fits through" fails without the repair |
| nobody appears in players, traps, walls, others | met | `Check` rules Entrance, Overlap; `Places.choose` keeps 6 studs; Q_Encounter "places" |
| 4.5 drawn from what fits, checked before it is used | met | `Check.faults`; one test per rule in U_Arenas |
| refuses: overlap, shut entrances, no way, ground nobody reaches, traps under starts, too much danger, no way out | met | rules Overlap, Entrance, Reach, Narrow, Refuge, Start, Danger, Safe, Escape |
| a seed that gives the same again | met | "configure: the same seed gives the same". But nobody was told the seed that was played; since `bab46b0` the output has a line for every arena (seed, wish, traps, entrances), and U_Venue draws the same again from it |
| 4.6 no repetition: layout, traps, entrances, rather what was used least | met | `Configure`, `Rotation`; measured over 25 runs of 40 waves: 200 arenas, 160 different configurations; of 100 returns to an arena none had the same layout, 37 the same entrances |
| ... beyond one server | missing | the memory belongs to the server and is 12 arenas long; whoever joins another server may meet the same again (1 in 13 at first) |
| 4.7 reusable pieces, no hundreds of parts, simple collision | met | 89 pieces; P_Pieces "few anchored parts"; at most about 1020 parts with all traps |
| ... reuse of what is built, streaming | partly | an arena is built anew for each change (within 4 ms a frame, 0.4 s). `StreamingEnabled` is a setting of the place that nobody has decided or measured |
| new configurations without touching the code | met | a layout is a data file; U_Arenas finds and tests it by itself |

## Part 5: things that stand about
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| a strong collection | met | barrels, containers, stone, columns, machines, chains, scaffold, wrecks, pipes. Crates: none |
| decorative, breakable, dangerous, mechanical | met | items; barricades and pillars; 16 kinds; gates, bulkhead, grille |
| **that can be moved** | **missing** | see 4.1 |
| knock somebody into spikes or onto the charged floor, drive them into danger | met | `Arena.culprit` (3 s); T_Harm "whoever threw a man into them"; opponents do it: S_Ground "the tactical ones ... shove" |
| pillars as cover, weak things to break | met | walls stop blades; "barricade" and "pillar" tests |
| ride a platform | missing | no moving platform |
| one path for damage, server only; death by a trap is a death like any | met | `Arena:harm` and `Arena:strike` into `World` and `Integrity`; T_Harm (12 tests) |

## Part 6: traps
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| one life: idle, warning, activation, active, deactivation, cooldown, idle | met | `Hazards/Trap`; U_Trap "every state in its order", "a long step leaves no state out" |
| properties: id, kind, damage, times, rest, condition, collision, breaking | met | `Trap.Kind`, `Schema.Trap`; a place overrides numbers |
| ... deadly at once | otherwise | no such switch: what is left of the body decides (plan, section 5). `deadly` says only how dangerous a kind is for the draw |
| ... whom it is for | missing | every trap is for everybody; no field for it. I would leave it so: section 6.1 wants the same |
| ... look and sound as properties | partly | one set per kind in `HazardView`, not per place. All sounds are recordings of the fight used again (clash, crush, snap, quake); no trap has its own |
| 6.1 players, men, monsters | met | see the kinds above |
| **monsters are not spared because they are large** | partly | decided on 2026-12-27 from this line: the Press falls on giants too, the RingGate is being settled; hazards builds it. Until then Press waits while a Colossus stands on it, RingGate from weight 3 on (Ravager, Colossus) |
| 6.2 seen and heard before, clear ground, steady times, nothing unseen | met | sign of danger, ticks that get faster; at least 1.0 s and never less than the way out (`Trap.wayOut`); U_Trap "not what is fair", "motion" (4 tests) |
| 6.3 server decides about state, hit, credit, breaking, rest | met | traps run in `Hazards` on the server; clients get attributes; no remote names a trap |
| 6.4 no loose physics, anchored, few fragments, cleaned away | met | nothing is moved by the server per frame; rubble is one solid; splinters go after 5 s; P_Place "fifty times, it leaves nothing" |
| ... reuse of fragments | partly | only the particles (`CombatEffects`) come from a pool |
| no second system for destruction | met | see Part 5 |

## Part 7: Endless
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| alone; together, one shared run; goes on while one stands, ends when nobody does | met | `Encounters`, `Session`; U_Session; Studio with two clients (progress: every mode on `443955e`, 61 of 61). **Never with three or four** real clients |
| 7.2 no return in the same wave; the state is kept | met | U_Session "one falls, is back with the next wave" |
| ... watch the others | met | `Spectate`; Q_Hud "who has no body watches the players who stand"; choose with next and previous |
| end: wave reached, kills, numbers, again | met | `MenuModel.results`; Q_Menu "a run that is lost ends with its results" |
| ... **what was earned** | **missing** | the shop pays coins for each wave (`Shop/Rewards`) and tells the client each time (`CounterModel`, `reward`), but no screen here shows it, neither after a wave nor in the results. On `ra/systems` there is an `Earned` that is to do so: not merged, not tried by me |
| lasting rewards | partly | records per difficulty and coins; neither has ever been written to a real store |
| 7.3 Easy, Normal, Hard, chosen before; all get harder | met | `Difficulty`; T_Waves "each is harder than the one before"; three choices in the menu |
| ... **harder without an end** | partly | everything stops. On Normal the purse and how many stand at once end at wave 18, the danger at 17, skill at 24, that of great ones at 27, and the share of masters, the last one, at 37; on Easy at 40, on Hard at 26. After that no wave is harder than the one before. The test calls it "everything stops" on purpose (plan, section 6: "each with a limit"), the mission wants limits for single numbers and growth all the same |
| Easy: weaker, smaller, slower, longer rest, milder company | met | `Difficulty.all.Easy`; T_Waves |
| ... monsters later | otherwise | the first great opponent comes with wave 5 in all three (progress, 2026-12-27, "Decided"); on Easy it is only less able |
| Normal: the measure | met | same table. Whether the balance is right: see Part 17 |
| Hard: stronger, larger, bolder, earlier, faster | met | same table |
| ... monsters earlier | otherwise | as on Easy |
| ... work together better | partly | two strike at once only on Hard and only from wave 15 on; on Easy and Normal it is one, for ever |
| no swollen health | met | no such number exists |
| 7.4 one place for every number | met | `Modes/Difficulty`, `Modes/Waves`. But the words for the menu stand twice (`Difficulty.about`, `SessionModel.DIFFICULTIES`) and differ; the first ones are shown nowhere |
| 7.5 more, other company | met | counted for one player on Normal: 1.6 come in each of the waves 1 to 5, 2.7 in 6 to 10, 3.4 in 11 to 15, 4 from 16 on; `Waves` buys them, T_Waves tries limits, unlocks and that no theme comes twice in a row |
| ... more able: guard, dodge, attack, use of weapons, round the side, wounds | met | `AI/Skill` scales them; `Tactics` counts arms and legs of the other; `flank` belongs to Assassin and Stalker only |
| ... **more dangerous weapons** | partly | each kind carries the same weapons in wave 1 and 50; masters (elite) use their ultimate |
| ... masters more often | met | `elite`, from wave 20, 13 and 3 on |
| ... Ravager, Stalker, Colossus one after another | partly | Colossus from 10 on; Ravager and Stalker are both allowed from 5 on, which one comes first is chance |
| ... more dangerous arena | met | `danger` rises with the wave; U_Venue "as dangerous as the wave allows" |
| 7.6 who comes when | otherwise | everything comes earlier than the mission suggests (Raider 2, Assassin 3, Brute 4, great ones 5, Sentinel 6, Executioner 8, Champion 11 on Normal). The mission calls its table a suggestion; decided with ai |
| from 21 on: more, mixed, two monsters, better together, stranger arenas | partly | mixed: yes; two great ones only when the purse is enough; the rest has stopped growing |
| 7.8 prepare, come, fight, count, won, reward, rest, next | met | `Encounters`; Q_Encounter |
| the lost do not hold up a wave | met | 25 s: another way in, 60 s: out; Q_Encounter "a wave cannot hang". But it did happen in a real layout, see "Does everybody who comes find the player" |
| no use in running away, time to prepare, no overlap, lost connections | met | Q_Encounter "nobody gets rid of a wave by running away"; U_Session "the connection is lost, in every stage" |
| 7.9 another arena after so many waves, run goes on | met | every 5 (`rotate`, per difficulty); Q_Tour: from each arena into each other, 12 legs with the real server script; Studio: Colosseum to Nexus (progress) |
| ... **order can be set** | partly | how often: yes. The order comes from the history and chance (`Rotation.next`), no list can be given |
| ... special events later on | missing | "consider"; nothing |

## Part 8: Free For All
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| everybody against everybody, traps on, kills or time or last one standing | met | `FreeForAll`, three formats as data; U_Versus (6 tests); Studio with **two** clients (progress); three in the local runner with the real server script (Q_Server); four to eight only on paper |
| own weapons | partly | all have the same three; nobody chooses |
| from lobby to results and again | met | `Session`; U_Session "friends gather", "again" |
| arena chosen or voted, the draw stays unknown | met | U_Session "a vote"; the menu shows the arena, never the layout |
| server counts, nobody claims a kill, no blow that is not allowed | met | `Tally`; `RequestGuard`; Q_Server "what clients ask over the remote is done or refused" |
| safe for a moment, never into danger, far from others | met | 1.5 s unless they strike; `Scene.start` asks `Hazards:danger`; U_Versus "spread" |

## Part 9: Duel
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| two, no opponents, same fight | met | `Duel`; 10 of 13 layouts have mirrored places |
| weapons by rules | partly | the same three for both; no choice |
| traps on or off | met | off unless wanted, and then at most 0.4; U_Venue "a duel is played where neither has the better end" |
| best of three and of five | met | U_Versus tries both. Studio: only three |
| round: enter, safe, count, fight, won, back, next, winner | met | Q_Server "a duel"; Studio with two clients |
| lost connection, both fall, leave, nonsense, called off | met | U_Versus "both fall in one step", "whoever leaves"; Q_Server |
| skill, not chance | partly | by rule yes. How long a round lasts and what decides it between people: nobody has played one. Between two stand-ins of equal skill 53 % of the rounds end with the first blow that lands, after 2 to 3 s, and Katana beats Hammer 91 to 9 (progress); combat is working on it |

## Part 10: choosing
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| three modes, clear | met | `CombatMenu`; Q_Menu, Q_Screens; Studio by mouse and on a phone's size (progress) |
| Endless: alone or together, difficulty with words, how many, start | met | `MenuModel` cards |
| Free For All: kind, how many, arena by vote, start | met | same |
| Duel: three or five, arena | met | by vote of the two |
| ... **matchmaking or invitation** | partly | an invitation to a duel inside the server: the server's side is there (`275cc5f`), the menu for it is being built by systems. Matchmaking is decided for later (plan, section 8.1: needs a published game) |
| no default menus, one look | met | `Look` |
| pictures or 3D views of the arenas | partly | a drawn ground plan of a few shapes per arena; no picture |
| animation, any screen, what is chosen is clear | met | Q_Screens "on a phone every line can be read", "on tablets and monitors" |

## Part 11: screens in a run
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| wave, difficulty, how many left, who stands, teammates, arena, won, countdown | met | Q_Hud "the line at the top", "a run in words", "the list" |
| change of arena: name and transition | met | `CombatCurtain`; 2.5 s; Studio (progress) |
| end: wave, felled, monsters, own part, time, best | met | Q_Hud "the results" asks for the table; that the best wave stands there is in the code (`MenuModel.results`), no test asks for it |
| ... what was earned | missing | as in Part 7 |

## Part 12: coming in and finding the way
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| not the same check for everybody; size, room, obstacles, way, players, traps | partly | `Check` knows the largest body that is expected; which gate it then takes was not looked at until `32518a6` (see 4.4) |
| room for the way in | met | rooms behind every entrance; P_Doors, P_Place "clear for the Colossus" (main gates of the Colosseum) |
| giants never in walls | met since `32518a6` | the same fault. In walls inside of the arena: `Grid`, see the measurement |
| nobody stuck; round things, narrow, giants, heights, traps, what breaks | met since `4de0cc5`; it was **a fault**, four of them | `Grid`, `Guide`, `Route`; U_Arenas "grid" (5 tests) and "route", P_Place "way" (4 tests), S_Ground. Q_Arena "nobody gets stuck" looks at The Old Ring only. In all layouts, measured for this file: two of 13 had places where somebody stopped for good and two a gate where they lost 7 s, see "Does everybody who comes find the player" |
| no way: another entrance, or not this configuration | met | `Encounters` brings them in elsewhere; `Check` refuses |

## Part 13: Blender
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| kits, sources kept, names, scale, pivots, simple collision, breakable parts apart | met | `assets/Blender/Arena`: 89 sources, `kits/` with one file per arena, README; P_Pieces, P_Sign, P_Doors |
| looked at in Studio: size, direction, collision, material, look | partly | arenas and doors (progress); not piece by piece, and no numbers for the cost of one arena |

## Part 14: architecture
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| all of it as data in one place each | met | `Arenas/*`, `Layouts/*`, `Kinds/*`, `Difficulty`, `Waves`, `SessionModel.MODES`, `Rotation.EVERY` |
| no giant scripts, no second system | met | the largest of the modes are `Session` and `Scene`; every name of the mission's list exists under another one, except matchmaking |
| server decides, clients draw and ask, every ask is checked | met | `SessionModel.can` on both sides; `Host.asked` at most 4 a second; U_Model "only the shape of an ask counts" |

## Part 15: speed
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| thought of from the start | met | budget for building; the dear traps are measured in U_Hazards ("price", "cost") |
| measured with many players, opponents, giants, traps, breaking things | **missing** | the only numbers: two clients on a busy computer (p50 17, p95 23, p99 108, longest 402 ms, not explained), 1.3 ms of server scripts in wave 8 alone, ten fields of spikes 2.6 ms. Never four players with six opponents, never eight in a Free For All, never on a quiet computer, no memory and no traffic over a long run |
| reuse, few remotes, no building all the time | met | see 4.7 and Part 6; six remotes |

## Part 16: phases
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| 0 to 10 | as above | phase 1 "load and unload again and again": P_Place, fifty times. Phase 3 "that they really play differently": **missing**. Phase 4 "every trap with different bodies": all but Barrier with a giant (Part 6). Phase 7 "again and again": Q_Tour |
| 11 all together | partly | runs of the whole suite and sessions with two clients; the long run and the review are open |

## Part 17: tests
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| arenas: load, differ, no overlap, ways | met | U_Arenas, Q_Tour; "visibly different": Studio list 1 |
| traps: activation, warning, rest, server only, players, men and monsters | partly | U_Trap, U_Hazards, Q_Tour (somebody stands in every trap of the next arena). In Studio only the 12 tests on the server have run: **progress names no trap that somebody has seen at work in a fight**, and says of the Nexus, the Wasteland and the Underground that nobody has looked |
| Endless alone and together, shared, won, difficulty, rotation, death, end | met | above. Hard has never been played in Studio, Easy only its first opponent and one Stalker |
| ... rewards right | partly | V_Rewards and V_Shop on paper; progress: "a paid wave has not been seen yet" |
| Free For All | partly | two players instead of several |
| Duel | partly | best of five not in Studio |
| speed | missing | Part 15 |
| **balance** | missing | not named as a test, but everything hangs on it: no person has played a run to its end and said so; bots fell in wave 2 or 3 before the new difficulty, and nobody has written down where they fall now |

## Parts 18 and 19: beyond the mission, and when it is done
| demand | verdict | what shows it, or what is missing |
|---|---|---|
| no campaign, nothing for money that makes stronger, no loss of what works | met | the shop sells looks (`ravage-shop-plan.md`) |
| own ideas | met | "ready" between waves, shoves that count, opponents who use traps, drums that set off each other |
| 1 to 5 arenas, configurations, traps, entrances, obstacles vary | met | with the gap that obstacles vary inside Pump Hall only, so far |
| 6, 7 traps and monsters | partly | Press and RingGate, being built |
| 8 to 10 alone, together, three difficulties | partly | works; three or four together and Hard are unseen |
| 11 always harder | partly | stops at wave 40 (Easy), 37 (Normal), 26 (Hard) |
| 12, 13 company changes, monsters belong to it | met | 7.5; that the same kinds then come for ever is part of 11 |
| 14 rotation | met | 7.9 |
| 15, 16 Free For All, Duel | met | with two real clients, which a script led; no person has played either |
| 17, 18 results, screens | partly | what was earned is not shown |
| 19 nothing else broken | met | whole suite at `443955e`: 1146 of 1151, reasons in progress; since then only single tests on `ra/modes` |
| 20 fast enough | not known | nobody has measured it |
| final report | missing | the lead's; this file is what it can stand on |

## Does everybody who comes find the player
Measured for this file with `tools/reach.luau`: the real server script in the local runner, one player on Normal, ten waves in each layout as it is
drawn for a run, the player somewhere else in every wave; whoever comes near is felled, and whoever has not come 22 s after they were first seen
is written down. One seed for each layout: it finds places, it does not prove that there are no others.

| layout | came | slowest | never |
|---|---|---|---|
| The Old Ring | 20 of 20 | 13.0 s | |
| The Broken Colosseum | 20 of 20 | 12.7 s | |
| The Execution Grounds | 20 of 20 | 14.0 s | |
| The Fallen Arena | 20 of 20 | 15.5 s | |
| **Assembly Line** | 19 of 20 | 18.0 s | a Colossus on the East Gallery, 13 studs before the player |
| Pump Hall | 20 of 20 | 16.2 s | |
| Container Yard | 19 of 20 | 19.7 s | the twentieth fell on its way; to what, I have not looked |
| The Core | 20 of 20 | 18.9 s | |
| **Twin Decks** | 17 of 20 | 11.7 s | an Assassin, a Gladiator and a Colossus, each at the corner of a bridge or an edge |
| The Grid | 20 of 20 | 18.6 s | |
| The Crater | 20 of 20 | 14.7 s | |
| The Slagworks | 20 of 20 | 12.0 s | |
| The Fallen Tower | 20 of 20 | 12.4 s | |

Why in Twin Decks: the way leads past the corner of a drop, and `Legs` let nobody take a step that ends over the edge, not even along it. So they
stood there until they were brought in elsewhere (25 s) or taken out (60 s), and a wave in which somebody is taken out does not count for the
best one. The player has done nothing wrong and is told nothing. Repaired by hazards on `ra/hazards` (`a2a5e92`: along an edge as along a wall);
with it, measured on both branches merged: 20 of 20, the slowest in 14.2 s.

Why in Assembly Line: the Colossus on the gallery was the same edge, and with the slide it goes on. Then a Ravager stopped in the gap between
the belts, at a post of the press that stands there: the map (`Grid`) did not know the posts and frames of the dangers, which are solid for the
legs, and sent wide bodies into them. Since `8bb86f5` it takes them from the same data (U_Arenas "grid: knows what always stands of every
danger" goes over every kind), and what is shut at the moment, a bulkhead, a barrier, a grille, a press that is down, is no way any more for
whoever has another one ("grid: what is shut is no way"). No layout had to be changed: all 13, drawn 360 times each for bodies of 3, 2.4 and 1.1
studs, pass `Check` as before, none as the plain one.

Then once more, and in every wave a Brute and a Ravager, a Colossus or a Stalker by turns. That found two more:

- Twin Decks: a Colossus stood against the narrow end of a glass screen for good. `Route` feels the ground ahead with three rays, and between the
  middle and the elbow of so wide a body 1.4 studs of glass fit. Now they are at most 1.1 apart, and it looks no farther than to the next place
  the map names (U_Arenas "route: a giant sees what fits between its middle and its elbows").
- The landings of the Nexus: whoever comes in goes straight on for 9 studs, a great one for 15, the landing ends after 10, and they stood at the
  brink for 7 s before they turned to a bridge. In Twin Decks, whose bridges are at the sides, everybody who came through the middle of the south
  gate; in The Grid somebody who came in beside its bridge (seen once). Nobody was lost by it, but it looks foolish. Now they go on at once
  (P_Place "way: whoever comes in on a landing goes on at its brink").

With all four repairs:

| layout | came with the first two repairs (edges, frames) | with all four | slowest | Brute | Ravager | Colossus | Stalker |
|---|---|---|---|---|---|---|---|
| The Old Ring | 20 of 20 | 20 of 20 | 14.5 s | 14.5 | 10.5 | 9.5 | 7.0 |
| The Broken Colosseum | 20 of 20 | 20 of 20 | 15.9 s | 9.1 | 15.9 | 6.7 | 8.3 |
| The Execution Grounds | 20 of 20 | 20 of 20 | 12.6 s | 11.1 | 12.6 | 11.5 | 6.7 |
| The Fallen Arena | 20 of 20 | 20 of 20 | 13.9 s | 13.2 | 9.8 | 13.9 | 7.0 |
| Assembly Line | 20 of 20 | 20 of 20 | 16.1 s | 16.1 | 9.1 | 14.6 | 11.8 |
| Pump Hall | 20 of 20 | 20 of 20 | 18.3 s | 18.3 | 10.1 | 17.6 | 8.4 |
| Container Yard | 20 of 20 | 20 of 20 | 14.3 s | 14.3 | 8.4 | 11.5 | 9.1 |
| The Core | 19 of 20 | 20 of 20 | 19.9 s | 19.9 | 15.0 | 11.4 | 11.2 |
| Twin Decks | 18 of 20 | 20 of 20 | 16.9 s | 13.9 | 16.9 | 12.3 | 10.9 |
| The Grid | 19 of 20 | 20 of 20 | 17.9 s | 17.9 | 15.9 | 11.0 | 8.8 |
| The Crater | 20 of 20 | 20 of 20 | 15.6 s | 15.6 | 15.2 | 10.5 | 8.2 |
| The Slagworks | 20 of 20 | 20 of 20 | 16.8 s | 12.3 | 16.8 | 12.2 | 8.7 |
| The Fallen Tower | 20 of 20 | 20 of 20 | 14.0 s | 12.4 | 14.0 | 12.2 | 8.2 |

All together 260 of 260. The columns by kind say how long the slowest of that kind took. Of the four missing before, only the Colossus in Twin Decks
stood still for good; a Ravager there and a Brute each in The Core and The Grid were still walking when the 22 s were over.

The company of the first table again, in the three layouts where somebody was missing: 20 of 20 in each, the slowest after 17.4 s (Assembly Line),
14.2 s (Twin Decks) and 12.6 s (Container Yard).

Two layouts with another draw, great opponents again: Twin Decks 20 of 20 (11.2 s), The Grid 20 of 20 (11.1 s).

With the high presses of `ra/hazards` (`5fde394`, merged for the trial only), which are as solid and stand in the same places: Assembly Line 20 of 20
(16.1 s), Container Yard 20 of 20 (14.3 s).

What this does not show: one seed for each of the other layouts, one player, on Normal; nobody who fights back, no crowd, nothing that breaks on purpose.

## What only Studio can show
Shortest way each. `Layout` and `Auto` are attributes of the workspace, see the head of `CombatServer`.

1. **Each arena once at eye level, 1 minute each**: does it look like the place it is meant to be, and do its layouts differ at a glance? The attribute
   `Layout` takes the name of any of the 13 since `32518a6` (a wrong name says which there are).
2. **Every trap once in play** (16 kinds, about 10 minutes): Execution Grounds (pit, grille), Fallen Arena (stone, pillar), Container Yard (bulkhead, press,
   spikes), Pump Hall (steam, crusher), The Core (floor, barrier, beam), The Slagworks (drum, fire), The Fallen Tower (ruin, crust). Seen, heard, understood?
3. **A Colossus at the gate**: `Layout` "BrokenColosseum", Endless in Broken Colosseum to wave 10. It must come through the large gate.
4. **Three or four clients in one run**, one falls, one leaves, change of arena: `tools/multiplayer.py` with more clients.
5. **Frame times on a quiet computer**: wave 15 on Hard with a great opponent; four clients; note p50, p95, p99 on server and client.
6. **Hard, first five waves**, by a person. And one run on Normal to its end: in which wave, and by what?
7. **Best of five**, once to the end; **a paid wave** (won by real blows, the counter afterwards).

## In which order to close it
Small and certain first, then what the player meets most often, then the large ones. "Asks" means: a decision before anybody builds.

| # | what | who | size |
|---|---|---|---|
| 1 | nobody stops at an edge, at the frame of a trap, at the end of a thin wall, on a landing | hazards (`a2a5e92`), modes (`4de0cc5`) | done |
| 2 | giants through gates that fit | modes (`32518a6`) | done, to be looked at: list above, 3 |
| 3 | `Layout` for all 13 layouts, so that each can be looked at alone | modes (`32518a6`) | done |
| 4 | words of the difficulties only once | ai (`Difficulty.about` and `title` go: nobody reads them) | minutes |
| 5 | Press falls on giants, RingGate settled; barrier against a flying blow | hazards, being built | small |
| 6 | what was earned, after a wave and in the results | systems (`Earned` on `ra/systems`), being built | small |
| 7 | an end to the end of growth: after the limits something still rises slowly (masters, two great ones, the second striker on Normal, times of traps) | ai, asks lead | small |
| 8 | invitation to a duel inside the server | modes (`275cc5f`): done; systems: menu, being built | small |
| 9 | numbers: quiet computer, four clients, eight in a Free For All, one hour | lead; destruction explains the long frames | medium |
| 10 | bots through whole runs on all three difficulties: where do they fall, and by what | ai | medium |
| 11 | obstacles that change inside a layout, drawn and checked like traps (`Schema.Plot`) | modes (`ra/modes-sets`): all thirteen | done, to be looked at |
| 12 | review by somebody who has built none of it | lead | medium |
| 13 | events of the arena from wave 10 on (for example: all traps awake at once, the light goes, a door stays open) | modes with hazards: the old engine being built, then Overload, The stands open, The lamps fail, each shown to the lead first | medium |
| 14 | something that can be pushed | decided: not for now (plan, 8.6) | none |
| 15 | hatch in the sand or the hall's floor as an entrance | variation, models | medium |
| 16 | moving platform | decided: not for now (plan, 8.6) | none |
| 17 | pictures of the arenas for the menu; own sounds for traps | models, systems; pictures and sounds have to be uploaded, which is the user's to allow | medium |
| 18 | matchmaking between servers | after the game is published; needs the user | large |

I would leave out: whom a trap is for (6.1 wants everybody), holograms, broken bridges, a memory of configurations beyond the server.
