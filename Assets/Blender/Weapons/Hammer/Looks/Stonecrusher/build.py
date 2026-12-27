"""Stonecrusher (Hammer, Basic): the oldest hammer of all. A pale block as it was hewn, two bands of iron to keep it whole, the wedges that broke it out
of the rock still in it; tied with rope to a branch that never was straight, and a stone at the other end against its weight."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..", "..")))
from weaponkit import AXIS_Y, AXIS_Z, Weapon, axes, point_along_blade, turn, v  # noqa: E402

PALE, STONE, SHADE, CRACK = (182, 178, 166), (162, 158, 148), (150, 146, 138), (88, 84, 80)
IRON, WORN = (58, 60, 66), (112, 114, 120)
BRANCH, ROPE, WET = (92, 74, 56), (168, 154, 122), (140, 126, 100)
HEAD = -3.0

w = Weapon("Stonecrusher")


def pole(name, a, b, thick, color, material):
    a, b = v(*a), v(*b)
    along = (a - b).normalized()
    up = v(0, 1, 0) - along * along.y
    w.cylinder(name, (a - b).length, thick, (a + b) / 2, color, material, axes(right=along, up=up))


# The branch, with the stub of another one
pole("BranchHead", (0.02, 0, -2.75), (-0.03, 0, -1.0), 0.36, BRANCH, "Wood")
pole("BranchHand", (-0.03, 0, -1.08), (0.03, 0, 0.7), 0.34, BRANCH, "Wood")
pole("BranchEnd", (0.03, 0, 0.62), (-0.1, 0, 1.75), 0.32, BRANCH, "Wood")
pole("Stub", (-0.4, 0.05, -1.62), (0, 0, -1.3), 0.17, BRANCH, "Wood")
for i, (z, thick, lean, x) in enumerate(((-0.3, 0.38, 9, 0), (0.02, 0.41, -8, 0.01), (0.34, 0.38, 10, 0.02), (1.02, 0.42, -11, -0.02), (1.27, 0.4, 9, -0.05))):
    w.cylinder(f"Wrap{i + 1}", 0.28 if i < 3 else 0.2, thick, (x, 0, z), WET if i % 2 else ROPE, "Fabric", turn("Y", lean) @ AXIS_Z)

# The rope that holds the block
for i, (z, thick, lean) in enumerate(((-2.36, 0.62, 13), (-2.18, 0.58, -12), (-2.0, 0.5, 8))):
    w.cylinder(f"Lash{i + 1}", 0.17, thick, (0.01, 0, z), WET if i % 2 else ROPE, "Fabric", turn("Y", lean) @ AXIS_Z)

# The stone against the weight
w.block("Counter", (0.46, 0.44, 0.42), (-0.11, 0, 1.84), STONE, "Slate", turn("Y", 24) @ turn("X", 9))

# The block: three pieces of one stone that broke unevenly
w.block("Block", (1.2, 1.0, 0.9216), (0.02, 0, HEAD), STONE, "Slate")
w.block("BlockFront", (0.84, 1.12, 1.028), (0.77, 0, HEAD), PALE, "Slate", turn("Y", 1.5))
w.block("Bump1", (0.3, 0.5, 0.34), (1.08, 0.2, HEAD - 0.21), SHADE, "Slate", turn("X", 12))
w.block("Bump2", (0.26, 0.42, 0.3), (1.1, -0.24, HEAD + 0.24), STONE, "Slate", turn("X", -9))
for i, (deep, *spots) in enumerate(((1.015, (-0.59, 0.1), (-0.4, -0.12), (-0.18, 0.02)), (1.14, (1.2, -0.3), (0.98, -0.04), (0.6, 0.1)))):
    for j, ((x0, z0), (x1, z1)) in enumerate(zip(spots, spots[1:])):
        a, b = v(x0, 0, HEAD + z0), v(x1, 0, HEAD + z1)
        w.block(f"Crack{i + 1}{'ab'[j]}", ((a - b).length + 0.03, deep + 0.005 * j, 0.055 - 0.015 * j), (a + b) / 2, CRACK, "Slate", axes(right=b - a, up=(0, 1, 0)))

# Bands, and the wedges that split it from the rock
for i, x in enumerate((-0.14, 0.5)):
    w.block(f"Band{i + 1}", (0.15, 1.2, 1.045), (x, 0, HEAD), IRON)
    w.cylinder(f"Rivet{i + 1}", 1.28, 0.12, (x, 0, HEAD + 0.27), WORN, "Metal", AXIS_Y)
w.block("SplitterNeck", (0.36, 0.46, 0.612), (-0.73, 0, HEAD), IRON)
for name, side in (("High", -1), ("Low", 1)):
    w.wedge(f"Splitter{name}", (0.36, 0.265, 0.98), (-1.39, 0, HEAD + side * 0.1325), WORN, "Metal", axes(right=(0, side, 0), up=(0, 0, side)))
for name, side in (("Right", 1), ("Left", -1)):
    w.wedge(f"TopSplitter{name}", (0.3, 0.19, 0.7), (side * 0.095, 0, HEAD - 0.79), WORN, "Metal", point_along_blade(side))

w.save()
