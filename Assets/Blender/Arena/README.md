# Arena set pieces

Warm stone held together by cold iron; crimson and ivory only on the banner. One script builds them from exact boxes, wedges and cylinders, like the
weapons (`../Weapons`): the parts of the game are the Blender geometry. All of them, alone and together: `Documentation/Arena_Review.jpg`.

| piece | size (studs) | parts, solid | use |
|---|---|---|---|
| Wall | 20 wide, 26 high, 7 deep | 21, 5 | ring of the arena, front face at z = 0; the buttress on its right end hides the seam, also at an angle |
| Gate | 20 between the seams (26 with cornice), opening 15 x 19 | 23, 13 | the Colossus fits through; model `Grille` slides up; what waits behind it is seen through the bars |
| Pillar | 7 x 7 x 12 | 12, 1 | cover, and the Stalker's perch: one plain box, nothing sticks out more than 0.3 |
| Barricade | 10 x 5 x 4 | 25, 7 | wood that breaks: `ArenaPiece.release(piece, "Breaks")` lets every part fly |
| Brazier | 5 high | 12, 4 | attachment `Flame` for fire and light |
| Banner | 6 wide, 13 long | 16, 0 | hang it by its origin, behind the rod |

In the game: `ArenaPiece.build("Wall", cframe)` (`src/ServerStorage/VoxelLab/ArenaPiece.luau`). Origin on the ground, front to -Z, which is into the arena.
Only solid parts collide and answer rays, so a blade meets one plain wall and not its ornaments.

```
../blender.sh build_arena.py                     # all, or: build_arena.py -- Gate Wall
../blender.sh review_arena.py -- --out Documentation/Arena_Review.jpg
tools/test.sh pieces:                             # from the repo root
```

## The place

`src/ServerStorage/VoxelLab/ArenaPlan.luau` says what stands where, `ArenaPlace.luau` builds it and moves gates and barricades, `ArenaLight.luau` sets
light and air and puts them back. A ring of 16 segments (100 studs across), a gate on every axis, behind each a chamber where opponents wait; per
quarter one pillar, two barricades and two braziers. Its rules are tests (`P_Place_Test`): at most 1200 parts, the axes clear for the Colossus, room for
it behind every pillar, 3 studs between any two things, all gates in sight from the middle, three from every start, 25 studs from a start to a gate.

To see it without Studio, from exactly the parts the game builds (the light is an approximation):

```
"$LUNE" run tools/localtest.luau --script Assets/Blender/Arena/dump_arena.luau > parts.txt      # from the repo root
../blender.sh view_arena.py -- --parts parts.txt --out view.png --view start                    # or fight, above, side
```

**Orange belongs to wounds.** Open flesh is Neon `255 92 36` on every body and keeps that colour in any light, so whatever warms skin, brass, sand or
wood hides cuts. No set piece glows in it, the embers included, and the light stays nearly white. After a change of paint or light run

```
python measure_wounds.py            # every paint against the wound colour in sun, shade and beside a fire (CIEDE2000)
```

It reckons with a model of the light, good for comparing two lights, not for predicting the engine. Even in white light the paints themselves allow no
more than about 16 (the Player's skin, the Gladius' bronze).
