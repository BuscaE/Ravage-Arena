"""ForgedSteel (Longsword, Basic): as it came from the anvil. A dark blade that still shows the blows of the hammer, only its edges ground
bright; a guard as straight as a bar, two hooks before it that catch another blade, a pommel with four corners. Nothing round, nothing gilt."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..", "..")))
from weaponkit import AXIS_Z, Weapon, flare_along_blade, point_along_blade, turn  # noqa: E402

DARK, HALF, WORKED, BRIGHT = (84, 90, 100), (93, 99, 108), (103, 109, 118), (172, 178, 186)
BLACK, LEATHER = (34, 36, 42), (52, 42, 38)

w = Weapon("ForgedSteel")

# Hand and pommel
w.cylinder("Grip", 1.0, 0.27, (0, 0, 0.05), LEATHER, "Leather", AXIS_Z)
for i, z in enumerate((-0.27, 0.05, 0.37)):
    w.cylinder(f"GripWire{i + 1}", 0.05, 0.31, (0, 0, z), WORKED, "Metal", AXIS_Z)
w.block("PommelNeck", (0.22, 0.22, 0.14), (0, 0, 0.59), BLACK)
w.block("Pommel", (0.46, 0.3, 0.46), (0, 0, 0.93), BLACK, "Metal", turn("Y", 45))
w.block("PommelNut", (0.15, 0.36, 0.15), (0, 0, 0.93), WORKED, "Metal", turn("Y", 45))

# The guard: one bar with square ends, and the hooks before it
w.block("GuardBar", (1.9, 0.2, 0.2), (0, 0, -0.6), BLACK)
w.block("GuardHeart", (0.42, 0.32, 0.31), (0, 0, -0.59), BLACK)
for name, side in (("Right", 1), ("Left", -1)):
    w.block(f"GuardEnd{name}", (0.2, 0.27, 0.29), (side * 1.0, 0, -0.6), BLACK)
    w.wedge(f"Hook{name}", (0.16, 0.3, 0.27), (side * 0.38, 0, -0.95), BLACK, "Metal", flare_along_blade(side))
w.block("Ricasso", (0.5, 0.19, 0.46), (0, 0, -0.9), DARK)

# The blade: as the hammer left it, flats of unequal length, height and tone that do not lie quite true, between edges that were ground
BEGIN, END = -1.1, -3.41
w.block("Core", (0.3, 0.13, BEGIN - END), (0, 0, (BEGIN + END) / 2), DARK)
FLATS = {"Right": ((0.34, 1), (0.6, 0), (0.42, 2), (0.29, 0), (0.66, 1)), "Left": ((0.55, 0), (0.31, 2), (0.65, 1), (0.47, 0), (0.33, 2))}
for name, side in (("Right", 1), ("Left", -1)):
    at = BEGIN
    for i, (long, tone) in enumerate(FLATS[name]):
        w.block(f"Flat{name}{i + 1}", (0.212, (0.155, 0.176, 0.2)[tone], long + 0.02), (side * 0.106, 0, at - long / 2), (DARK, HALF, WORKED)[tone], "Metal",
                turn("Z", side * (2.5, -3, 2)[tone]))
        at -= long
for name, side in (("Right", 1), ("Left", -1)):
    w.block(f"Edge{name}", (0.1, 0.12, BEGIN - END), (side * 0.255, 0, (BEGIN + END) / 2), BRIGHT)
    w.wedge(f"Point{name}", (0.15, 0.29, 0.66), (side * 0.145, 0, END - 0.33), BRIGHT, "Metal", point_along_blade(side))

w.save()
