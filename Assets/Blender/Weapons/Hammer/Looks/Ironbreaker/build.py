"""Ironbreaker (Hammer, Basic): somebody tore an anvil from its block and put it on a haft. Horn behind, bright worn face before, a chisel still in its
hole, waist and foot towards the hand; round the haft the chain by which it was held."""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..", "..")))
from weaponkit import AXIS_Z, Weapon, axes, point_along_blade, turn, v  # noqa: E402

IRON, DARK, FACE, HOLLOW = (92, 96, 104), (44, 45, 52), (160, 164, 170), (30, 31, 37)
CHAIN, ASH, STRAP = (122, 124, 130), (96, 78, 58), (52, 42, 38)
HEAD = -3.0

w = Weapon("Ironbreaker")

w.cylinder("Haft", 4.6, 0.3, (0, 0, -0.6), ASH, "Wood", AXIS_Z)
w.cylinder("GripFront", 0.92, 0.36, (0, 0, -0.01), STRAP, "Leather", AXIS_Z)
w.cylinder("GripRear", 0.72, 0.36, (0, 0, 1.24), STRAP, "Leather", AXIS_Z)
w.cylinder("Shoe", 0.36, 0.44, (0, 0, 1.78), DARK, "Metal", AXIS_Z)

# The anvil stands on the haft: foot towards the hand, waist, face away from it, heel in front. All that hits is filled, so the hollows beside the
# waist are a core that lies deeper and is almost black.
w.block("Core", (1.77, 0.76, 0.8), (0.305, 0, HEAD), HOLLOW)
w.block("Top", (1.72, 1.12, 0.48), (0.26, 0, HEAD - 0.2208), IRON)
w.block("Face", (1.42, 1.16, 0.12), (0.48, 0, HEAD - 0.4648), FACE)
w.block("Heel", (0.12, 1.19, 0.5), (1.15, 0, HEAD - 0.24), FACE)
w.block("Waist", (0.66, 1.0, 0.42), (0.16, 0, HEAD + 0.2), IRON)
w.block("Foot", (1.72, 1.14, 0.2), (0.16, 0, HEAD + 0.5), IRON)

# The horn, eight-sided
w.block("HornRoot", (0.36, 0.7, 0.612), (-0.73, 0, HEAD), IRON)
for name, side in (("High", -1), ("Low", 1)):
    w.wedge(f"Horn{name}", (0.26, 0.268, 1.0), (-1.396, 0, HEAD + side * 0.134), IRON, "Metal", axes(right=(0, side, 0), up=(0, 0, side)))
    w.wedge(f"Horn{'Right' if side > 0 else 'Left'}", (0.28, 0.28, 0.54), (-1.16, side * 0.14, HEAD), IRON, "Metal", axes(right=(0, 0, -side), up=(0, side, 0)))

# The chisel in the hole of the face
w.block("ChiselFoot", (0.4, 0.34, 0.16), (0, 0, HEAD - 0.56), DARK)
for name, side in (("Right", 1), ("Left", -1)):
    w.wedge(f"Chisel{name}", (0.24, 0.17, 0.62), (side * 0.085, 0, HEAD - 0.83), FACE, "Metal", point_along_blade(side))

# The chain, twice round the haft: links lying flat (with the wood seen through them) and links on edge
for i in range(7):
    angle, z = math.radians(20 + 78 * i), -2.16 + 0.215 * i
    out = v(math.sin(angle), math.cos(angle), 0)
    path = (v(math.cos(angle), -math.sin(angle), 0) * 0.27 + v(0, 0, 0.215)).normalized()
    if i % 2:
        w.block(f"Link{i + 1}", (0.17, 0.07, 0.4), out * 0.215 + v(0, 0, z), CHAIN, "Metal", axes(right=path.cross(out.cross(path)) * -1, up=out.cross(path) * -1))
    else:
        w.block(f"Link{i + 1}", (0.22, 0.08, 0.38), out * 0.2 + v(0, 0, z), CHAIN, "Metal", axes(right=out.cross(path), up=out))
        w.block(f"Eye{i + 1}", (0.08, 0.1, 0.2), out * 0.2 + v(0, 0, z), DARK, "Metal", axes(right=out.cross(path), up=out))

w.save()
