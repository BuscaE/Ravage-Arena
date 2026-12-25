# Combat test results

State of the working tree on 2026-12-25 (uncommitted, on top of f7adfca). Owner: qa.

## How to run
- Local (no Roblox): `LUNE=path/to/lune.exe tools/test.sh [name filter]`. Pure Luau with stand-in Instances; no physics,
  no raycasts, its random generator differs from Roblox's, and it runs interpreted: timings mean nothing for Studio.
- Studio: in Play, server: `require(game.ServerStorage.UnitTest.RunUnitTest)(filter?, timeout?)`. The default timeout of
  10 s per test is too short for G; pass a large one (for example 600).

## Last local run
167 run, 166 passed, 1 failed, 14 skipped as needing Studio. Wall time 3 min with 4 processes.

| module | run | failed | skipped | covers |
|---|---:|---:|---:|---|
| A_Logic | 22 | 0 | 0 | grid, sweep, attack clock, connectivity |
| B_World | 12 | 0 | 7 | cut transaction, parts match voxels |
| C_Articulation | 32 | 0 | 5 | posed bodies, moving targets |
| D_Combat | 28 | 0 | 1 | weapons, attack states, clash, guard |
| E_Integrity | 33 | 0 | 0 | body status |
| F_Net | 16 | 0 | 0 | protocol and validation |
| G_Acceptance | 24 | 1 | 1 | the whole fight through Arena |

Open failure: `G validation: bad and illegitimate requests...`: a non-number `pitch` raises in `CombatState.luau`
(owner: combat). The test stops there, so its `rtt` cases have not run against this tree.

The suite does not meet the one-minute target. The five "random" batches take 60 to 80 s of CPU each and are almost all
`Arena:step`; the fragment budget test and one C reference test are the other long ones. Nothing was dropped or shrunk.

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
  There is no AFTER row yet.

## Run in Studio
77 of 77 for the baseline before the combat changes (run by main). Nothing later was run by qa.

## Unproven
- Everything physical: falling, settling, resting on the floor, impulses. This includes the strengthened asserts in B
  (`sword ...: fragments fall`) and C (`physics: ...`).
- Walls stopping blades (`studio:` case in G, and the one in D).
- Guard strength: the G case only asserts that a raised sword protects more than nothing (66 voxels cut unguarded,
  60 guarded in the triage run). That is not a working guard; the assertion is to be tightened once agreed.
- Multiplayer: no test with a real client, latency or packet loss. Network traffic and client frame time unmeasured.
- Performance: `Bench.arena(fighters, seconds, "melee"|"duel", resolution)` was smoke-run locally only, to show that
  the driver works. Studio server numbers are in the table above; no client numbers.
