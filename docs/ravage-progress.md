# Ravage Arena: progress

Plan and contracts: `ravage-plan.md`. Newest entry first. Only what was run is written here, with where it ran.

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
| 3 ultimates | not started |
| 4 humanoids, personalities, adaptation | in work (models, personalities) |
| 5 monsters | not started |
| 6 arena, encounters, balance, multiplayer, performance | not started |
| 7 improvement loop | not started |
