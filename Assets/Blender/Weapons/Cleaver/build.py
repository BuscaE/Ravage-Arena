"""Cleaver: the execution blade. A slab of black iron that grows towards a square end with a beak, one bright beaten edge
with a gap in it, the last stud weighted and clamped with bronze, and a long handle for two hands."""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))))
from weaponkit import AXIS_Y, AXIS_Z, Weapon, flare_along_blade, point_along_blade, turn

IRON, IRON_DARK, EDGE = (66, 68, 80), (42, 42, 52), (206, 208, 212)
BRONZE = (138, 104, 58)
CLOTH, STRAP = (120, 112, 102), (58, 34, 28)

w = Weapon("Cleaver")

# Handle: main grip at the origin, second hand a stud and a bit behind it
w.cylinder("Haft", 2.55, 0.27, (0, 0, 0.52), STRAP, "Wood", AXIS_Z)
w.cylinder("GripFront", 0.84, 0.33, (0, 0, 0.0), CLOTH, "Fabric", AXIS_Z)
w.cylinder("GripRear", 0.74, 0.33, (0, 0, 1.15), CLOTH, "Fabric", AXIS_Z)
w.cylinder("Collar", 0.12, 0.42, (0, 0, 0.60), IRON, "Metal", AXIS_Z)
w.cylinder("PommelRing", 0.20, 0.56, (0, 0, 1.98), BRONZE, "Metal", AXIS_Y)
w.cylinder("PommelHole", 0.22, 0.26, (0, 0, 1.98), IRON_DARK, "Metal", AXIS_Y)

# Tang riveted between two cheeks
w.block("Bolster", (0.62, 0.40, 0.30), (0.02, 0, -0.66), IRON_DARK)
w.block("Tang", (0.44, 0.26, 0.56), (0.02, 0, -1.02), IRON)

# The slab: its back is one straight line, its front one long slope that never stops widening
BACK, ROOT, GROWTH = -0.36, 0.66, 0.50
START, END = -1.24, -5.16
LENGTH = START - END
w.block("Slab", (ROOT, 0.20, LENGTH), (BACK + ROOT / 2, 0, (START + END) / 2), IRON)
w.wedge("Slope", (0.20, GROWTH, LENGTH), (BACK + ROOT + GROWTH / 2, 0, (START + END) / 2), IRON, "Metal", flare_along_blade(1))
# One bright edge along the slope, with a single gap where a helmet won
angle = math.degrees(math.atan2(GROWTH, LENGTH))


def on_edge(z, out):
    return BACK + ROOT + GROWTH * (START - z) / LENGTH + out


for i, (a, b) in enumerate(((-1.26, -2.36), (-2.66, -5.18))):
    middle = (a + b) / 2
    w.block(f"Edge{i + 1}", (0.24, 0.12, (a - b) / math.cos(math.radians(angle))), (on_edge(middle, 0.07), 0, middle), EDGE, "Metal", turn("Y", -angle))
# The end: cut off square, with a beak that falls forward over the edge
w.wedge("Beak", (0.20, 1.33, 0.38), (BACK + 0.665, 0, -5.33), EDGE, "Metal", point_along_blade(-1))
# The weight: the last stud is twice as thick, clamped on with a bronze band
w.block("Weight", (0.86, 0.36, 0.96), (BACK + 0.31, 0, -4.58), IRON_DARK)
w.block("Clamp", (0.98, 0.42, 0.20), (BACK + 0.35, 0, -4.02), BRONZE)
for i, (x, z) in enumerate(((0.06, -4.32), (0.06, -4.86), (0.56, -4.32), (0.56, -4.86))):
    w.cylinder(f"Rivet{i + 1}", 0.44, 0.15, (BACK + x, 0, z), BRONZE, "Metal", AXIS_Y)

w.save()
