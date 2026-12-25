# Combat roadmap

Scope: the voxel melee foundation only. No maps, progression, monetization or menus.

| # | Milestone | Done when | State |
|---|---|---|---|
| 1 | Baseline checkpoint | Studio and git hold the same sources | done, `6ca10cc` |
| 2 | Architecture | Contracts for pose, attack, integrity, clash, arena and network written down | done, `f7adfca` |
| 3 | Body integrity and survival | Every rule of the survival table proven by real cuts | done, `37c4315` |
| 4 | Attack lifecycle, clash, guard, kick | State machine tested; guard effective from the angles it should cover | done, `e7905b1` |
| 5 | Server-authoritative network layer | Clients match the server exactly after fights, under latency and with a cheating client | done with 2 and 3 real clients, 120 and 370 ms ping; more clients do not fit on this computer |
| 6 | Performance | 8 fighters in one melee inside a 60 Hz server frame, 16 without slow motion; numbers for 2/4/8/16 | median frame met for 2 to 16; peaks remain (p95 25 ms with 8, 31 ms with 16) |
| 7 | Studio validation | Real input, visuals, multi-client, latency simulation, late join | done, except a phone or gamepad in hand |
| 8 | Hand-over | Documents, clean history, measured limits | done; saving the place is left to the user |

Not planned here, on purpose: body regeneration, crawling or downed states, health bars, a weapon inventory, client-side
prediction of damage.
