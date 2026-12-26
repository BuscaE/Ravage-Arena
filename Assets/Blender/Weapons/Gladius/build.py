"""Gladius: a short, broad leaf blade that swells before its long point, a bronze spine, a turned bone grip and a ball pommel."""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))))
from weaponkit import AXIS_Y, AXIS_Z, Weapon, flare_along_blade, point_along_blade

STEEL, EDGE = (164, 170, 178), (226, 229, 232)
BRONZE, BRONZE_DARK = (190, 124, 62), (122, 76, 42)
BONE, BONE_DARK = (226, 210, 176), (164, 140, 104)

w = Weapon("Gladius")

# Grip turned from bone, with finger grooves; a heavy ball behind it
w.cylinder("Grip", 0.86, 0.27, (0, 0, 0.02), BONE, "SmoothPlastic", AXIS_Z)
for i, z in enumerate((-0.24, 0.02, 0.28)):
    w.cylinder(f"Groove{i + 1}", 0.09, 0.32, (0, 0, z), BONE_DARK, "SmoothPlastic", AXIS_Z)
w.cylinder("PommelNeck", 0.10, 0.36, (0, 0, 0.48), BRONZE_DARK, "Metal", AXIS_Z)
w.cylinder("PommelBall", 0.40, 0.50, (0, 0, 0.75), BRONZE, "Metal", AXIS_Y)
w.cylinder("PommelBand", 0.50, 0.40, (0, 0, 0.75), BRONZE, "Metal", AXIS_Z)
w.cylinder("PommelStud", 0.12, 0.18, (0, 0, 1.04), BRONZE_DARK, "Metal", AXIS_Z)

# A cup of a guard: no arms, so that it is never taken for the longsword
w.block("Guard", (0.92, 0.44, 0.17), (0, 0, -0.50), BRONZE)
w.block("GuardLip", (0.66, 0.34, 0.12), (0, 0, -0.63), BRONZE_DARK)

# Blade: waist, swell, belly, point. The spine runs through and stands proud of the flat.
WAIST, BELLY = 0.25, 0.36  # half widths
w.block("Spine", (0.13, 0.20, 2.05), (0, 0, -1.70), BRONZE)
for name, side in (("Right", 1), ("Left", -1)):
    w.block(f"Waist{name}", (WAIST, 0.14, 0.70), (side * WAIST / 2, 0, -1.03), STEEL)
    w.block(f"Belly{name}", (WAIST, 0.14, 1.02), (side * WAIST / 2, 0, -1.88), STEEL)
    w.wedge(f"Swell{name}", (0.11, BELLY - WAIST, 0.50), (side * (WAIST + BELLY) / 2, 0, -1.50), EDGE, "Metal", flare_along_blade(side))
    w.block(f"Edge{name}", (BELLY - WAIST, 0.11, 0.64), (side * (WAIST + BELLY) / 2, 0, -2.07), EDGE)
    w.wedge(f"Point{name}", (0.14, BELLY, 0.81), (side * BELLY / 2, 0, -2.795), EDGE, "Metal", point_along_blade(side))

w.save()
