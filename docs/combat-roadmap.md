# Combat roadmap

Scope: the voxel melee foundation only. No maps, progression, monetization or menus.

| # | Milestone | Done when | State |
|---|---|---|---|
| 1 | Baseline checkpoint | Studio and git hold the same sources | done, `6ca10cc` |
| 2 | Architecture | Contracts for pose, attack, integrity, clash, arena and network written down | done, `f7adfca` |
| 3 | Body integrity and survival | Every rule of the survival table proven by real cuts | done, `37c4315` |
| 4 | Attack lifecycle, clash, guard, kick | State machine tested; guard effective from the angles it should cover | guard effectiveness open |
| 5 | Server-authoritative network layer | Clients match the server exactly after fights, under latency and with a cheating client | local proof done; multi-client Studio run open |
| 6 | Performance | 8 fighters in one melee inside a 60 Hz server frame, 16 without slow motion; numbers for 2/4/8/16 | in progress |
| 7 | Studio validation | Real input, visuals, multi-client, latency simulation, late join | single player done; rest open |
| 8 | Hand-over | Documents, clean history, measured limits | open |

Not planned here, on purpose: body regeneration, crawling or downed states, health bars, a weapon inventory, client-side
prediction of damage.
