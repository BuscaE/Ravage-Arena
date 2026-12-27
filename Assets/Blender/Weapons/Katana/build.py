"""Katana: blade curved by short turned segments (spine and bright edge), slanted point, round guard, wrapped handle."""

import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
from curve import BODY, OFFSET, TIP, segment  # noqa: E402
from weaponkit import AXIS_Z, Weapon, point_along_blade, turn  # noqa: E402

SPINE, EDGE, LINE = (78, 88, 110), (232, 237, 242), (250, 250, 250)
IRON, GOLD = (44, 42, 46), (196, 158, 74)
ITO, SAME = (26, 24, 34), (226, 218, 196)

SEGMENTS = 7

w = Weapon("Katana")

for i in range(SEGMENTS):
    mid, rot, length, right = segment(BODY * i / SEGMENTS, BODY * (i + 1) / SEGMENTS)
    w.block(f"Spine{i + 1}", (0.22, 0.16, length + 0.02), mid - right * 0.06, SPINE, "Metal", rot)
    w.block(f"Edge{i + 1}", (0.13, 0.09, length + 0.02), mid + right * 0.108, EDGE, "Metal", rot)

# The point is one slanted face running from the spine's tip down to the edge.
for name, width, thickness, shift, length, color in (
    ("Kissaki", 0.343, 0.09, 0.0015, TIP, EDGE),
    ("KissakiSpine", 0.22, 0.16, -0.06, TIP * 0.7, SPINE),
):
    mid, rot, chord, right = segment(BODY, BODY + length)
    w.wedge(name, (thickness, width, chord), mid + right * shift, color, "Metal", rot @ point_along_blade(1))
mid, rot, _, right = segment(BODY - 0.01, BODY + 0.01)
w.block("Yokote", (0.30, 0.168, 0.028), mid - right * 0.015, LINE, "Metal", rot)

w.block("Habaki", (0.40, 0.21, 0.19), (OFFSET, 0, -0.565), GOLD)
w.cylinder("Seppa", 0.14, 0.48, (0, 0, -0.43), GOLD, "Metal", AXIS_Z)
w.cylinder("Tsuba", 0.09, 0.82, (0, 0, -0.43), IRON, "Metal", AXIS_Z)

# Handle for two hands: black cord with the pale ray skin showing through as diamonds
w.block("Tsuka", (0.26, 0.23, 1.52), (0, 0, 0.40), ITO, "Fabric")
for i in range(5):
    w.block(f"Diamond{i + 1}", (0.155, 0.245, 0.155), (0, 0, -0.13 + 0.27 * i), SAME, "Fabric", turn("Y", 45))
w.block("Fuchi", (0.30, 0.27, 0.12), (0, 0, -0.32), IRON)
w.block("Kashira", (0.30, 0.27, 0.16), (0, 0, 1.20), IRON)

w.save()
