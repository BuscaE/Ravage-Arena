# Combat test results

State on 2026-12-25 at e7905b1. Owner: qa.

## Runs
Real-engine suite at e7905b1 (Studio, Play, server; run by main): **209 run, 209 passed, 0 failed, 0 skipped**, 2.5
minutes in all. It includes the guard cases, the kick, and the raycast and physics tests that need Studio.

| A | B | C | D | E | F | G |
|---:|---:|---:|---:|---:|---:|---:|
| 22 | 19 | 44 | 35 | 34 | 19 | 36 |

Local suite at e7905b1 (Lune, whole suite, 3 processes, 3 min 15 s): **195 run, 195 passed, 0 failed**, 14 left out because they need
Studio; those 14 are part of the 209 above. Type check: 0 findings.

## How to run
- Local (no Roblox): `LUNE=path/to/lune.exe tools/test.sh [name filter]`. Pure Luau with stand-in Instances; no physics,
  no raycasts, its random generator differs from Roblox's, and it runs interpreted: timings mean nothing for Studio.
- Studio: in Play, server: `require(game.ServerStorage.UnitTest.RunUnitTest)(filter?, timeout?)`. The default timeout of
  10 s per test is too short for G; pass a large one (for example 600).

## Sessions with real clients (Studio, f52754f, 2 clients on this computer, no simulated latency)

Run by main. Two extra Studio windows and local test runs shared the CPU, so the maxima are pessimistic. Client windows
were throttled in the background, so their frame times are not reported.

| Phase | Result |
|---|---|
| join | pass (a third client joined during the fight) |
| leave | 1 fail: the scenario's own condition ("leaver was in mid swing"; the fighter was in Stagger). The condition was then changed; reruns are below. The other leave checks passed |
| cheat | pass |
| traffic | pass |
| control (no game running) | pass |
| crowd, 8 fighters | pass; every client exact afterwards |
| crowd, 16 fighters | pass; every client exact afterwards |

The crowds were driven by the server: 2 real players, not 8 or 16.

| Fighters | Our messages per client (world + motion) | Arena step p50 / p95 / max | Server frame p50 / p95 / max |
|---|---|---|---|
| 8 | 3.3 KB/s (0.60 + 2.73) | 1.6 / 10.1 / 167 ms | 17.0 / 27.1 / 209 ms |
| 16 | 5.1 KB/s (1.83 + 3.31) | 2.2 / 31.7 / 284 ms | 17.0 / 57.0 / 337 ms |

Total traffic received by a client (Play, one client): 45.0 KB/s with the old ArticulationLab in the workspace, 4.1
without it, and 3.9 with no combat at all. The difference was the lab's walking target. The session figures of 45 to 47
KB/s total receive include the lab.

Later the same day:
- leave: failed once more on the same kind of condition (no swing running when the leaver was removed), then passed in
  two further runs.
- Simulated 4G (measured ping 120 ms, jitter, 0.4 to 0.5 % loss): fight, late join and cheats passed, every client
  exact; 59 swings accepted, 43 destroyed voxels.
- Simulated 3G (in 150 ms, out 180 ms, jitter, 0.5 % loss; ping about 370 ms): the fight passed. The leave phase failed twice
  because the server still listed the player after 30 s. Control sessions without any combat code took 60.6 s to drop the
  player, with and without loss: it is Roblox's timeout.
- Complete session at e7905b1, no latency, every phase in one run: 0 failed, 0 not tested.

## Guard (Studio, e7905b1)
Share of the voxels cut by the same swing without a guard that a held guard saves, at 2.5 / 3.5 / 4.5 studs. The guard
is raised without naming a line; the server aims it.

| swing | pitch -0.5 | pitch 0 | pitch 0.3 | let through | from behind (pitch 0) | wrong line (pitch 0) |
|---|---|---|---|---:|---|---|
| Slash | 94 / 100 / 100 % | 100 / 100 / 100 % | 100 / 100 / 100 % | 3 of 371 | 9 / 9 / 9 % | Right 17-20 %, High 8 % |
| Backslash | 100 / 100 / 100 % | 95 / 91 / 85 % | 100 / 100 / 100 % | 19 of 371 | 9 / 9 / 9 % | Left 36-39 %, High 8 % |
| Chop | 100 / 100 / 97 % | 100 / 100 / 100 % | 100 / 100 / 100 % | 2 of 594 | 0 / 0 / 0 % | Left 0 %, Right 0 % |

