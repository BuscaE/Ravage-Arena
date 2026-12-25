# Results: characters, animation, arsenal

What was measured or seen, where, and on which commit. "Studio" is the real engine in a playtest on this computer
(Studio runs native code interpreted, so script times are pessimistic); "Lune" is the local test runner.

## Dismemberment: which body for a piece that came off (Studio, 2229d43)

`FragmentBench.run()`: real limbs of the Player kit (0.2-stud voxels) are thrown, 4 s per row; the client logged its
frames at the same time.

| representation | limbs | voxels | parts | bodies | build ms | server frame ms p50 / p95 / max | physics ms | client frame ms p50 / p95 / max |
|---|---:|---:|---:|---:|---:|---|---:|---|
| one body per voxel | 1 | 180 | 180 | 180 | 13.3 | 16.9 / 21.0 / 62.3 | 3.71 | 16.8 / 21.0 / 44.8 |
| one part per voxel, welded | 1 | 180 | 180 | 1 | 30.1 | 16.9 / 18.9 / 38.0 | 0.19 | 16.6 / 19.2 / 36.9 |
| **greedy boxes per colour (used)** | 1 | 180 | 11 | 1 | 1.1 | 16.9 / 18.1 / 20.1 | 0.05 | 16.7 / 19.0 / 22.8 |
| boxes ignoring colour | 1 | 180 | 9 | 1 | 1.3 | 16.9 / 18.1 / 19.7 | 0.04 | 16.7 / 19.0 / 19.9 |
| one body per voxel | 8 | 1520 | 1520 | 1520 | 122.1 | 767 / 1192 / 1192 | 82.0 | 772 / 903 / 903 |
| one part per voxel, welded | 8 | 1520 | 1520 | 8 | 363.4 | 17.0 / 21.2 / 414.8 | 1.88 | 16.8 / 19.5 / 412.7 |
| **greedy boxes per colour (used)** | 8 | 1520 | 112 | 8 | 13.2 | 16.9 / 18.1 / 19.0 | 0.16 | 16.7 / 19.0 / 22.8 |
| boxes ignoring colour | 8 | 1520 | 96 | 8 | 12.0 | 16.9 / 18.1 / 19.8 | 0.16 | 16.7 / 18.6 / 25.5 |

- Traffic was the same in every row (15.8 to 30.8 KB on the server in 4 s, 21 to 45 kbit/s received): the pieces
  themselves move by engine physics, and Studio's own chatter is most of it.
- Finding connected components, one pass: 342 voxels 0.27 ms, 1493 0.85 ms, 1453 1.01 ms, 3200 1.94 ms.
- Decision: one rigid body per connected component made of greedy boxes that keep the paint. Dropping the colours would
  save 2 of 11 parts and nothing measurable.
- **What the old build really did wrong.** The server already made one rigid body per component before this milestone.
  The cloud of loose cubes was drawn by the client, up to 12 physics cubes in body colours per cut, on top of
  0.3-stud voxels that made every cut eat a wide strip. Both are gone: clients now show particles only, and voxels are
  0.2 studs.

## Dismemberment: acceptance (M_Dismember_Test)

A real Longsword sweep through each body, 17 tests, all three characters. Lune, 84d8bcc.

| case | Player | Raider | Brute |
|---|---|---|---|
| arm cut at the upper arm: one piece of | 96 voxels, 8 parts | 81, 15 | 296, 16 |
| cut away by the blade | 24 | 18 | 37 |
| status | alive, one arm | alive, one arm | alive, one arm |
| cut through the waist: halves | 753 + 530, arms 72 + 72 | 778 + 444, 116 + 72 | 2107 + 653, 160 + 160 |
| severed arm cut three more times, largest piece | 96, 36, 9, 9 | 81, 36, 9, 9 | 296, 160, 55, 50 |

A leg comes off whole and the owner hops; a cut at the neck kills and leaves one head; 60 random strokes on bodies and
their pieces made 0.97 new bodies per cut on average. Every case checks that no voxel is lost, doubled or left unconnected.

Pieces of at most 4 voxels disappear after 2.5 s, others after 60 s; beyond 24 pieces crumbs go first, then the oldest.

## One leg (Studio, 84d8bcc and later)

| | measured |
|---|---|
| walking | 12.2 studs/s |
| hopping | 5.44 studs/s, up to 0.78 studs high |
| travel while the foot is on the ground | 0.000 studs |
| leg really cut off in a running game, W held | server saw 28.3 studs in 5 s, status Hop |
| hopping off the arena's edge | falls with its speed, lands 20 studs lower, goes on hopping |

## Performance against the build before this milestone (Studio, 39a3ec4)

The same benchmark, mannequins and swords as in `combat-test-results.md` (e7905b1), 9 s of melee per row, arena step in
ms, p50 / p95 / max.

