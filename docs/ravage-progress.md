# Ravage Arena: progress

Plan and contracts: `ravage-plan.md`. Newest entry first. Only what was run is written here, with where it ran.

## The owner's commands for coins (2026-12-27, `ra/integration`)
`/givecoins`, `/givepremium`, `/setcoins`, `/setpremium` with an amount, and `/checkcurrency`, in the chat (`Shop/Developer`). Only UserIds in `Developer.ALLOWED`, in Studio too; the test clients of a local server have other ids and may not.
| what | where | result |
|---|---|---|
| all V modules, types | local | green, 0 findings; also buying in both currencies, a store that fails, somebody else's commands |
| the commands, sent and typed; IronVanguard and Daybreak bought with the coins | Studio, solo | done, answered in the chat, logged; the open shop shows it at once |
| the same account with another id in `ALLOWED`, and made-up asks to both remotes | Studio, solo | no answer, no coin. Two real clients: not tried |
| saving | local stand-in for the store only | Studio has no access to data stores here |

## Paused at the user's wish (2026-12-27, `ra/integration`; accepted is still `8e733db`, where `ravage-arena` stands)
| what | where | result |
|---|---|---|
| whole suite 20 on `a0afbc8` | local | **stopped before its end**: 13 of 94 modules through, 143 of 144; red: cost of ten spike fields (measures time on a busy computer). Everything merged since `8e733db` has had its own modules, not the whole suite |
| heavy key twice (`11ed870`) | Studio, solo | Longsword: four Chops, no Slash, the second one 294 voxels; Katana: two Crosscuts |
| first light cut on a player's body (`726e402`) | Studio, solo, once | Slash stops in the trunk, 48 voxels, alive; the second takes the head |
| the same, 120 chains, and 36 thrusts of each kind | local, by combat | nobody dead before he could answer; Dart 0 instead of 20 of 36, Stab 0 instead of 2 |
| leaps with two clients, our own tests below normal priority | Studio, two clients | all passed, no hang; longest server frame 47 ms (before 681), at most 36 ms of it ours. **Code and load changed together: the share of each is not known; the 8 ms aimed at are not reached** |
| an empty game while the agents test | Studio, solo, 40 s each | frames over 100 ms: 29 at equal priority, 0 with the tests below normal (`backups/toolchain/lune/lune-behind.exe`) |
| Old Ring, twice (`b23d3b4`) | Studio, solo | set up differently each time |
| PhantomEdge, Worldbreaker | Studio, solo | on sale; the growing hammer draws no trail; plates open in the giant Smash |
| BrimstoneTyrant, new front (`a44fc3a`) | Studio, solo, Assembly Line | glow breathes in 4 s, a severed arm is dark at once. Not seen: straight from the front, on the stage. Not on sale |

Ready or nearly, not merged:
- `ra/animation-swords` `e334646`: sword guards, whole suite 1190 of 1193. Open: S_Groups "take turns that can be read" red once (0.35 s instead of 0.55): chance or the new guard?
- `ra/combat` `f275d5e`: the Hammer's blow goes to its end without the other arm. 42 and 43 % against the swords at average skill, 30 of 30 rolls save. Open: good and poor skill (bounds 35 to 55 %), ai's Brute, modules.
- `ra/modes-sets` `850ae0b`: obstacles that vary in all thirteen layouts, lids in The Grid. Open: Q_Tour, Q_Arena, a look in Studio. `ra/modes-events`: the old engine without its line, sound and place.
- `ra/systems` `50d39f0`: menu for the invitation to a duel, hangs repaired in steps 1 to 3, results over an open menu. `ra/ai` `77aef8d`: no silence over 6 s, the Sentinel's parry.
- `ra/hazards` `1b675ca`: bulkhead in two leaves (WIP, 9 files not committed in its worktree). `ra/skins`: SiegeEngine (4 files not committed). `ra/destruction-wounds`: 2 files not committed.

First steps when it goes on: finish suite 20 on the newest commit; then merge in the order above, one at a time.