- Off the defender's facing: at 100 degrees no swing is stopped by the blade; at 80 degrees only some are (flanks are
  meant to be weak).
- Feint report (nothing asserted): a Slash feinted into a Chop against a held guard is saved 100 %, with no clash
  counted, at all three distances.

## What one blow may cost (counts, 2026-12-27)

Sessions with two clients in Studio showed server frames of 150 to 680 ms when a giant struck, and most of that was `Arena:step`. Three
things did it, and none of them was the sweep of the blade:

| in one step | before | now |
|---|---|---|
| judging a blow (30 recorded commits, pure modules, interpreter, all together) | 2027 ms | 279 ms |
| rays for walls between a giant and whom it strikes (Pounce / Ram / Drop) | 193 / 265 / 201 | 44 / 52 / 42 |
| new instances, a corpse of 227 parts | up to 454 | at most 48 parts, about 100 |

Judging: every link was searched again from the beginning after every blow, and the flood of a blunt blow went through Vector3s. The
verdicts are the same; where several cells are equally far from a blunt blow, another of them may break.

Times are from a busy computer and the interpreter, so only their ratio means something. `T_Work` therefore holds counts against limits:
cells looked at, rays, instances. They are the same everywhere. Not known from here: what the engine itself needs when a finished corpse
enters the world. The scenario `leaps` tells it for every longest frame (`StepClock`).

<!-- light -->
## Light cuts between players (2026-12-27)

More than half of the rounds between two players of average skill ended with the first blow that landed, mostly a level cut at the neck.
Since then a player's body holds the first light cut (`docs/combat-architecture.md`, Integrity). Measured by combat: 216 duels, the first
blow that lands ends 5 % of the rounds instead of 52 %. In a first run of 51 rounds the median round lasted 5.6 s instead of 2.6 s.

Dead of the second light cut into the same place (side and height within 0.2 studs) and into another one (other side, 0.35 to 0.5 studs
higher or lower); 20 pairs each, body stands still. Nobody died of the first.

| | neck | belly | last leg |
|---|---|---|---|
| Longsword | 100 / 95 % | 100 / 80 % | 100 / 100 % |
| Katana | 100 / 80 % | 100 / 80 % | 100 / 100 % |
| Gladius | 100 / 75 % | 100 / 75 % | 89 / 67 % |

A second cut that does not kill has met another link that was still unhurt, the belly after the neck for example, or gone past. No link
holds twice.

`Holding` looks for what is left: at most 1700 cells in a step with a slanted cut through neck and chest (the first version: 23000).
<!-- /light -->

## Performance, Studio, e7905b1 (latest)

Run by main: server, Play, resolution 1, melee, 9 s per row, hidden bodies as in the real server, no local runs at the
same time. All times ms, p50 / p95 / max.

| fighters | frame | arena step | sweep | commit | cut | connectivity |
|---:|---|---|---|---|---|---|
| 2 | 16.94 / 18.15 / 20.18 | 0.44 / 2.48 / 8.09 | 0 / 1.41 / 3.95 | 0 / 0 / 6.72 | 1.20 / 4.78 / 5.58 | 0.16 / 0.58 / 0.87 |
| 4 | 16.88 / 19.05 / 50.36 | 0.77 / 6.74 / 26.97 | 0 / 4.27 / 7.45 | 0 / 0 / 24.18 | 2.58 / 5.40 / 8.44 | 0.41 / 0.91 / 1.36 |
| 8 | 16.88 / 25.21 / 82.57 | 3.53 / 14.75 / 51.34 | 1.60 / 6.88 / 12.60 | 0 / 6.99 / 38.07 | 1.81 / 5.55 / 8.77 | 0.39 / 0.96 / 1.58 |
| 16 | 16.95 / 30.93 / 95.96 | 7.21 / 18.74 / 70.41 | 3.08 / 8.50 / 25.92 | 0 / 8.80 / 34.65 | 2.01 / 5.86 / 8.86 | 0.46 / 1.04 / 1.31 |

- The 16 fighter melee row had 157 attacks, 224 cuts, 4293 voxels and 24 clashes.
- 16 walking with nobody attacking: step 2.09 / 2.81 / 3.12. 16 idle: step 1.52 / 1.94 / 2.45.
- Physics at 16: 3.14 / 4.44 / 4.98. Studio total memory about 2.0 GB; Lua heap up to 5 MB.
- What changed for the sweep: it now tests the target's ground position against a proven reach (sum of bone lengths)
  before solving any pose. 12 fights compared old against new were identical voxel for voxel.

