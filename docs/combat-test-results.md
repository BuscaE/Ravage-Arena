# Combat test results

State on 2026-12-25: HEAD d27db36 plus uncommitted work. Owner: qa.

## How to run
- Local (no Roblox): `LUNE=path/to/lune.exe tools/test.sh [name filter]`. Pure Luau with stand-in Instances; no physics,
  no raycasts, its random generator differs from Roblox's, and it runs interpreted: timings mean nothing for Studio.
- Studio: in Play, server: `require(game.ServerStorage.UnitTest.RunUnitTest)(filter?, timeout?)`. The default timeout of
  10 s per test is too short for G; pass a large one (for example 600).

## Runs
- Studio, whole suite at 18afb02 (run by main): A 22, B 19, C 37, D 30, E 33, F 16 all passed; G 25 of 26. The one
  failure was the non-number `pitch`, fixed since.
- Local, 23f0ec9 (run by main): 0 failures. This includes B's and C's non-physics cases; physics was covered by the
  Studio run above.
- Local, d27db36 plus the working tree (run by qa): C 38 run, 0 failed, 5 need Studio; G guard cases 10 run, 2 failed;
  type check 0 findings. `Weapons` and `SwingPose` were being edited at the time (Chop, Kick, High line), so the Chop
  numbers below are expected to move. The other modules were not rerun after those edits.

## Sessions with real clients (Studio, f52754f, 2 clients on this computer, no simulated latency)

Run by main. Two extra Studio windows and local test runs shared the CPU, so the maxima are pessimistic. Client windows
were throttled in the background, so their frame times are not reported.

| Phase | Result |
|---|---|
| join | pass (a third client joined during the fight) |
| leave | 1 fail: the scenario's own condition ("leaver was in mid swing"; the fighter was in Stagger). The condition has since been changed and NOT rerun. The other leave checks passed |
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

## Guard (local, working tree)
Share of the voxels cut by the same swing without a guard that a held guard saves, at 2.5 / 3.5 / 4.5 studs.

| swing | unguarded voxels | from the front | from behind | wrong line |
|---|---:|---|---|---|
| Slash | 66 | 100 / 100 / 100 % | 8 / 8 / 8 % | Right 17-20 %, High 8 % |
| Backslash | 66 | 95 / 91 / 85 % | **100 / 100 / 100 %** | Left 8 %, High 8 % |
| Chop | 6 | 100 / 100 / 100 % | 0 / 0 / 0 % | **Left 100 %** |

Two G cases fail on purpose and were not loosened:
- A held guard stops a Backslash from behind (a clash is reported: the defender's blade is in the path).
- The Left line stops a Chop as completely as the High line does (also a real clash).
A Chop only cuts 6 voxels of an unguarded target, so its percentages say little.

Feint report (nothing asserted): a Slash feinted into a Chop against a held guard is saved 100 %, with no clash counted,
at all three distances.

## Performance, Studio AFTER the pose cache
Same bench and conditions, run by main, no local runs at the same time (step ms, p50 / p95 / max).

| fighters | BEFORE | AFTER | AFTER frame p50 / p95 | AFTER cut p50 / p95 |
|---:|---|---|---|---|
| 8 | 5.0 / 90.5 / 175.6 | 4.7 / 23.0 / 54.2 | 17.0 / 38.3 | 2.8 / 6.9 |
| 16 | 171.9 / 579.7 / 606.7 | 11.1 / 54.2 / 182.0 | 19.5 / 79.7 | 3.4 / 7.4 |

Studio runs `--!native` modules in the interpreter (main checked: same timing with and without), so all Studio numbers
are pessimistic and a live server is unmeasured. These rows were taken with the OLD bench, which built bodies in a
visible folder (they replicated to the client) and spawned loose cubes. `Bench.arena` now builds like `CombatServer`
and has "idle" and "walk" layouts; it has not been run in Studio in this form.

## What G establishes (locally)
- Two attackers on one target give the same surviving voxel ids in every spawn order and with the update list reversed.
- A contact recorded before another attack splits the target is still applied.
- Same ids at 10 to 240 fps, with jittered steps and with a 1 s hitch, against a standing and a walking target.
- Each survival rule reached by real sword cuts (not hand-picked cells), with its consequence: head, torso, both legs,
  one arm (either), two-handed weapon, both arms with a kick, one leg hopping.
- 500 random attacks: every voxel accounted for (live + destroyed + culled), one component per structure, parts match
  voxels, status agrees with the fighter's own voxels, no recorded sword contact survives.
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

- 16 fighters is not playable: frame p50 209 ms. In that row sweep p50 is 124 ms and commit 18 ms.
- One cut: p50 4.8 ms, p95 10.5 ms, of which connectivity 1.3 ms.
- Memory about 2.09 GB total for Studio; Lua heap 3.3 MB.
- Cause reported by main: each pose was solved again for every attacker, target and 240 Hz tick, twice for a grip.

## Unproven
- Everything physical: falling, settling, resting on the floor, impulses. This includes the strengthened asserts in B
  (`sword ...: fragments fall`) and C (`physics: ...`).
- Walls stopping blades (`studio:` case in G, and the one in D).
- Guard in Studio: the cases above have only run locally.
- Multiplayer: no test with a real client, latency or packet loss. Network traffic and client frame time unmeasured.
- Performance on a live server, and any client cost.
- The new bench form: `Bench.arena(fighters, seconds, "melee"|"duel"|"idle"|"walk", resolution)` was smoke-run locally only, to show that
  the driver works. Studio server numbers are in the table above; no client numbers.
