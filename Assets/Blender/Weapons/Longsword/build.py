"""Longsword: fullered blade with a midrib towards the tapered point, swept crossguard, wrapped grip, wheel pommel."""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))))
from weaponkit import AXIS_Y, AXIS_Z, Weapon, point_along_blade, turn

STEEL, EDGE, FULLER = (176, 184, 196), (222, 227, 234), (112, 120, 134)
BRASS, BRASS_DARK = (184, 144, 70), (128, 96, 46)
LEATHER, CORD = (58, 34, 26), (112, 70, 42)

w = Weapon("Longsword")

# Grip and pommel
w.cylinder("GripCore", 1.0, 0.26, (0, 0, 0.05), LEATHER, "Fabric", AXIS_Z)
for i, z in enumerate((-0.31, -0.13, 0.05, 0.23, 0.41)):
    w.cylinder(f"GripCord{i + 1}", 0.06, 0.31, (0, 0, z), CORD, "Fabric", AXIS_Z)
w.cylinder("PommelCollar", 0.11, 0.36, (0, 0, 0.59), BRASS_DARK, "Metal", AXIS_Z)
w.cylinder("PommelWheel", 0.24, 0.52, (0, 0, 0.88), BRASS, "Metal", AXIS_Y)
w.cylinder("PommelBoss", 0.32, 0.24, (0, 0, 0.88), BRASS_DARK, "Metal", AXIS_Y)
w.cylinder("PommelButton", 0.11, 0.16, (0, 0, 1.18), BRASS_DARK, "Metal", AXIS_Z)

# Crossguard, its arms bent towards the blade
w.block("GuardBlock", (0.38, 0.32, 0.27), (0, 0, -0.56), BRASS)
for name, side in (("Right", 1), ("Left", -1)):
    w.block(f"Quillon{name}", (0.56, 0.17, 0.16), (side * 0.44, 0, -0.60), BRASS, "Metal", turn("Y", side * 9))
    w.cylinder(f"QuillonEnd{name}", 0.21, 0.25, (side * 0.74, 0, -0.65), BRASS_DARK, "Metal", AXIS_Y)

w.cylinder("GuardGem", 0.37, 0.17, (0, 0, -0.56), (150, 34, 40), "Metal", AXIS_Y)

# Blade: ricasso, fuller between two bevels, then a midrib to the point
WIDE = 1.2  # broad, so that it is not taken for the katana at 40 studs
w.block("Ricasso", (0.46 * WIDE, 0.20, 0.46), (0, 0, -0.91), STEEL)
w.block("Fuller", (0.15 * WIDE, 0.10, 1.42), (0, 0, -1.84), FULLER)
for name, side in (("Right", 1), ("Left", -1)):
    w.block(f"Bevel{name}", (0.18 * WIDE, 0.18, 1.42), (side * 0.16 * WIDE, 0, -1.84), EDGE)
w.block("Midrib", (0.09 * WIDE, 0.19, 0.87), (0, 0, -2.98), STEEL)
for name, side in (("Right", 1), ("Left", -1)):
    w.block(f"Edge{name}", (0.20 * WIDE, 0.15, 0.87), (side * 0.14 * WIDE, 0, -2.98), EDGE)
for name, side in (("Right", 1), ("Left", -1)):
    w.wedge(f"Point{name}", (0.15, 0.24 * WIDE, 0.66), (side * 0.12 * WIDE, 0, -3.74), EDGE, "Metal", point_along_blade(side))

w.save()