The way there, arena step p50 / p95 / max (the older rows are detailed below; bench and conditions differ, see there):

| fighters | 96c5767 | 18afb02 (pose cache) | e7905b1 |
|---:|---|---|---|
| 2 | 1.0 / 4.7 / 21.5 | - | 0.44 / 2.48 / 8.09 |
| 4 | 1.9 / 20.0 / 85.7 | - | 0.77 / 6.74 / 26.97 |
| 8 | 5.0 / 90.5 / 175.6 | 4.7 / 23.0 / 54.2 | 3.53 / 14.75 / 51.34 |
| 16 | 171.9 / 579.7 / 606.7 | 11.1 / 54.2 / 182.0 | 7.21 / 18.74 / 70.41 |

## Performance, Studio AFTER the pose cache
Same bench and conditions, run by main, no local runs at the same time (step ms, p50 / p95 / max).

| fighters | BEFORE | AFTER | AFTER frame p50 / p95 | AFTER cut p50 / p95 |
|---:|---|---|---|---|
| 8 | 5.0 / 90.5 / 175.6 | 4.7 / 23.0 / 54.2 | 17.0 / 38.3 | 2.8 / 6.9 |
| 16 | 171.9 / 579.7 / 606.7 | 11.1 / 54.2 / 182.0 | 19.5 / 79.7 | 3.4 / 7.4 |

Studio runs `--!native` modules in the interpreter (main checked: same timing with and without), so all Studio numbers
are pessimistic and a live server is unmeasured. These rows were taken with the OLD bench, which built bodies in a
visible folder (they replicated to the client) and spawned loose cubes. `Bench.arena` now builds like `CombatServer`
and has "idle" and "walk" layouts; the e7905b1 rows above use this form.

## What G establishes
- Two attackers on one target give the same surviving voxel ids in every spawn order and with the update list reversed.
- A contact recorded before another attack splits the target is still applied.
- Same ids at 10 to 240 fps, with jittered steps and with a 1 s hitch, against a standing and a walking target.
- Each survival rule reached by real sword cuts (not hand-picked cells), with its consequence: head, torso, both legs,
  one arm (either), two-handed weapon, both arms with a kick, one leg hopping.
- 500 random attacks: every voxel accounted for (live + destroyed + culled), one component per structure, parts match
  voxels, status agrees with the fighter's own voxels, no recorded sword contact survives.
- A held guard stops Slash, Backslash and Chop from the front and not from behind (table above).
- Fragment budget exercised without culling a piece of the current batch; no leftovers after clear or after removing an
  attacker mid swing.

Changes to tests during triage, both errors in the tests: contacts of swings still in flight (and capped kick contacts)
are no longer counted as lost; a fallen body is no longer subtracted from the voxel account when its fighter is removed.

## Performance, Studio

BEFORE the pose cache. Run by main at 96c5767: `Bench.arena`, server, solo Play, 9 s per row, resolution 1, melee.
Teammates' local test runs shared the CPU during these, so read them as an upper bound. Times in ms.

| fighters | step p50 / p95 / max |
|---:|---:|
| 2 | 1.0 / 4.7 / 21.5 |
| 4 | 1.9 / 20.0 / 85.7 |
| 8 | 5.0 / 90.5 / 175.6 |
| 16 | 171.9 / 579.7 / 606.7 |

- 16 fighters was not playable then: frame p50 209 ms. In that row sweep p50 is 124 ms and commit 18 ms.
- One cut: p50 4.8 ms, p95 10.5 ms, of which connectivity 1.3 ms.
- Memory about 2.09 GB total for Studio; Lua heap 3.3 MB.
- Cause reported by main: each pose was solved again for every attacker, target and 240 Hz tick, twice for a grip.

## Unproven
- How the physical results look and feel. The Studio tests for falling, settling and walls pass; nobody has judged them
  by these numbers.
- Multiplayer: at most 3 real clients, all on one computer, with simulated latency and loss only. The slow leave on 3G is Roblox's
  60 s timeout (control sessions).
- Performance on a live server, and any client cost.
- Bench: the "duel" layout has no Studio row here. No client numbers from the bench.
