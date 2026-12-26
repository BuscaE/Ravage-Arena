# Ravage Arena: progress

Plan and contracts: `ravage-plan.md`. Newest entry first. Only what was run is written here, with where it ran.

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
- The roll is shown with a stand-in pose: the body ducks and slides. Animation makes the real one.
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
| 4 humanoids, personalities, adaptation | in work (models, personalities) |
| 5 monsters | in work (anatomies) |
| 6 arena, encounters, balance, multiplayer, performance | not started |
| 7 improvement loop | not started |
