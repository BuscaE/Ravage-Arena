"""WornWarrior (Longsword, Basic): has been through more hands than anybody counted. Broken once and clamped together again, nicks along both edges, one
arm of the guard bent, the other gone; the grip is wound with rags whose ends fly at the pommel."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..", "..")))
from weaponkit import AXIS_Y, AXIS_Z, Weapon, axes, point_along_blade, turn  # noqa: E402

BLADE, EDGE, SPENT, GAP = (122, 120, 116), (152, 150, 146), (104, 92, 80), (58, 54, 52)
IRON, RAG, SOILED, WOOD = (84, 80, 78), (166, 156, 132), (134, 124, 104), (72, 56, 46)

w = Weapon("WornWarrior")

# Hand: rags over wood, a knot, two ends
w.cylinder("Grip", 1.1, 0.25, (0, 0, 0.1), WOOD, "Wood", AXIS_Z)
for i, (z, thick, lean) in enumerate(((-0.3, 0.35, 8), (-0.04, 0.39, -10), (0.22, 0.35, 9), (0.48, 0.38, -7))):
    w.cylinder(f"Rag{i + 1}", 0.24, thick, (0, 0, z), SOILED if i % 2 else RAG, "Fabric", turn("X", lean) @ AXIS_Z)
w.block("Knot", (0.4, 0.34, 0.3), (0.02, 0, 0.78), RAG, "Fabric", turn("Y", 28) @ turn("Z", 12))
w.block("RagEnd1", (0.2, 0.05, 0.68), (-0.27, 0.02, 1.09), RAG, "Fabric", turn("Y", -36))
w.block("RagEnd2", (0.17, 0.05, 0.52), (0.2, -0.03, 1.15), SOILED, "Fabric", turn("Y", 22))

# The guard: the right arm bent to the hand by a blow, of the left one a stump
w.block("Guard", (0.42, 0.34, 0.29), (0, 0, -0.57), IRON)
w.block("ArmRight", (0.5, 0.2, 0.19), (0.42, 0, -0.59), IRON)
w.block("ArmRightBent", (0.46, 0.18, 0.17), (0.83, 0, -0.45), IRON, "Metal", turn("Y", -35))
w.block("StumpLeft", (0.2, 0.2, 0.19), (-0.29, 0, -0.59), IRON)
w.wedge("StumpLeftBreak", (0.19, 0.18, 0.15), (-0.465, 0, -0.59), SPENT, "Metal", axes(right=(0, 1, 0), up=(0, 0, 1)))

# Two more turns of rag over the root of the blade, where the other hand takes it
w.block("RootRag1", (0.64, 0.28, 0.18), (0, 0, -0.83), RAG, "Fabric", turn("Y", 5))
w.block("RootRag2", (0.61, 0.25, 0.14), (0, 0, -0.99), SOILED, "Fabric", turn("Y", -6))

# The blade: a dull core that is as wide as what hits, and on it what is left of the edges
w.block("Blade", (0.492, 0.13, 2.76), (0, 0, -2.06), BLADE)
# Rust creeps out from under the rags and the clamp, where water stays; the crack still shows on both sides of the clamp
w.block("RustRoot", (0.3, 0.142, 0.5), (0.085, 0, -1.2), SPENT, "Metal", turn("Y", 7))
w.block("RustRootLong", (0.12, 0.148, 0.66), (0.14, 0, -1.42), SPENT, "Metal", turn("Y", -4))
w.block("RustClamp", (0.44, 0.142, 0.42), (-0.01, 0, -2.7), SPENT, "Metal", turn("Y", -9))
w.block("Crack", (0.045, 0.154, 0.74), (0.02, 0, -2.74), GAP, "Metal", turn("Y", 38))
# (piece: from, to, how far it still stands out, how much it leans)
for name, side, pieces in (("Right", 1, ((-1.08, -1.72, 0.292, 1), (-1.79, -2.66, 0.283, -1.2), (-2.86, -3.42, 0.288, 1.5))),
                           ("Left", -1, ((-1.08, -2.05, 0.284, 0.8), (-2.27, -2.66, 0.292, -2), (-2.82, -3.42, 0.28, 0.6)))):
    for i, (a, b, out, lean) in enumerate(pieces):
        w.block(f"Edge{name}{i + 1}", (0.09, 0.11, a - b), (side * out, 0, (a + b) / 2), EDGE, "Metal", turn("Y", lean))
w.wedge("PointRight", (0.12, 0.3, 0.6), (0.15, 0, -3.72), EDGE, "Metal", point_along_blade(1))
w.wedge("PointLeft", (0.12, 0.3, 0.57), (-0.15, 0, -3.705), EDGE, "Metal", point_along_blade(-1))

# Where it broke
w.block("Clamp", (0.72, 0.23, 0.2), (0, 0, -2.74), IRON, "Metal", turn("Y", 4))
w.cylinder("Rivet", 0.28, 0.13, (0, 0, -2.74), EDGE, "Metal", AXIS_Y)

w.save()
