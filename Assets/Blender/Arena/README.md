# Arena set pieces

Four arenas, one way to make them. Scripts build every piece from exact boxes, wedges and cylinders, like the weapons (`../Weapons`): the parts of the
game are the Blender geometry. One file per arena in `kits/`, what they share in `kits/kit.py`.

| kit | what it is made of | what one knows it by |
|---|---|---|
| `colosseum.py` | warm stone held together by cold iron, crimson and ivory only on the banner | the ring; in each layout one thing more (scaffold and wheel, gaps in the wall) |
| `underground.py` | raw concrete, black steel, green and rust red paint | pools of light under lamps, a furnace behind bars in the south |
| `nexus.py` | grey steel, pale tiles, brass windings | pale rims along every drop, a dark shaft below |
| `wasteland.py` | burnt earth, ash, bone-coloured ruins, rust | a crooked basin, ruins on the horizon, slag |

```
../blender.sh build_arena.py                     # all, or: build_arena.py -- Gate Wall
"$LUNE" run tools/localtest.luau P_Pieces        # from the repo root; P_Sign and U_Arenas belong to it, too
```

It writes `Source/<Piece>.blend` and `src/ServerStorage/VoxelLab/ArenaPieces/<Piece>.luau`. In the game: `ArenaPiece.build("Wall", cframe)`. Origin on the
ground, front to -Z, which is into the arena.

## Rules for a piece

- **Few plain boxes collide.** Either parts with `solid=True`, or one `p.body` for all of it. A blade meets a wall and not its ornaments.
- **At most 40 parts**; an arena with every trap of its largest set stays near 1020.
- **What moves is a group** with a motion in `p.moves` (`by`, or `about`, `axis` and `turn`). A door one can see through calls its group `Grille`: the room
  behind it is built even while it is shut. Behind any other door it is not.
- **Named points** are lit by `ArenaLight.points`: `Flame`, `Lamp...`, `Glow...`, `Smoke...`, `Shine`. The hazards use `Mouth`, `Leak` and `Nozzle`.
- **Spikes and stakes** stand where `HazardMotion.SPIKE` and `STAKE` say, because the server harms there. After a change of those numbers build `Spikes` and
  `SpikePit` again.
- **Whatever slides into a wall** needs room in it: its own module's wall, not that of the neighbour, where there may be a window or a door. Nothing of a
  leaf sticks out of its outline (`P_Doors_Test` looks for it with rays over the whole way). `HallDock` has two leaves to each side for that reason,
  `BlastDoor` opens up and down, the bars of `FortGate` sink into the ground. Only the bars of the Colosseum look out over their gate when they are up.
  Bodies pass after 1.5 of 2 seconds, so what sinks has farther to go than its own height.
- **Everything flat has its own height**, or it flickers (`P_Sign_Test`): paint on the ground up to 0.055, plates of the traps from 0.06 to 0.115, the
  teeth of the sign of danger at 0.13.

## Colours that mean something

- **Orange belongs to wounds.** Open flesh is Neon on every body and keeps its colour in any light, so whatever warms skin, brass, sand or wood hides cuts.
  Fire, embers and slag are golden, and the light on the bodies stays nearly white.
- **Signal yellow belongs to danger**, with the same sign in all four arenas (`VoxelNet/ArenaSign`).
- **What glows without being a danger** is never where somebody can stand.

After a change of paint or light:

```
python measure_wounds.py [--arena Wasteland]     # every paint against a wound in sun, shade and beside a fire (CIEDE2000); from 20 on plainly different
```

It reckons with a model of the light, good for comparing two lights, not for predicting the engine.

## The places

`Arenas/<Arena>.luau` holds the walls and the entrances, `Arenas/Layouts/*.luau` what stands inside and which traps there are; `ArenaLook` says what ground
is made of, `ArenaLight` sets light and air and puts them back. The Colosseum's ring comes from `ColosseumRing`, so that a layout can show damage on it;
its solid boxes are the same in every layout. The floor of the Nexus is pale, and `CoreDeck`, `TwinDeck` and `GridDeck` lay darker plates on it that end 0.8
before every drop: after a change of a deck in the layout, change its piece as well.

To see a layout without Studio, from exactly the parts the game builds (the light is an approximation):

```
OUT=<folder> bash view.sh Nexus TheGrid 4 0.5 plan,eye --cast "Player:Longsword:0,16,10; Colossus::0,-26,180"
WITHOUT=HallCeiling ...                          # leaves a piece out, to look in from above
DOORS=0.6 ...                                    # opens all doors so far
```

Under a roof no sky may show: `find_sky.py` searches for it with rays. And there the engine lights the shade with `Ambient`, not with `OutdoorAmbient`;
`measure_wounds.py` reckons with that.