## Heavy blows, open gates, two Epic weapons (2026-12-27, accepted: `8e733db`; merged since: `a369ceb`, `1b8ed36`, `b6b8677`, `f837690`, `6c28492`)
| what | where | result |
|---|---|---|
| whole suite 19 on `8e733db` | local | 1236 of 1238; red: guard pose (animation), Q_Fall "the kill goes to whoever pushed" (repaired by systems, merged in `6c28492`). **Accepted, `ravage-arena` stands here** |
| the light-cut rule, 216 duels at average skill (destruction's `045a791`, not merged) | local, by combat | over with the first blow 5 % (before 52); Longsword against Katana 51 %; Hammer 28 % against Katana, 24 % against Longsword; median round 4.8 s. **The Hammer is still too weak** |
| 120 chains of light cuts at neck, belly, legs against somebody who stands, guards or rolls | the same | nobody dead before he could answer |
| the Longsword's Chop on a Gladiator's helmet (`a369ceb`) | Studio, solo, 8 series, written down by the probe (`blows`) | first 5 to 29 voxels and 78 to 102 cracked; second 301 from 2.6 studs, 67 to 93 from 2.9 to 3.4 |
| the heavy key pressed during a heavy blow | Studio, seen in that record | **gave a quick cut.** Repaired by combat (`ff12864`), not merged yet |
| a Raider before the open bulkhead (`1b8ed36`) | Studio, solo, the same place as before | through it, first blow after 5 s instead of more than 17; a Gladiator in the doorway was crushed when it shut |
| everybody finds the player | local, by modes | 270 of 270 in 13 layouts; 24 silences over 6 s, the longest 17.5 s, 16 of them Gladiators (ai) |
| thrusts against a player who has just begun a Slash, 36 each | local, by combat | dead at once: Assassin's Dart 20, Gladiator's Stab 2, Sentinel's Thrust 1. Dart and Stab become light cuts |
| Stalker, first meeting, average hand, 30 bouts a cell | local, by ai | survived 70, 57, 67 % (aims 80, 65, 50; +-17): skill hardly matters to it yet |
| PhantomEdge, Worldbreaker (`f837690`) | Studio, solo: Colosseum, Underground, Wasteland | shapes accepted. Pale Neon burns out to white in Roblox: green 0,170,80 and violet 100,30,200 now. Not on sale before their effects |
| tasks and marks over midnight (`b6b8677`) | local, by shop | two faults closed (up to 200 coins lost, yesterday's tasks shown); never run against a real store |
| the shop's stage at the first opening (`6c28492`) | Studio, solo | lit 0.7 s after the click |
| results pages with made-up numbers | Studio, solo | readable; an open menu lies over them (systems) |
| what a player sees while the server hangs | local, by systems, line of 60 ms | up to 0.4 s: a blow lands up to 0.22 s after it was seen; 0.9 s: thrown back on the own way, blow 0.72 s late. To be repaired in four steps |
| obstacles that vary inside a layout (`ra/modes-sets`, not merged) | local; seen as plans | 60 draws each: Pump Hall 59 different, Old Ring 58, Twin Decks 57, none with a fault |

Decided: a light cut that takes a leg ends there. Heavy stays heavy: the heavy key never becomes a quick blow. A Hammer's blow may go to its end when an arm is lost, if a roll in time still saves (at least 80 %) and the Hammer stays under 55 % against either sword. In every draw of a layout one big thing differs that is seen from the starting place. Four events, one for each theme, in this order: the old engine fires, overload, the stands open, the lamps fail.

## Fair duels in sight, the shop stands, all Basic skins (2026-12-27, accepted: `65860da`; merged since: `8e733db`, whole suite 19 running)
| what | where | result |
|---|---|---|
| whole suite 18 on `65860da` | local | 1184 of 1186; red: guard pose (animation), S_Minds (repaired by ai's `c37077d`, merged). **Accepted** |
| run, shop, duel, edge on `28edf2b`, slow line | Studio, two clients | 90 of 90. **A won Endless wave was paid for the first time with real clients: 8 coins** |
| the same on `fca9708` | the same | did not begin: no body in the hall after 90 s on a busy computer; 240 s are given now |
| first light cut stops halfway in neck, belly, last leg of a player (WIP of destruction and combat, not merged) | local | rounds over with the first blow 52 % (1473 rounds) to 4 % (51), median 2.6 to 5.6 s; Hammer 3 of 12 against either sword. Too few to call the pairs balanced |
| split head (`7be1c77`) | local by combat and ai; Studio, solo, once | first Chop kills the player in 0 of 12 cells instead of 4; 31 falls in 101 fights before and after. Seen: a cleft and he stands, the second Chop goes to the waist |
| great opponents, average hand, 30 fights a cell (`c37077d`) | local, by ai | Ravager survived 67, 73, 40 % (aims 80, 65, 50; +-17); half of the runs end by wave 8, 5, 3 |
| everybody finds the player, a Brute and a great one in every wave (`0db8175`) | local, by modes | 260 of 260 in 13 layouts, slowest 19.9 s. Its check of all layouts did not test the traps' frames (own correction); measured again on 312 draws: no fault |
| Container Yard (`4f6badc`) | Studio, solo | the bulkhead warns, shuts, clears before the lens, opponents go round it. **Open: a Raider stood 17 s before the open one, 11 studs from the player** (modes) |
| the till against somebody who wants coins for nothing (`ba71795`) | local, by shop | three faults found and closed (100 coins could become 200; one broken account stopped the shop; a silent store held the buyer for ever); 21 deliberate breaks noticed |
| shop page (`89783e4`) | Studio, solo | colours true, note under the feet, sword clear of the panel. Open: the lamps of the stage come more than 5 s late at the first opening (systems) |
| Daybreak's second effect | Studio, trail held still | nearly white, gold, amber: told at a glance; on sale |
| NexusWarden, ForgedSteel, CrimsonEdge, Ironbreaker in the hand; WornWarrior in a guard; CrimsonEdge and Ironbreaker on the stage | Studio, solo | accepted. Traditional and Stonecrusher so far only in renders |
| Underground: lamps 2.6 to 1.2, furnace 1.6 to 0.9 | Studio, solo (lamps seen, furnace not yet) | white armour keeps its shape |

Decided: "light" belongs to the cut, whoever strikes it; shares against opponents come back through how they fight, not through bodies. Coins stay at 11 to 14 a minute. Things to push and moving platforms: not now. Next for the arenas: obstacles that vary inside a layout, then an invitation to a duel, then one small event for each theme.

Red and known: Q_Fall "the kill goes to whoever pushed" (the coin notice takes the kill's line: systems).

## Leaps on every screen, the shop's counter, every layout can come first (2026-12-27, accepted: `443955e`; merged since: `9948b6d`, `3ef281b`, `a0725d8`)
| what | where | result |
|---|---|---|
| whole suite on `cbc2046` | local | 1048 of 1053; red: guard pose (I_Weapons), S_Minds "the same Raider"; Q_Encounter "at the breath" and P_Landing "Kick" (both faults of the test, repaired); cost of ten spike fields (busy computer) |
| Drop, Pounce, Ram, dash through a barricade, 24 in all (new session phase `leaps`), good and slow line | Studio, two clients | the same way and end on the server and both screens, no capsule put back; 69 of 71 checks each. Red: Studio's data store message (twice), standing pose 0.279 studs against 0.25 (good line), place after a push by Drop up to 0.66 studs apart (slow line) |
| the dash through a barricade before the repair | local, by destruction | stopped at it on the own screen: 1.4 to 2.2 of 9 studs lost at 60 ms, put back 5 to 10 times at 150 ms |
| Colossus 7 studs behind, standing and in a Sweep; a Ravager's corpse at the feet | Studio, solo | player and way ahead visible |
| iPhone 7: announcement, READY after a won wave | Studio's device simulator | nothing covers the body, READY on the Feint button |
| walking over the edge in The Core with the camera that leans out | Studio, solo, once | in sight for 1.2 s, 45 studs down, at most 36 studs/s |
| 60 simulated servers: which layout comes first | local, by modes | 7 of 13 never (arena and layout from one number); since `8513db1` all 13 |
| whole suite on `443955e` | local | 1146 of 1151; red: guard pose, S_Minds; three in Q_Arena through a fault of the runner (`443955e` asked a destroyed part for its tag), repaired in `4a701fa`, all three pass on `fb6d80b`. **Accepted** |
| leaps again on `fb6d80b`, good and slow line | Studio, two clients | 73 passed and 0 failed each; 8 and 6 not tested (somebody still slid at the end of the film) |
| longest server frame in each leap, and Arena.step in it | the same | 167 to 681 ms, of it 2 to 487 ms in Arena.step. The computer had no core free, but the step in which a barricade breaks is too dear: with destruction |
| Gaoler, Nexus Warden (`9948b6d`) | Studio, solo | Gaoler accepted; the Warden's head is made anew (its frame reads as a bucket's handle) |
| a kick over the edge, one run and a free-for-all on `3ef281b` | Studio, two clients | 57 passed, 0 failed. Dead after 1.34 s, back after 4.0 s, 1 kill, 0 limbs, told once to each; both see the fall without a jump upwards, both cameras stay up |
| server frames in the fights of that session | the same | p50 17, p95 20, p99 163, longest 947 ms, on a busy computer: the long steps are still open |
| coins and a purchase on `a0725d8` | Studio, two clients | 77 passed, 1 failed. Bought for 900 once, refused at a wrong price, with too few coins and a second time; seen by the other client. Duel and free-for-all paid as due. Failed: the two did not win wave 2 in 91 s, so **a paid Endless wave has still not been seen with real clients** |
| shop page (`675570a`, `ra/systems`, not merged) | Studio, solo and iPhone 7 | all five tabs stand and fit; orange light swallows the colours of the skins, dark at the first opening, note lies across the head: being repaired |
| Daybreak's effect | Studio, trail held still beside the plain one | too close to the plain one (ivory against bluish white): being made stronger, not on sale |
| rounds between two stand-ins of equal skill, 875 so far (`ec003ea`, today's guards) | local | 53 % end with the first blow that lands; Katana beats Hammer 91 %, Longsword beats Hammer 89 %, Katana beats Longsword 54 %; median round 2.2 to 3.1 s |
| a Chop of the Longsword on a player's body that stands still | Studio, solo, once | split from the skull down, dead |
| every mode with two real clients on `443955e` | Studio | 61 of 61 checks; The Slagworks, The Core, The Fallen Arena came by themselves |
| the counter from the client's side, over the real remote, without a store | Studio, solo | gift of 150, every wrong ask refused or ignored, 5 answers and one "slow" to 20 asks, an own kill counts for the task of the day. **A paid wave has not been seen yet:** opponents held still by the probe were taken out, and such a wave pays nothing |
| ArenaVeteran, DuneStrider (`6fb01a8`) | Studio, solo, own body in the Underground | accepted: told apart at a glance, the own blade stays clear |
| six Chops of the Longsword against a Gladiator held still | Studio, solo, once | 298 of 1377 voxels lost, all limbs on, alive; four Backslashes then took the head. Combat measures blows per opponent |
| rewards, counter, outfits: 41 deliberate breaks | local, by shop | all noticed. Never run against a real store or a real purchase; no page yet |

Decided: IronVanguard may be sold, Daybreak only when it has its own effect; no cap on Endless's coins for now (somebody who never falls earns all Basic skins in about two hours on Normal: goes into the proposal for the user); The Grid's 23 studs in a duel stay; the direction at the start of a cut is not sent (4 of 48 blows disagree at 80 ms, 6 at 160).

Decided for fights between players (being measured, not built in): a player's neck and skull hold the first light cut, readable heavy blows may kill at once, opponents keep their necks. Goals: at most 20 % of the rounds end with the first blow, 6 to 12 s a round, no pair of weapons beyond 60 to 40. Decided for traps: the Press falls on giants too.

Decided: a head cut in two is a dead head, only its largest connected piece counts (being built, merged only with numbers for the players' survival). First meetings with the great opponents: no attack in the first 3 s, a Stomp takes a limb instead of a life, the great one comes alone up to wave 5.

Open: guards (`ra/animation`: clean of the body, but Left covers a late guard worse), first meetings and S_Minds (`ra/ai`), fall on the arena's own ground only, edge kill (`ra/hazards`), the red lines above (`ra/destruction`), shop page (`ra/systems`), ArenaVeteran and DuneStrider (`ra/skins`), audit of the second mission (`ra/modes`).

## Bodies fall over edges (2026-12-27, merged: `d57d282`, refused blows `a68d376`; not accepted yet, no whole suite has run on it)
| what | where | result |
|---|---|---|
| kick over the edge of The Grid, first look (`a23f7ed`) | Studio, solo | **wrong:** the Gladiator stood alive on the place's Baseplate, 20 studs below. The local runner has no Baseplate, so no test saw it |
| the same without the Baseplate (`d57d282`) | Studio, solo, once | y 20 to -34 in 1.26 s, dead, the wave counts him; 31 frames on the screen, none upwards |
| own body walked over the edge | Studio, solo, once | the camera stays at the edge and looks after it, largest step between two frames 0.8 studs, then the results |
| a sharp turn while the blade cuts: blows that only the screen or only the server saw, of 48 | local, by combat; `ra/combat` with systems' `a0b5ce1` | 80 ms: 13 without a limit, 4 with 300 degrees/s; 160 ms: 16 and 6 |
| a blow that the server refuses | local, by combat (P_Refused 4/4) | the leg is drawn back in 0.15 s, at most 0.50 studs a frame (before: 1.83 in one frame at 120 ms each way) |
| run, duel, free for all with two real clients on `a68d376`, 100 to 150 ms round trip, 0.5 % loss | Studio | 49 of 49 checks; duel in The Grid, free for all in Container Yard |
| refused kicks with the same lag | Studio, solo | 8 refusals, no error; smoothness not judged, the computer was overloaded (five long frames a second) |

Changed: the game destroys the template's Baseplate when it starts (the place keeps it). The two labs of the first days run only where the workspace's attribute `Labs` is true; by the old measurement one of them sent about 41 KB/s to every client. The traffic without it has not been measured again.

Decided: turning is limited to 300 degrees/s while a blade cuts (`ra/systems`, not merged yet).

Open: an edge kill counts six limbs in the results, landing only on the arena's own ground, a word and a sound for the edge kill (`ra/hazards`); another player's fall with two real clients; sliding off a deck slowly; a refused guard, and whether a blow that the server starts from its buffer jumps into its middle on the own screen (`ra/combat`, a suspicion from the code).

## The first skins are worn, the shop has its books (2026-12-27, accepted: `eaded4b`; merged since: `cbc2046`)
| what | where | result |
|---|---|---|
| whole suite on `eaded4b` (Sentinel's shield, Stalker on walls, window in big bodies) | local | 1001 of 1003; red: guard pose (I_Weapons), S_Minds "the same Raider" (ai). **Accepted, `ravage-arena` stands here** |
| every mode with two real clients on `81431ff` (great opponent every fifth wave, "ready", shorter gate) | Studio | 59 of 59 checks |
| duel of two without arms, with the new kick `Drive` | Studio, two clients | won after 11 s and 11 kicks (before: 50 s, 85). Bots: 19 s on average, 16 duels |
| duel in IronVanguard and Daybreak | Studio, two clients | the same ornaments on both screens and as the server's grid says: 56 whole, 55 with an arm off, 23 on the corpse |
| ornaments on severed limbs and corpses, every rendered frame | Studio, solo | 0.0000 studs of slip, no frame without them when the engine takes a piece over |
| 18 ornaments struck off | Studio, solo | on the floor, at rest and anchored after about 1 s, gone after 8 s, none through the floor |
| eight dressed bodies against eight plain ones | Studio, once each, busy computer | 1559 and 1593 parts, 35 and 34 draw calls, 17.9 and 17.7 ms of render time |
| change of arena after wave 5 | Studio, solo | Move 2.3 s, then the breath; a Stalker closed wave 5 |
| menu, two waves and READY on an iPhone 7 (667 x 375) | Studio's device simulator | everything fits; READY and the announcement cover the player: with systems |
| Stalker goes up a pillar and leaps | Studio, solo | right; one of four leaps was lost on a barricade that gave way too late (repaired `3ab94dd`, seen again with a frame of 0.4 s) |
| Colossus behind the player | Studio, solo | the player is seen, the arena before him is not: with systems |
| accounts, till, catalogue against a stand-in store that fails, is late, answers twice | local | 5/5, 7/7, 19/19; never run against a real store or a real purchase |

Decided: the whole haft of the Hammer blocks, also between the fists; turning is limited softly while a blade cuts (being built); whoever is thrown down by an armless kick keeps the weapon for now. All prices in Robux are proposals (`Catalogue.DECIDED = false`), no product exists.

Open: whole suite on `cbc2046` (running), falling over edges (`ra/hazards`), guards clear of the body (`ra/animation`), milder first meetings with monsters and S_Minds (`ra/ai`), READY on phones, the Colossus before the lens and the turning limit (`ra/systems`), "ready" counting from the last blow (`ra/modes`), four more Basic characters (`ra/skins`), rewards and the asks of the shop (`ra/shop`). Frame times on a quiet computer are still unknown.

## Arenas finished, monsters with minds, the shop planned (2026-12-27, accepted: `b591ea3`; merged since: `97a55a9`)
| what | where | result |
|---|---|---|
| whole suite on `b591ea3` (menu, four finished arenas) | local | 970 of 971; red: guard pose (I_Weapons). **Accepted, `ravage-arena` stands here** |
| whole suite on `71ef976` (Stalker, Colossus, new difficulty) | local | 982 of 986; red: guard pose; Q_Encounter "a real wave" and S_Minds "the same Raider" (both with ai); the cost of ten spike fields was the busy computer (alone 18 ms, limit 40) |
| every mode with two real clients on `a512460` | Studio | all checks passed; nobody moves or stands too near before a fight |
| duel of two without arms (new part `bare` of the match session) | Studio, two clients | won after 50 s and 85 kicks: too slow, combat works on it |
| Endless, five waves, gate falls, next arena | Studio, solo | Colosseum to Nexus; the new arena stood after 0.4 s, the gate stayed down 4.8 s (shorter on `ra/modes`) |
| menu during a fight | Studio, solo | opens, does not strike; a click beside the panel does nothing |
| Stalker against somebody who stands still, Easy | Studio, solo | bites, leaps from 11 studs, dead after 17 s |
| Colossus, the same | Studio, solo | one Sweep after 2.2 s of warning takes 1024 of 1493 voxels: too much, ai and destruction work on it |
| doors of Nexus, Underground, Wasteland half open | Studio | right, nothing comes through the walls |

Found by looking: fires never flickered in the real game (math.noise with the server time, repaired). Pump Hall was never too dark, my pictures were: hold the real camera in place for 2 s before a picture.

Decided: a great opponent closes every arena from wave 5 on in all difficulties (`ra/ai` b55c002, being measured). The shop: `docs/ravage-shop-plan.md`; being built are the code for skins, IronVanguard and Daybreak, then a look in Studio before anything is made in number.

Open: Sentinel's shield guard (`ra/animation`), falling over edges (`ra/hazards`), "ready" between waves (`ra/modes`, one test failed once in 17 runs), a strong kick for whoever has no arms (`ra/combat`), the Stalker on walls (`ra/destruction`), a great monster hides the player from the camera (`ra/systems`), phone and pad in Studio, frame times on a quiet computer.

## The menu, and every mode played by two real clients without a fault (2026-12-26, `5600b26` and destruction `0c13573`)
| what | where | result |
|---|---|---|
| menu: three modes, difficulty, alone or together, lobby with the vote for an arena, leaving, a run, results, once more | Studio, solo play, by mouse | right, no errors; phone and pad not looked at in Studio |
| shared run, duel, going again, leaving a match, Free For All, leaving the server | Studio, two clients | 61 of 61 checks |
| the same over 100 ms each way with jitter and loss | Studio, two clients, before the menu | 49 of 51: the camera at the start of a duel (repaired since), and the bots walked off the Nexus (they look where they step now) |
| server frames while fighting, two players, busy computer | Studio | p50 17, p95 23, p99 108, longest 402 ms; the long ones are not explained yet |
| Ravager's Ram on a real player | Studio, solo play | warning 1 s, knocked down, an arm lost, up again after about 1.4 s |
| first opponent on Easy against somebody who does not move | Studio, solo play | 45 s and more, one arm lost |
| blows at one place until the Ravager's arm goes | local | Hammer 2 to 4, Longsword 3 to 5, Katana 3 to 8 and more |

Not good yet:
- A great monster close by hides the player from the camera.
- The new difficulty (`ra/ai`) is not merged: what is in the game is too hard. Stalker and Colossus are in no wave.
- Falling over an edge is being built.
- Studio's recorder yields no pictures on this busy computer; moves were looked at in stills (ProbeClient "freeze").

## Two real players in every mode, all four arenas in play (2026-12-26, `2103825`)
New tool: `tools/multiplayer.py match [slow] [run,duel,left,free,gone]` (`UnitTest/MatchSession`): one server and two real clients open,
join and play matches over the session's remote, as a menu would; a bot moves and strikes for each.

| what | where | result |
|---|---|---|
| shared Endless run: one falls, is back whole with the next wave; both fall, the run is over | Studio, two clients | right |
| teammates strike at each other before the wave | Studio, two clients | 11 and 13 blows within reach, 0 cells lost |
| Duel, best of three; again; one leaves in the middle | Studio, two clients | right; round 1 begins with the two NOT facing each other (the camera keeps its old direction) |
| Duel before places were held until Fight | Studio, two clients | rounds decided 0.5 to 0.9 s after Fight; since `bba7136` 2 to 3 s, by two bots that only strike |
| Free For All: falls, returns after 4 s | Studio, two clients | right; back 11 to 15 studs from the other at first, 64 to 71 since `bba7136` |
| a client leaves the server during a match | Studio, two clients | the other wins, the server goes on |
| bodies on both screens against the server, at rest | Studio, two clients | all the same; capsule and body never apart |
| a Ravager's Seize and throw on a real player | Studio, solo play | lifted and thrown 17 studs, no voxel lost; the capsule flew another way (32 studs off for a second). Repaired in `01b7a63`, not seen again yet |
| layouts TheGrid, PumpHall, FallenTower, TheSlagworks, 200 seeds each | local | right, none the plain one (they were red at `e44a4bc`) |
| spikes, 60 men at random places | local | 1 dead, 37 lose a leg; with one leg already gone 33 of 60 dead |
| all tests at `e44a4bc` | local | 868 of 884; 10 pieces that go below the ground on purpose, the 4 layouts above, the guard test, one gate test |
| types | local | 0 findings |

Not good yet:
- Whoever goes over an edge of the Nexus falls like a statue and dies; opponents never go over one. Falling is being built.
- Too hard: simulated average players fall in wave 2 or 3 at every difficulty.
- Nexus, Wasteland and Underground are rough versions; the traps there have not been looked at in Studio.
- Records are not saved in Studio (the place does not let it at its data stores), and saving has never been tried on a real server.
- Frame times on a quiet machine: still not measured.

## Endless as one shared run, arenas from data, traps (2026-12-26, `6ae85ec`)
Plan: `ravage-modes-plan.md`.
| what | where | result |
|---|---|---|
| all tests at `c83b360` | local | 619 of 622 |
| all tests at `83f38ff` (builder merged, before hazards and modes) | local | 678 of 683, and one file did not load. Repaired since: the camera test, the gate bars. Open: guard through the body (756 of 1665 poses), Colossus' leg (sword 4 3 2 6, hammer 4 5 6 5), the Champion's nod (1 of 4), a crash in the see-through code when a piece is gone |
| types at `6ae85ec` | local | 0 findings |
| two real clients, simulated line, ping about 125 ms, at `8ffa5e9` | Studio, StudioTestService | 57 of 61. Rolls 7.1 three times, dashes 9.5, 9.2, 9.1, nobody put back. Failed: four standing poses up to 0.58 studs off (limit 0.25); a clock that stayed behind after a hitch was repaired (`58639fc`), the session was not repeated yet |
| fences at an open gate | Studio, solo | walking, a roll and the katana's dash stop at the threshold, the same on client and server |
| traps | Studio, server | 12 of 12 tests; ten fields of spikes at once under eight bodies 2.6 ms a step, 0.01 at rest, with the computer busy |
| a run of Endless | Studio, solo; waves 1 to 5 cut down by the probe | six waves, new arena after the fifth, real fight in wave 6, death, results, next run; no errors |
| opponents that do nothing | Studio, solo | come in again by another gate after a while, logged |
| Executioner against the player who reacts | Studio, solo | all five moves; the player rolled clear of the first three Executes and lost the sword after 35 s |
| server's scripts | Studio, solo, wave 8, two opponents | 1.3 ms a frame |

Found by playing it, not by a test: after a change of arena no player existed for the server, because taking the old one down emptied the
list of fighters (`6ae85ec`, with a test).

Not good yet:
- The screen still shows the texts of the old waves ("Wave 1 / 0", "The wave begins again"); menu, run display and results are in work.
- Only one layout can be played. More are drawn and checked by computation, not yet seen in the game.
- No trap has been seen in play yet: the only layout has none.
- The Ravager's Seize works on the server only and is not merged.
- Free For All, Duel, records and watching do not exist yet.
- The Colossus in a gate, and several players in one run, not tested.

## The arena is the game (2026-12-26, `48bbc45`)
| what | where | result |
|---|---|---|
| all tests, with the repaired generator | local | 593 of 606. Three are repaired or being repaired as tests (`Weapons.validate` twice, the random blade pairs); open: guard through the body, Brute's head in a roll, six about how opponents behave, the Colossus' leg |
| types | local | 0 findings |
| first act, waves 1 to 5, in the arena, with the player who reacts (`tools/player`) | Studio, solo | gates, mark over the gate, arrow at the edge of the picture, words, fires, defeat and coming back: as meant, no errors. The Gladiator won once and lost once; Raider and Gladiator together lost; the Assassin won |
| barricade | Studio, film | broke under the longsword, pieces gone after some seconds |
| camera over the left shoulder, 20 degrees | Studio | weapon, body and feet of the opponent stay visible. Beside walls and pillars not looked at |
| late attackers, 600 blows per connection, all directions | local model | clean hits that miss on the server at 80 ms: 26 before, 8 now of 365; at 160 ms: 78 and 31 |

Not good yet:
- The Brute's first blow that lands kills in 22 of 36 simulated bouts.
- Who comes out of the far gate needs up to 15 s to arrive.
- The Sentinel's spear hardly kills at 4.5 to 5.5 studs, his own distance.
- Frame times in the arena not measured yet.

## Everybody merged, first fights against a player who reacts (2026-12-26, `fbb75e1`)
| what | where | result |
|---|---|---|
| all tests | local | 581 of 587. Open: guard through the body, Brute's head in a roll, two opponents swinging together (0.02 s), Brute killed in 1 blow (median), adaptation, Sentinel's shove (0 in the test, 5 in Studio) |
| types | local | 0 findings |
| Titan against two at once | Studio, solo | one swing, both burst, 26 pieces, 425 loose parts, none left whole |
| first and second act, all 12 waves | Studio, solo, at `10c05e3`; opponents cut down by the probe | no error in the output; all seven humanoids seen |
| player with 0.25 s reaction who guards and strikes back (`tools/player`) | Studio, solo | lost to the Assassin once and beat it once, then beat Raider and Assassin together (the log misses 40 s of it, so perhaps not at the first try), the Brute (unhurt) and the Sentinel (40 s); then the Brute took a hand |
| two real clients, all phases, no latency | Studio, StudioTestService | 61 of 62. Rolls 7.0 to 7.1 studs, dash 8.6 to 9.1 with 252 voxels cut each time, late joiner, leaver in mid swing, cheats, no errors. Failed: a standing pose 0.271 studs off right after a ride (limit 0.25) |
| two real clients, simulated mobile line, ping 123 ms | Studio, phases rides, fight, cheat | 46 passed, 9 failed, all about the length of rides: rolls 6.3 to 6.9 on the server and 7.2 to 7.8 for the player, dashes 7.8 to 9.9 and 10.1 to 10.4. The dash cut its target 3 of 3 times, nobody was put back, no errors |
| arena | Studio, built by hand in a running game | built in 81 ms, no errors; light was too orange, changed since; gates and barricades not seen moving |

Not good yet:
- The camera stands straight behind the player and hides the opponent. Tried: offset (-1.75, 2, 0) and 20 degrees down is best; in work.
- The Executioner's Execute does not kill somebody who stands still in front of him.
- A Dart or a kick can bring two bodies within 0.7 to 0.9 studs of each other, middle to middle.
- The correction for late attackers is measured for running sideways only. The bouts behind the balance numbers were too alike: seeds in the local runner (`0fb5ef3` repairs it, not in this version).
- At 120 ms ping a roll or a dash ends up to 1.4 studs away from where it should, and server and player disagree about where.
- The longest server frames of the session were 79 to 370 ms, with the computer busy; not measured on a quiet one.

## Seven opponents, waves, real roll, repaired ultimates (2026-12-26, `77ce3b7`)
| what | where | result |
|---|---|---|
| all tests at `30804fd` | local | 534 of 547. Six of the failures are about how opponents behave, two about a bursting Brute (412 and 414 parts, limit 400), one each: guard through the body (764 of 1665 poses), Brute's head 0.46 studs in the ground in a roll, a heavy body that does not strike back in a test, a burst reported with one chunk, and a test that asked for the wrong wave (corrected on `ra/systems`) |
| types | local | 0 findings |
| FlashDash through a standing Gladiator | Studio, solo play | beheaded him; 10.0 studs from start to rest. Once; before the repair 0 of 4 cut |
| Titan | Studio, solo play | burst a Gladiator 14 studs away into chunks; player and target stay in the picture |
| waves | Studio, solo play | Gladiator alone, then a Raider; defeat, "the wave begins again", countdown, back with a whole body; no errors in the output |
| roll, Slash, Backslash, Chop of the longsword | Studio, film | read well from behind |

Not good yet:
- The Raider of wave 2 runs in and kills within 2.5 s of "FIGHT"; Gladiator and Brute win too often, Assassin and Executioner too rarely (simulated bouts, 6 per cell).
- Who only repeats one quick blow does better than the average of all styles against five of seven opponents.
- Clean hits on a running victim can miss on the server when the attacker's position arrives late (model: 12 of 33 Chops at 80 ms ping). A first correction is in; Combat's final one is not merged.
- Sentinel, Executioner, Champion, Assassin and the monsters have not been seen in Studio. No session with two real clients since the protocol changed.
- Frame times still not measured on a quiet machine.

## Ultimates, armour, roster models (2026-12-26, `d7a711e`, probe command `42b7355`)
| what | where | result |
|---|---|---|
| all tests at `dc3b6f9` | local | 455 of 467; nine failures were tests that asked for an ultimate without a full meter or lacked a field, corrected in `5dbaca0` |
| the six test files concerned, again at `d7a711e` | local | three failures left: the known guard test (740 of 1665 poses), and twice a bursting Brute of 419 parts instead of 400 at most |
| types | local | the 5 known findings in `GuardClearance.luau` |
| AirSlash | Studio, solo play | one wave split the Brute, beheaded a Raider, wounded a second one; no errors. The wave itself is not drawn yet |
| FlashDash | Studio, solo play | **does not work**: 4 of 4 dashes went through a standing Raider without a cut. The capsule's motion reaches the server late and smeared over a second, the blade is live for 0.18 s |
| Titan | Studio, solo play | destroyed a Raider about 10 studs away; no errors; the shaft hides the player |

Not good yet:
- FlashDash, see above; the server has to compute its path. One dash went 13.3 studs instead of 9.
- A body that is split vanishes for about 0.2 s before its pieces appear.
- Opponents strike before a player who has just joined can move.
- `World:shatter` is used by nothing but the benchmark yet; a Brute in iron exceeds its limit of parts.
- The new animations (`ra/animation`) are not merged: they move the path of the blades in the active window and break four tests.
- A blow that lands first breaks the other's, also the long windups of heavy opponents. Combat adds a limit per kit.
- Dodging on sight is hardly possible: 60 to 100 ms are left to react to a Longsword's Slash. Opponents get windups of 0.45 s and more.

## Phases 1 and 2, first half (2026-12-26, merges `def530e`, `0b70cc8`, `65d1388`)
| what | where | result |
|---|---|---|
| first touch to cut, mean / worst (138 strikes, 60 fps) | local, `P_Landing_Test` | 88 / 173 ms before, 50 / 145 ms now |
| leaving the body to cut, mean / worst | local | 53 / 173 ms before, 16 / 64 ms now |
| all tests at `0b70cc8` | local | 393 of 394, the known guard test fails |
| one Slash through a Raider and a Brute | Studio, solo play | each cut once, the Raider beheaded; client and server agree on all bodies; no errors |
| roll from standing | Studio, solo play | 7.2 studs in 0.53 s, stamina taken and shown |
| new models beside the old ones | Studio, Edit | Gladiator and Assassin are told apart from the others at 40 studs |

Not good yet:
- The roll is shown with a stand-in pose: the body ducks and slides. The real one exists on `ra/animation`, not merged.
- Nobody has judged the feel of hits by hand or ear yet; frame times were not measured on a quiet machine.
- Two equal blades rarely clash, usually both fighters are cut. Combat measures and changes that after the ultimates.
- Opponents are too weak at a player's real speed: in simulated bouts the Raider loses 39 of 40, the Brute 35 of 40. Targets are set, AI works on it.

## Phase 0: baseline (2026-12-26, commit `9003fd4`)
| check | where | result |
|---|---|---|
| types (`tools/check.sh`) | local | 5 findings, all in `GuardClearance.luau` |
| tests (`tools/test.sh`, 8 jobs) | local, no physics | 306 of 307 passed; `a guard does not pass through the body that holds it` fails (818 of 1665 poses) |
| slowest tests | local | that guard test 125 s; the three `random: attacks` blocks 50 to 56 s each |
| Studio against the repo | Studio, Edit | was 9 modules behind; synced, 94 of 94 identical |
| one player, two Raiders, one Brute, 12 s | Studio, solo play, server | script time per frame (Stats.HeartbeatTime) p50 2.3, p95 5.7, p99 8.8, max 10.3 ms; 672 parts; no errors in the output |

The frame interval in that session (p50 19, p95 73 ms) says nothing: six agents were using the same processor. Repeat it on a quiet machine
before comparing it with anything.

Known before the work started:
- A blade's cut is committed when its active window ends, not when the blade leaves the body.
- The Brute loses to a player who only mashes the longsword at walking speed 12 (0 of 24 simulated bouts).
- Finished stance and guard fits of 2026-12-25 were never applied; they are in `backups/session-2026-12-25`.

## State of the phases
| phase | state |
|---|---|
| 0 audit, contracts, baseline | done |
| 1 hits, impact events, toughness | in work |
| 2 roll, stamina, riposte, knockdown, thrusts, HUD | in work |
| 3 ultimates | in work |
| 4 humanoids, personalities, adaptation | in work (all models built, gaps in the armour; personalities) |
| 5 monsters | in work (anatomies, model of the Ravager) |
| 6 arena, encounters, balance, multiplayer, performance | in work (13 layouts, traps, three modes, two real clients; balance and performance open) |
| 7 improvement loop | not started |
