"""One of a pair of twin blades: a blackened short blade that bends forward into its cut, a bright edge, a ring pommel
and a strip of the bearer's scarf. Both faces are alike, so the same model serves the left and the right hand."""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))))
from weaponkit import AXIS_Y, AXIS_Z, Weapon, point_along_blade, turn, v

BLACK, EDGE = (54, 58, 72), (214, 226, 232)
IRON, IRON_DARK = (96, 100, 114), (38, 38, 48)
WRAP, SCARF = (150, 144, 152), (248, 190, 56)

w = Weapon("TwinBlades")

# Grip, bound in the same cloth as the bearer's arms; a ring with a knotted strip of scarf
w.block("Grip", (0.25, 0.22, 0.84), (0, 0, 0.04), IRON_DARK, "Fabric")
for i, z in enumerate((-0.22, 0.04, 0.30)):
    w.block(f"Wrap{i + 1}", (0.29, 0.26, 0.12), (0, 0, z), WRAP, "Fabric", turn("Y", 14))
w.cylinder("Ring", 0.14, 0.40, (0, 0, 0.62), IRON, "Metal", AXIS_Y)
w.cylinder("RingHole", 0.16, 0.18, (0, 0, 0.62), IRON_DARK, "Metal", AXIS_Y)
w.block("Knot", (0.20, 0.20, 0.14), (0, 0, 0.84), SCARF, "Fabric")
w.block("StripA", (0.15, 0.06, 0.44), (0.06, 0.03, 1.09), SCARF, "Fabric", turn("Y", 12))
w.block("StripB", (0.13, 0.06, 0.32), (-0.08, -0.03, 1.03), SCARF, "Fabric", turn("Y", -20))

# A guard that only protects the knuckles, on the edge side
w.block("Guard", (0.46, 0.30, 0.15), (0.04, 0, -0.46), IRON)
w.block("Knuckle", (0.12, 0.18, 0.46), (0.27, 0, -0.27), IRON, "Metal", turn("Y", 10))

# Blade in two straight lengths: the root in line with the hand, the belly turned 17 degrees into the cut
TURN = 17
w.block("Root", (0.26, 0.15, 0.62), (0, 0, -0.80), BLACK)
w.block("RootEdge", (0.11, 0.09, 0.60), (0.18, 0, -0.80), EDGE)
pivot = v(0, 0, -1.06)
bent = turn("Y", -TURN)


def out(x, z):
    return pivot + bent @ v(x, 0, z)


w.block("Belly", (0.32, 0.15, 0.80), out(0.00, -0.40), BLACK, "Metal", bent)
w.block("BellyEdge", (0.14, 0.09, 0.78), out(0.23, -0.41), EDGE, "Metal", bent)
w.block("Groove", (0.07, 0.17, 0.62), out(-0.04, -0.36), IRON, "Metal", bent)
# The point runs from the back of the blade forward to the edge.
w.wedge("Point", (0.09, 0.46, 0.60), out(0.07, -1.10), EDGE, "Metal", bent @ point_along_blade(-1))
w.wedge("PointBack", (0.15, 0.32, 0.42), out(0.00, -1.01), BLACK, "Metal", bent @ point_along_blade(-1))

w.save()
