"""CrimsonEdge (Katana, Basic): a duellist's sword. No round guard; a bow of black iron runs from the collar before the knuckles to the pommel, with
the air to be seen between. Blade and grip in one coat of dark red lacquer, only the edge is bare."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path[:0] = [os.path.normpath(os.path.join(HERE, "..", "..")), os.path.normpath(os.path.join(HERE, "..", "..", ".."))]
from curve import BODY, OFFSET, TIP, segment  # noqa: E402
from weaponkit import AXIS_Z, Weapon, axes, point_along_blade, turn, v  # noqa: E402

RED, DEEP, PALE = (76, 10, 40), (46, 10, 26), (206, 198, 192)
IRON, WORN = (40, 38, 44), (112, 110, 114)
PARTS = 3

w = Weapon("CrimsonEdge")

for i in range(PARTS):
    mid, rot, length, right = segment(BODY * i / PARTS, BODY * (i + 1) / PARTS)
    w.block(f"Blade{i + 1}", (0.18, 0.16, length + 0.02), mid - right * 0.08, RED, "SmoothPlastic", rot)
    w.block(f"Edge{i + 1}", (0.18, 0.1, length + 0.02), mid + right * 0.083, PALE, "Metal", rot)
for name, width, thickness, shift, length, color, material in (("Point", 0.343, 0.1, 0.0015, TIP, PALE, "Metal"),
                                                               ("PointSpine", 0.18, 0.16, -0.08, TIP * 0.8, RED, "SmoothPlastic")):
    mid, rot, chord, right = segment(BODY, BODY + length)
    w.wedge(name, (thickness, width, chord), mid + right * shift, color, material, rot @ point_along_blade(1))


def bar(name, a, b, wide, thick, color):
    a, b = v(*a), v(*b)
    back = (b - a).normalized()
    w.block(name, (wide, thick, (b - a).length), (a + b) / 2, color, "Metal", axes(right=v(0, 1, 0).cross(back), up=(0, 1, 0)))


# Collar and bow
w.block("Collar", (0.38, 0.24, 0.2), (OFFSET, 0, -0.62), IRON)
w.block("Guard", (0.56, 0.42, 0.16), (0.02, 0, -0.44), IRON)
bar("BowFront", (0.2, 0, -0.44), (0.5, 0, -0.38), 0.15, 0.3, IRON)
bar("BowCorner", (0.47, 0, -0.42), (0.6, 0, -0.16), 0.12, 0.26, IRON)
bar("Bow", (0.59, 0, -0.2), (0.57, 0, 0.72), 0.1, 0.2, IRON)
bar("BowBend", (0.575, 0, 0.68), (0.42, 0, 1.06), 0.1, 0.18, IRON)
bar("BowRear", (0.44, 0, 1.03), (0.08, 0, 1.28), 0.1, 0.18, IRON)
w.wedge("Spur", (0.24, 0.22, 0.3), (-0.4, 0, -0.45), IRON, "Metal", axes(right=(0, -1, 0), up=(0, 0, -1)))

# Grip and pommel
w.cylinder("Grip", 1.6, 0.29, (0, 0, 0.44), RED, "SmoothPlastic", AXIS_Z)
for i, z in enumerate((-0.2, 0.16, 0.52, 0.88)):
    w.cylinder(f"Turn{i + 1}", 0.1, 0.33, (0, 0, z), DEEP, "Fabric", turn("Y", 14) @ AXIS_Z)
w.cylinder("Pommel", 0.2, 0.4, (0, 0, 1.24), IRON, "Metal", AXIS_Z)
w.cylinder("PommelNut", 0.1, 0.22, (0, 0, 1.38), WORN, "Metal", AXIS_Z)

w.save()