| fighters | before (e7905b1) | now |
|---:|---|---|
| 2 | 0.44 / 2.48 / 8.09 | 0.24 / 2.41 / 16.34 |
| 4 | 0.77 / 6.74 / 26.97 | 0.40 / 7.97 / 46.30 |
| 8 | 3.53 / 14.75 / 51.34 | 1.69 / 13.11 / 35.87 |
| 16 | 7.21 / 18.74 / 70.41 | 5.03 / 16.19 / 42.36 |

Single runs of random fights: the worst frames vary from run to run.

## Hammer (Lune, 29be5ab)

A blow's energy goes to crushing at most the volume of the head (0.88 cubic studs, 110 voxels of 0.2); the rest cracks.
Blow through the middle of a standing Player kit at the given distance between the bodies: voxels lost, and what the
blow did (m a limb lost, k dead). Close up only the haft meets the body, at 25 to 35 studs/s instead of 50 to 85.

| studs | 2.2 | 2.8 | 3.4 | 3.7 | 4.0 | 4.3 | 4.7 | 5.2 |
|---|---|---|---|---|---|---|---|---|
| Player, Swing | 39 m | 38 m | 81 m | 93 m | 107 m | 110 m | 110 m | 136 k |
| Player, Smash | 35 | 36 | 98 k | 113 k | 123 k | 125 k | 181 k | 187 k |
| Brute, Swing | 41 m | 36 m | 99 m | 110 m | 139 k | 146 k | 146 k | 198 k |
| Brute, Smash | 70 | 90 k | 108 k | 120 k | 122 k | 166 k | 173 k | 177 k |

## In the running game (Studio)

| what | measured | commit |
|---|---|---|
| a player walking into a standing opponent | stops 2.20 studs from it, 0 changes of direction in 9 s | 0fcfeef |
| hit-stop on a slash that lands | the blade turns at 1070 to 1120 degrees/s, falls to 80 for about 0.1 s, then cuts on at 700 to 1120 | 0fcfeef |
| client frame during a fight with three opponents | mean 26.3 ms, 11 of 1067 frames over 50 ms (deaths and new bodies), worst 98 ms | 0fcfeef |
| three hours of play without anybody at the controls | Lua heap 1.7 MB, server memory 444 MB, 27 moving parts, no error of the game (one of the old lab, fixed in 0fcfeef) | 4406e79 |
| hammer Swing on a Raider | first blow from 2.2 studs: staggers it and shoves it 3 studs; second from 5.2 studs: the weapon arm breaks off and the sword falls with it | 595e9ef |
| hammer Smash on the Brute from 3.2 studs | 42 voxels of its helmet gone, staggered, still fighting | 595e9ef |
| hopping, frame by frame | 0.0 studs/s while the foot stands, crouches 0.15 to 0.2, flies 0.75 studs high at about 10 studs/s, a landing every 0.56 s | 1964abe |

## Drawing a body on the client (Studio, 8 bodies of 134 to 159 boxes in view, 84e5995)

| way to move the same boxes each frame | script ms per body | mean frame ms |
|---|---:|---:|
| nothing moves | 0 | 22.7 |
| one assembly, a weld per bone changed (before) | 1.60 to 1.68 | 44.1 to 47.3 |
| **bones anchored on their own, moved in one call (used)** | 0.38 to 0.43 | 33.3 to 33.9 |
| every box anchored and moved | 0.98 to 1.00 | 38.4 to 39.0 |

In a session with two clients and five bodies the client's combat code fell from 8.7 to between 2.4 and 3.2 ms per frame.

A new body on the client (11cde6a): its parts are made outside the world and put in place at once.

| | before: parts, worst frame | now |
|---|---|---|
| Player | 21.2 ms, 55 ms | 9.0 ms, 32 ms |
| Raider | 21.9 ms, 74 ms | 8.8 ms, 33 ms |
| Brute | 27.6 ms, 62 ms | 9.8 ms, 39 ms |

## Real clients (Studio, 8bd6a1c)

Two clients, a third joining in mid fight, one leaving in mid swing, then cheating: every phase, 204 s, 0 failed.

| what | measured |
|---|---|
| bots | walked 182 and 25 studs, 135 swings accepted, 73 of them cut, 8301 voxels |
| bodies on the clients against the server | identical voxel for voxel after every phase; pose at most 0.045 studs off |
| honest players put back by the server | never |
| teleport of 100 studs, running at 63 studs/s, attacks while dead, replay, flood, garbage | nothing gained |
| traffic of the combat system | motion 2.2 to 4.4 KB/s per client, voxel changes 0.84 KB/s in the fight |

The same against the game's own opponents (e014c0a and before, 30 s of fight):

| | 1 ms ping | simulated 4G: 119 to 130 ms ping, jitter, 0.4 to 0.5 % loss |
|---|---|---|
| swings accepted / that cut | 52 / 35 | 93 / 57 |
| bodies on the clients | identical, pose at most 0.087 studs off | identical, pose at most 0.053 studs off |
| put back by the server | nobody | one walking player once, after a freeze of 1.1 s |

Found in these sessions and fixed: hops that a stalled connection had hidden were taken for gliding, and an honest one-legged player was put
back (7e3f871, test "hops that arrive whole").
