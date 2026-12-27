# Arenas, configurations, hazards and modes: the plan

The user's mission of 2026-12-26 ("Arena design, game modes, procedural variations, wave progression & environmental hazards"),
measured against what exists at `c83b360`. What has become of it, demand by demand: `ravage-modes-audit.md`. The mission's own words count; this says how they become this game. Fighting, bodies,
opponents and animation stay in `ravage-plan.md`.

**The sentence everything is judged by:** the game feels different every time somebody enters, even in the same arena.

## 1. What is there, and what becomes of it
| exists | today | becomes |
|---|---|---|
| `Encounters/Encounters` | pure course of a run: breath, fight, won, lost; its surroundings are handed in | stays the heart of Endless. It asks a source for the next fight instead of reading a list, and `Lost` ends the run |
| `Encounters/Acts` | three acts of fixed waves; when all fall, the same wave begins again | **replaced** by `Modes/Waves` (made waves without an end). The order in which opponents ask their questions lives on as the unlock order of Normal |
| `Encounters/Gates`, `Places` | which gate opens for whom; the best place out of tagged ones | stay; gates become *entrances* (gate, side door, hatch, drop) and know who fits through |
| `ArenaPlan` | numbers of the one arena | becomes the Colosseum's definition, its present look the layout "The Old Ring" |
| `ArenaPlace` | builds the arena, moves gates, breaks barricades, `clear` | stays; builds any `Configuration` instead of the one plan |
| `ArenaPiece(s)`, `ArenaLight` | set pieces out of Blender, lights by name | stay; one kit of pieces and one light per arena |
| `Route` | feels its way round obstacles with rays, no map | stays for the last steps; gets its direction from `ArenaGrid` where walls divide the ground |
| `Arena`, `World`, `Integrity` | the one path on which a body loses voxels | stays the only one. Hazards come in through one new door, `Arena:harm` |
| `GateMotion` | the server writes down when a gate began to move, clients slide the bars | the pattern for every moving hazard: no part is moved by the server per frame |
| `PlayerBinding`, `Spectate`, `CombatHud`, `CombatWaves`, `HudModel` | binding, watching after death, HUD | stay; watching gets the choice of teammate, the HUD shows the run |
| lobby, matchmaking, saving, shop, economy | **do not exist** | hall and session are new, records are new; no economy (see 8) |

Nothing that works is thrown away except the fixed list of acts, which the mission replaces by name.

## 2. Modules
```
ServerStorage/VoxelLab
  Arenas/Schema        types only (written, the contract between everybody)
  Arenas/Colosseum, Underground, Nexus, Wasteland    data: identity + layouts, no code
  Arenas/Configure     pure: definition + seed + history + wish -> Configuration
  Arenas/Check         pure: Configuration -> list of faults (empty = may be played)
  Arenas/Grid          pure: what is free for a body of radius r, what can be reached, the way there
  Arenas/Rotation      pure: which arena when, what was played lately
  ArenaPlace           builds and clears a Configuration
  Hazards/Trap         pure: the life of a trap (idle, warning, activation, active, deactivation, cooldown)
  Hazards/Kinds/*      one file per kind: numbers, shape of the danger, what it does to a body
  Hazards/Hazards      runs the traps of a Configuration on the server, harms through Arena:harm
  Modes/Session        who plays what; the only one that starts and ends a match; one per server
  Modes/Endless, FreeForAll, Duel    pure courses, made like Encounters
  Modes/Waves          pure: wave number + difficulty + players + seed -> who comes
  Modes/Difficulty     data: Easy, Normal, Hard, every number in one table
  Modes/Report         pure: what everybody did in a wave, or in a match against each other; `Host`'s option `report` gets it
  Modes/Records        best results, with a stand-in when saving is not available
ReplicatedStorage/VoxelNet
  HazardMotion         pure: state + since when -> where the moving parts are, how the ground glows
  SessionModel         pure: what menu, HUD and results show
StarterPlayerScripts
  HazardView, Menu, Results, SpectateView
```
Rules: pure where it can be (tests without Studio); no numbers in code that belong in data; no service that repeats another.

