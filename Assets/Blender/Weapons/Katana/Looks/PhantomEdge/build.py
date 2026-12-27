"""PhantomEdge (Katana, Epic): smoke in glass. A pane as pale as ice is the whole blade, and in it stands dark smoke between two thin violet lines; at the
guard somebody without a face wears a hood, and where a sword has its pommel this one goes out like a candle."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path[:0] = [os.path.normpath(os.path.join(HERE, "..", "..")), os.path.normpath(os.path.join(HERE, "..", "..", ".."))]
from curve import BODY, TIP, segment  # noqa: E402
from weaponkit import AXIS_Z, Weapon, axes, flare_along_blade, point_along_blade, turn, v  # noqa: E402

GLASS, SMOKE, HAZE = (186, 190, 216), (46, 42, 66), (92, 88, 122)
VIOLET = (168, 110, 255)
CLOAK, FOLD, GRIP = (38, 34, 54), (62, 56, 86), (28, 26, 38)
PARTS = 3

w = Weapon("PhantomEdge")

# The blade in layers: the pane, the light, the smoke. The light is as good as covered, only its two rims show.
for i in range(PARTS):
    mid, rot, length, right = segment(BODY * i / PARTS, BODY * (i + 1) / PARTS)
    w.block(f"Pane{i + 1}", (0.345, 0.1, length + 0.02), mid + right * 0.0015, GLASS, "Glass", rot)
    w.block(f"Line{i + 1}", (0.21, 0.124, length + 0.012), mid - right * 0.03, VIOLET, "Neon", rot)
    w.block(f"Smoke{i + 1}", (0.146, 0.148, length + 0.016), mid - right * 0.03, SMOKE, "SmoothPlastic", rot)
for name, width, thickness, shift, length, color, material in (("Point", 0.343, 0.1, 0.0015, TIP, GLASS, "Glass"), ("PointLine", 0.21, 0.124, -0.03, TIP * 0.72, VIOLET, "Neon"),
                                                               ("PointSmoke", 0.146, 0.148, -0.03, TIP * 0.5, SMOKE, "SmoothPlastic")):
    mid, rot, chord, right = segment(BODY, BODY + length)
    w.wedge(name, (thickness, width, chord), mid + right * shift, color, material, rot @ point_along_blade(1))
# In the smoke one paler ribbon that winds from the hood to the point
for i in range(3):
    mid, rot, length, right = segment(0.2 + 0.78 * i, 0.98 + 0.78 * i)
    w.block(f"Curl{i + 1}", (0.05, 0.156 + 0.004 * (i % 2), length), mid - right * 0.03, HAZE, "SmoothPlastic", rot @ turn("Y", -5 if i % 2 else 5))
# Wisps that leave the back of the blade towards the hand
for i, s in enumerate((1.0, 1.75, 2.45)):
    mid, rot, _, right = segment(s - 0.05, s + 0.05)
    w.wedge(f"Wisp{i + 1}", (0.09, 0.085, 0.34), mid - right * 0.213, GLASS, "Glass", rot @ axes(right=(0, -1, 0), up=(-1, 0, 0)))

# The hood: narrow at the hand, open towards the blade, its corners hang down along it. In the opening there is no face, only the light
MIDDLE = 0.02
w.block("Hood", (0.38, 0.44, 0.46), (MIDDLE, 0, -0.59), CLOAK, "Fabric")
w.block("Void", (0.62, 0.3, 0.1), (MIDDLE, 0, -0.84), GRIP, "SmoothPlastic")
w.block("Light", (0.54, 0.22, 0.05), (MIDDLE, 0, -0.9), VIOLET, "Neon")
for name, side in (("Right", 1), ("Left", -1)):
    w.wedge(f"Fold{name}", (0.4, 0.24, 0.44), (MIDDLE + side * 0.31, 0, -0.6), FOLD, "Fabric", flare_along_blade(side))
    w.wedge(f"Corner{name}", (0.36, 0.14, 0.26), (MIDDLE + side * 0.36, 0, -0.93), FOLD, "Fabric", point_along_blade(-side))


def lean(z0, x0, z1, x1):
    """Middle, rotation and length of a piece from one spot to the next, its -Z looking at the second."""
    a, b = v(x0, 0, z0), v(x1, 0, z1)
    back = (a - b).normalized()
    return (a + b) / 2, axes(right=v(0, 1, 0).cross(back), up=(0, 1, 0)), (a - b).length


# The grip, a last glimmer, and the smoke of what was a pommel
w.cylinder("Grip", 1.2, 0.28, (0, 0, 0.22), GRIP, "Leather", AXIS_Z)
w.cylinder("Ember", 0.05, 0.25, (0, 0, 0.84), VIOLET, "Neon", AXIS_Z)
for name, spots, wide, thick, color in (("Smoke1", (0.86, 0, 1.08, -0.08), 0.25, 0.24, CLOAK), ("Smoke2", (1.04, -0.08, 1.3, 0.03), 0.19, 0.18, FOLD)):
    mid, rot, length = lean(*spots)
    w.block(name, (wide, thick, length), mid, color, "SmoothPlastic", rot)
mid, rot, length = lean(1.26, 0.03, 1.52, -0.06)
w.wedge("Smoke3", (0.12, 0.14, length), mid, HAZE, "SmoothPlastic", rot @ turn("Z", 90))

w.save()
