# Combat progress

Newest first. Numbers and full test tables: combat-test-results.md. Open problems: combat-known-issues.md.

## Final validation (2026-12-25, `e7905b1`, scenario `5d314d8`)
- Real engine: 209 tests, 0 failed. Local: 195 run, 0 failed, the other 14 need Studio. Types: 0 findings.
- One session with real clients through every phase (fight, late join, leave in mid swing, cheats, traffic): 0 failed.

## Kick against guard, cheaper sweeps (2026-12-25, `e7905b1`)
- A kick goes past a raised guard and ends it. Low Slash against a guard at 2.5 studs: 94 % saved (was 75).
- Sweeps skip a body by its ground position and a reach proven from the bone lengths, before any pose is solved. 12 random
  fights compared with the previous code: identical voxel for voxel.
- 16 fighters in one melee, Studio server: step 7.2 / 18.7 / 70 ms (p50 / p95 / max; `18afb02`: 11 / 54 / 182; first version: 172 / 580 /
  607), frame 17 / 31 / 96 ms.

## Straight hits and a guard that follows (2026-12-25, `bd5ecb2`)
- Chop and Kick now cross the midline (15 and 14 degrees inward, as data). Chop at 2.5 to 4.5 studs cuts 54 to 88 voxels of a target
  within 0.3 studs of straight ahead (before: 6 dead ahead); a kick connects from 1.5 to 2.4 studs.
- The server aims a held guard in line and height. Voxels let through over 9 placements: Slash 13 of 370, Backslash 23 of
  370, Chop 2 of 594. From behind a guard gives nothing.
- Local suite: 181 run, 0 failed, 14 need Studio. Seen in Play: kick without arms, Chop stopped by a guard, simultaneous slashes.

## Real clients, crowds and latency (2026-12-25, `f52754f`)
Two or three real clients in Studio; every one matched the server voxel for voxel after every phase.
- Late join in the middle of a fight, leaving, cheating (garbage, flood, replay, teleport, speed, attacks while dead): passed. The
  leave phase failed once on its own condition (the leaver had been staggered); the scenario was changed.
- Simulated 4G (measured ping 120 ms, jitter, 0.4 to 0.5 % loss): fight, late join and cheats passed; 43 of 59 accepted
  swings cut voxels; nobody was put back while playing honestly.
- Simulated 3G (measured ping 360 to 380 ms): the fight passed (20 of 20 swings accepted, 9 cut voxels, nobody put back, the
  remaining client exact). Leaving takes Roblox 60 s there, also without any combat code running.
- 8 and 16 fighters (2 players, the rest driven by the server): 3.3 and 5.1 KB/s per client; server step median 1.6 and
  2.2 ms, p95 10 and 32 ms.
- The unexplained 41 KB/s came from the old ArticulationLab, not from the combat system.

## Performance and first real multiplayer sessions (2026-12-25, `18afb02` to `d27db36`)
Done
- Solved poses are shared within a step; bones the blade cannot reach are rejected early; link strength is proven once and
  the proof reused. Compared with the previous code on 61 569 sweep contacts and 9 random fights: identical.
- Guard as a line (Left, Right, High). The server picks the line that meets the swing that is coming and moves it.
- Malformed intents are refused. Automated multiplayer scenario with a playing bot, cheats, late join and leave.

Studio, 16 fighters in one melee, server step: median 172 ms before; mean 9.1, median 8.5, p95 24 ms after (1/60 s steps,
hidden bodies as on the real server, interpreter, other programs using the CPU).

First two-client sessions: the client that stayed matched the server voxel for voxel, pose error at most 0.013 studs; garbage,
flooding, replayed, dead, teleporting and speeding clients were contained. A deliberately falsified client was detected.
In one of two sessions a client that joined mid-fight did not draw. It has not happened again in the sessions since.

Changed: Pose, Humanoid, Attack, BladeSweep, Integrity, CombatState, Weapons, ClashSweep, World, Character, Arena,
VoxelNet/*, VoxelLab/Net/*, UnitTest/Multiplayer.

## Fighting system assembled (2026-12-25, `37c4315`)
Done: body plan and survival rules from voxels, attack states, clash, guard, kick, dropped and picked up weapons, arena
step order, network layer, player input. Pushed to Studio, all modules verified by hash against the commit.

## Foundation (2026-12-24 to 25, `6ca10cc`, `f7adfca`)
Baseline snapshot, architecture and contracts, local test runner and type check.

## Next
1. Cost of several cuts in one step, if a live server shows the need.
2. The user looks at the decisions listed at the end of combat-architecture.md.
