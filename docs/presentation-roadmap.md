# Milestone: characters, animation, arsenal

Branch `presentation-overhaul`, started 2026-12-25 from `a966dcf`. Contract: `docs/asset-contract.md`.

## What was there at the start
| area | already works | missing or wrong |
|---|---|---|
| Separation | every connected component is one rigid body, inherits motion, can be cut again; contacts follow a split | clients add up to 12 loose physics cubes per cut in body size and colour: this is the "cloud of cubes"; 0.3-stud voxels make every cut take a wide strip (35 to 66 of 342 voxels) |
| Bodies | bone per voxel, any skeleton | the game still uses a block mannequin; the Blender character is not in the game; one colour per region |
| Animation | one pose function for server and client; aimed arcs; blending that cannot flip | procedural and stiff: legs do nothing in an attack, no wind-up beyond the arc, no follow-through, no reaction to being cut, constant blade speed |
| One leg | detected, slower, a hop is drawn | the capsule glides at 6 studs/s while a hop is drawn on top |
| Death | instant, correct cause | the body becomes a statue that tips over |
| Weapons | data driven; swords, guard, clash, parry | one weapon in use; no blunt damage model; blocks for blades |
| Opponents | three dummies | no behaviour |

## Backlog
| # | work | owner | state |
|---|---|---|---|
| 1 | Dismemberment: no fake cubes, wounds, finer voxels, acceptance tests, comparison of representations | lead | done |
| 2 | Kit loader, paint, state and protocol additions | lead | done |
| 3 | Player, Raider, Brute | characters | done |
| 4 | Animation runtime and clips | animation | in the game; smoothing of reactions open |
| 5 | Longsword, Katana, Hammer; blunt impact | weapons | done; guards being fitted to the final strikes |
| 6 | Hop controller, consequences of lost limbs, death | movement | done |
| 7 | Opponent behaviour | ai | fights; tuning open |
| 8 | Integration, Studio validation, performance, documents | lead | running |
