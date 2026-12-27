"""Daybreak (Longsword, Epic): the night ends in the hand and the day begins at the guard. A pommel like a waning moon, a grip of night blue, a sun of
eight rays for a guard, and a blade that light has split along its middle down to the point."""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..", "..")))
from mathutils import Vector  # noqa: E402
from weaponkit import AXIS_Y, AXIS_Z, Weapon, axes, point_along_blade  # noqa: E402

STEEL, EDGE = (186, 188, 196), (232, 230, 222)
GOLD, OLD_GOLD = (212, 176, 98), (150, 122, 70)
NIGHT, DEEP = (44, 42, 76), (28, 28, 50)
LIGHT, HEART, MOON = (255, 232, 160), (255, 246, 214), (214, 220, 232)
SUN = Vector((0, 0, -0.62))

w = Weapon("Daybreak")

# Night: the grip and the moon that goes down behind it
w.cylinder("Grip", 1.0, 0.27, (0, 0, 0.05), NIGHT, "Fabric", AXIS_Z)
for i, z in enumerate((-0.2, 0.3)):
    w.cylinder(f"GripRing{i + 1}", 0.07, 0.32, (0, 0, z), OLD_GOLD, "Metal", AXIS_Z)
w.cylinder("Collar", 0.12, 0.34, (0, 0, 0.6), OLD_GOLD, "Metal", AXIS_Z)
w.cylinder("Moon", 0.2, 0.6, (0, 0, 0.9), MOON, "Metal", AXIS_Y)
w.cylinder("MoonShade", 0.24, 0.44, (0, 0, 0.82), DEEP, "Metal", AXIS_Y)

# Dawn: the sun and its rays, the two long ones where the plain sword has its guard
w.cylinder("Sun", 0.34, 0.5, SUN, GOLD, "Metal", AXIS_Y)
w.cylinder("SunHeart", 0.4, 0.3, SUN, HEART, "Neon", AXIS_Y)
for name, degrees, reach, wide, thick in (("Side", 90, 0.92, 0.2, 0.2), ("Fore", 48, 0.72, 0.18, 0.17), ("Back", 138, 0.52, 0.16, 0.17)):
    a = math.radians(degrees)
    way = Vector((math.sin(a), 0, -math.cos(a)))
    inner = 0.2
    for side, sign in (("Right", 1), ("Left", -1)):
        out = Vector((way.x * sign, 0, way.z))
        # A wedge whose point looks outwards (-Z of the part) and whose straight side looks to the hand.
        across = Vector((0, 1, 0)).cross(out) * sign
        w.wedge(f"Ray{name}{side}", (thick, wide, reach - inner), SUN + out * (inner + reach) / 2, GOLD, "Metal", axes(right=across.cross(-out), up=across))
w.wedge("RayUpRight", (0.26, 0.12, 0.62), SUN + Vector((0.06, 0, -0.51)), GOLD, "Metal", point_along_blade(1))
w.wedge("RayUpLeft", (0.26, 0.12, 0.62), SUN + Vector((-0.06, 0, -0.51)), GOLD, "Metal", point_along_blade(-1))

# Day: two halves of a blade and the light between them
w.block("Root", (0.552, 0.2, 0.42), (0, 0, -0.93), STEEL)
w.block("Light", (0.14, 0.11, 2.32), (0, 0, -2.26), LIGHT, "Neon")
w.block("LightTip", (0.09, 0.11, 0.56), (0, 0, -3.68), LIGHT, "Neon")
for side, sign in (("Right", 1), ("Left", -1)):
    w.block(f"Lip{side}", (0.05, 0.2, 2.29), (sign * 0.09, 0, -2.275), GOLD)
    w.block(f"Half{side}", (0.09, 0.18, 2.29), (sign * 0.16, 0, -2.275), STEEL)
    w.block(f"Edge{side}", (0.095, 0.13, 2.29), (sign * 0.2525, 0, -2.275), EDGE)
    w.wedge(f"Point{side}", (0.13, 0.245, 0.66), (sign * 0.1675, 0, -3.75), EDGE, "Metal", point_along_blade(sign))

w.save()