## 3. Identity and configuration
An **arena** is what never changes: walls, architecture, light, sound, entrances that exist, sites where something *may* stand.
A **layout** is made by hand: obstacles, ground, which entrances and which sets of traps go with it. A **configuration** is what
is played: one layout, one of its trap sets with some of its sites, one of its entrance groups, start places, a seed.

A layout keeps its **bones**: what gives it its name, its ways, what a trap belongs to. Between them lie **plots** (`Schema.Plot`), on
each of which one of two to four sets of props and barricades stands, or nothing: "Pump Hall, but the crossing is blocked this time". The
first set of each plot is the layout as it was drawn by hand. Each side of the arena draws for itself, for two duellists both get the
same; a set may come mirrored; none is offered where one of the drawn traps strikes; and what stood on a plot the last time the layout
was played comes back last (`Rotation` remembers 40 configurations for that). `Check` judges the whole, on the ground of this one choice.

Bounds of a draw, all of them held by U_Arenas ("plots: ..."):
- At least one **large** thing is not as it was the last time this layout was played: something that hides a man, or that one has to go
  round (`Configure.large`, `Configure.differs`). One is to see at the door that the room is another.
- At most half of the sides of a plot are free, and at most half of all together, unless traps lie on more of them. No room comes out bare.
- What closes a way (`Props.closes`) can be broken, closes on one side of the arena only, and never in a duel.
- `Props.most` and `Plot.keeps`: so many at most, so many at least. In the Old Ring two of the four pillars always stand and only one lies.
- **Holes** (`Props.ground`): in the Grid none, one or two of the four holes in the middle are shut by a hatch, never the same ones as the
  time before; for two duellists those that lie opposite each other. The hatch is ground like any deck: ways, edges, feet and camera take it
  from the drawn configuration. The other layouts have no hole inside, the Core neither: its deck is whole and only its rim is a drop.
- `Props.often`: a share that holds every time, whatever stood there before. The Fallen Tower stands whole in half of the draws; in the
  others one of its three parts is missing, and a low wall and a boulder lie where it was.
- Where one can fall, nothing that comes and goes stands within 5 studs of an edge.
- No two things that could stand at the same time stand in each other.

`Configure.pick(definition, seed, history, wish)` gives the same configuration for the same seed, always. `wish` says how
dangerous it may be (0..1, grows with the waves), how many entrances, and the largest body that has to fit. It never takes the
layout played last in this arena, prefers trap sets and entrances used least lately, and hands the result to `Check`; what fails
is thrown away and drawn again with the next number of the same seed. After 20 failures it takes the layout's own hand-made
"plain" set, which is tested to be right. It can always be played.

`Check` refuses: traps that overlap each other, an obstacle, an entrance or a start place; an entrance without room for whoever
is meant to use it; ground that cannot be reached by a man, or from which the largest body cannot reach a player for good; a
passage narrower than the largest body that has to use it, unless there is another way; no safe ground of at least 60 % while
everything is active at once; no safe spot within 6 studs (a roll) of any point of any danger; more danger than wished.

**Every layout of every arena is tested offline with 200 seeds**: no faults, and the plain set never needed in more than 1 of 100.

## 4. The four arenas
Each has its own ground plan, not another skin. Three layouts are the minimum.

