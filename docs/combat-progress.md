# Combat progress

Newest first. Numbers and full test tables: combat-test-results.md. Open problems: combat-known-issues.md.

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
In one of two sessions a client that joined mid-fight did not draw. Under investigation.

Changed: Pose, Humanoid, Attack, BladeSweep, Integrity, CombatState, Weapons, ClashSweep, World, Character, Arena,
VoxelNet/*, VoxelLab/Net/*, UnitTest/Multiplayer.

## Fighting system assembled (2026-12-25, `37c4315`)
Done: body plan and survival rules from voxels, attack states, clash, guard, kick, dropped and picked up weapons, arena
step order, network layer, player input. Pushed to Studio, all modules verified by hash against the commit.

## Foundation (2026-12-24 to 25, `6ca10cc`, `f7adfca`)
Baseline snapshot, architecture and contracts, local test runner and type check.

## Next
1. Late joiner; 4 and 8 clients; latency, jitter and loss.
2. Chop and Kick must hit a target straight ahead; refit the High guard.
3. Bandwidth of a real session: 39 to 43 KB/s received per client, of which our messages are 2.5.
4. Visual pass in Play: one leg (hop), one arm, no arms (kick), dropped weapon, clash.
