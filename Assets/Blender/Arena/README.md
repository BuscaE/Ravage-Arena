# Arena set pieces

Warm stone held together by cold iron; crimson and ivory only on the banner. One script builds them from exact boxes, wedges and cylinders, like the
weapons (`../Weapons`): the parts of the game are the Blender geometry. All of them, alone and together: `Documentation/Arena_Review.jpg`.

| piece | size (studs) | parts, solid | use |
|---|---|---|---|
| Wall | 20 wide, 26 high, 7 deep | 21, 5 | ring of the arena, front face at z = 0; the buttress on its right end hides the seam, also at an angle |
| Gate | 20 between the seams (26 with cornice), opening 15 x 19 | 24, 13 | the Colossus fits through; model `Grille` slides up 18 studs; behind it a dark plane that nothing collides with |
| Pillar | 7 x 7 x 16 | 12, 1 | cover, and the Stalker's perch: one plain box, nothing sticks out more than 0.3 |
| Barricade | 10 x 5 x 4 | 17, 7 | wood that breaks: `ArenaPiece.release(piece, "Breaks")` lets every part fly |
| Brazier | 5 high | 12, 4 | attachment `Flame` for fire and light |
| Banner | 6 wide, 13 long | 16, 0 | hang it by its origin, behind the rod |

In the game: `ArenaPiece.build("Wall", cframe)` (`src/ServerStorage/VoxelLab/ArenaPiece.luau`). Origin on the ground, front to -Z, which is into the arena.
Only solid parts collide and answer rays, so a blade meets one plain wall and not its ornaments.

```
../blender.sh build_arena.py                     # all, or: build_arena.py -- Gate Wall
../blender.sh review_arena.py -- --out Documentation/Arena_Review.jpg
tools/test.sh pieces:                             # from the repo root
```

A ring: a regular polygon of n segments 20 wide has its walls 10 / tan(180 / n) from the middle: 12 segments 37.3 studs, 14 segments 43.8, 16 segments 50.3.