| arena | ground plan | what it asks of a player | layouts |
|---|---|---|---|
| **Colosseum** | ring of 100, sand, four gates | open ground: distance and pillars | The Old Ring (today's), The Broken Colosseum, The Execution Grounds, The Fallen Arena |
| **Underground** | long hall of concrete, 120 by 72, two galleries reached by ramps, doors on the long sides | lanes: who stands in whose way | Assembly Line, Pump Hall, Container Yard |
| **Nexus** | platform over a deep shaft, joined by bridges; an edge without a wall | position: a hammer blow can end it | The Core, Twin Decks, The Grid |
| **Wasteland** | basin of rock with a slope, broken wall across it, no right angles | height and cover that does not last | The Crater, The Slagworks, The Fallen Tower |

Colours follow the rule of `asset-contract.md`: ground and walls quiet, wounds readable against them (measured, as in the
Colosseum), danger has **one** colour and sound language in all arenas so that nobody has to learn it four times.

## 5. Hazards
One life for all: `Idle -> Warning -> Activation -> Active -> Deactivation -> Cooldown`. Warning is never under 1.0 s, never under the time a man
needs to walk out of the middle of it, and is seen (the ground marks itself) and heard. Nothing kills unseen.

| arena | kinds |
|---|---|
| Colosseum | rising spikes; spike pit (trapdoors); **pillars that fall** when a heavy weapon or a monster breaks them; falling stone; gate that parts the ring |
| Underground | floor spikes; hydraulic press; crusher that comes out of the wall; bulkhead doors; steam that pushes |
| Nexus | electric floor; energy barrier; sweeping beam at chest height, **a roll goes under it**; the edge |
| Wasteland | fire vents; ground that breaks away; fuel drums that hiss before they blow; a ruin that drops stones when it is struck |

What makes them part of *this* game:
- **They act on bodies like everything else**: voxels. Spikes take feet and legs (whoever survives hops), a press flattens, fire eats
  the outermost layer first, a beam cuts at its height. Monsters are not immune: their size and plates decide, as with weapons.
- **They are weapons for whoever thinks**: a hammer blow or a parry's shove into spikes counts for whoever did it (3 s).
- **Opponents know them**: they walk round what is active, step back from a warning according to their skill, and may drive a
  player towards one (Tactical). Berserkers do not look. A trap is never the reason why a wave cannot end.
- `Arena:harm(fighter, harm)` is the only way in: server only, one report per activation and body, through `World` and `Integrity`.

## 6. Endless
Solo or up to four together; one shared run. **A run ends when nobody stands**; whoever fell watches a teammate and is back, whole, with
the next wave (the mission: not in the same wave, and the run goes on while one lives). A player who joins later comes in with the next wave.

`Waves` buys opponents: every kind has a price, a wave from which it is allowed, and a role; a wave has a purse that grows and a
*theme* (duel, pair, shield and knife, pack, hunt, great opponent), so that waves differ in kind and not only in number. The same
theme never comes twice in a row. Growing with the waves, each with a limit: purse, how many stand at once (at most 6, by measured
frame time), skill and coordination (`Mastery`, `Director`), share of elites, danger of the configuration. Health and damage do not
grow: a body has the voxels it has.

| | Easy | Normal | Hard |
|---|---|---|---|
| purse at wave 1, growth per wave | 1, +0.45 | 1, +0.7 | 2, +1.0 |
| skill at wave 1, at most | 0.15, 0.8 | 0.35, 0.95 | 0.6, 1.0 |
| first Brute/Assassin, Sentinel/Executioner, Champion | 8, 14, 22 | 6, 11, 16 | 3, 7, 10 |
| first Ravager, Stalker, Colossus | 15, 20, 30 | 10, 15, 20 | 5, 10, 15 |
| breath between waves | 14 s | 10 s | 7 s |
| danger of the arena, at most | 0.5 | 0.8 | 1.0 |
These were the first numbers. Those that hold stand in `Difficulty`, set by measured runs: everything comes earlier now, and the first great opponent with
wave 5 at every difficulty (decided 2026-12-27, `ravage-progress.md`). A great opponent comes every fifth wave from the first one on; the
arena changes after it (every five waves, configurable), the run goes on with wave, difficulty and records untouched.

A wave cannot hang: whoever has not been near a player, hurt or been hurt for 25 s comes to them another way; after 60 s they
are taken out and the wave is counted without them (and it is written to the log, because it is a fault).

An arena can do something once of its own, in its third wave, seven times out of ten (`Modes/Events`): not beside a great opponent, not
in a duel, and not below danger 0.25, which leaves the first arena of an easy run alone. It is told 4 s before, by a line and a sound.
Decided are four, one after the other: **the old engine fires** (Wasteland: eight stones in 25 s from beyond the rim, each with its
mark 1.5 s ahead where somebody stands at that moment, every third one at an opponent), overload (Nexus), the stands open (Colosseum:
the bound of six opponents holds, and the pack counts like the wave), the lamps fail (Underground: only if blows and wounds stay readable).

Whoever wants the next wave says "ready" once, from the moment the last one is won; that holds through a change of arena until the
fight. When all have, the end of a great opponent is as short as any other (3 s) and the breath lasts 3 s more.

## 7. Free For All and Duel
**Free For All:** 2 to 8 players, everybody against everybody, hazards on. Ends at a number of kills, at a time, or with the last one
standing (setting). Coming back after 4 s at the start place farthest from others and from danger; no blow counts for 1.5 s after,
unless the player strikes first. The arena is voted for, the configuration is not shown.
**Duel:** two, best of three or five, hazards off unless both want them, only mirrored layouts. Both fall within one step: the round is
drawn and repeated, at most twice, then it counts for nobody. Whoever leaves loses the match, not the round.
Both use the same `Arena`, `PlayerBinding` and combat; `side` says who can hurt whom (Endless: players do not hurt each other;
opponents may, and that is part of the game).

## 8. Decisions and their reasons
1. **One server, one match, for now.** A hall in front of the arena, whoever is there may join or watch. It works in Studio, for friends and
   for private servers. Several matches at once would share one server's frame time with six voxel bodies each. Later, when
   the game is published, the same place sends a group to a server of its own (`TeleportService`, reserved server, `Player.PartyId`)
   and `Session` starts there with the data that came along. Duels and Free For All with strangers need that step; it cannot be tested in Studio alone.
2. **Rewards are records and marks, no currency** (overtaken by the user's third mission: coins and a shop, `ravage-shop-plan.md`; records stay): best wave per difficulty, monsters felled, a mark on the shoulder for milestones. An
   economy does not exist and the user has ruled out excessive progression. Saving: `User_<UserId>`, one store, server only,
   `UpdateAsync`, works without it.
3. **Matches start when players have loaded** (`Player.Presence`), not when they join.
4. **Hazards never move parts on the server per frame.** Bodies are tested against shapes given by formula; clients draw.
5. **Layouts by hand, choice by seed.** No arena made only by chance.
6. **Nothing to push and no moving platforms, for now** (2026-12-27). Both cost certainty about where a body stands when there is lag: the
   own body is ahead of the server, and whatever carries it or gives way under it would have to be ahead by just as much. That certainty
   has only just been won. Broken bridges and ways under the ground may come as sets on plots, where they need no new machinery
   (`Hatch` and `Drop` are in `Schema`).
7. **Growth has no end** (2026-12-27): past the last limit every wave adds a little, more pressure and better company, never shorter warnings.

## 9. Order
| step | what | can be played after it |
|---|---|---|
| A1 | Schema; `ArenaPlace` builds a Configuration; Colosseum as definition; build and clear 50 times without leftovers | the same game |
| A2 | Grid, Check, Configure, Rotation; three more layouts for the Colosseum | the Colosseum, different every time |
| B1 | Trap, `Arena:harm`, rising spikes and falling pillars; opponents avoid them | the Colosseum bites |
| C1 | Session, Endless with Waves and Difficulty, sides, run's end and results; menu | **the core of the mission**, solo and together |
| A3 | Underground with its layouts and hazards | rotation between two arenas |
| A4 | Nexus, then Wasteland | all four |
| C2 | Free For All, then Duel | all modes |
| D | records, polish, watching, sound, everything on phones | |
| E | independent review, sessions with several clients, latency, frame times with real numbers | |

Every step is merged only with: types clean, tests green or every red one explained, seen in Studio, no errors in the output.
