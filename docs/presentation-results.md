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
