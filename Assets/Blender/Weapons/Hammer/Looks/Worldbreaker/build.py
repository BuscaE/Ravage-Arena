"""Worldbreaker (Hammer, Epic): four claws hold a small dark world, and it is about to burst: green light stands in its cracks. The claw at the other end
of the haft is still empty."""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..", "..")))
from weaponkit import AXIS_X, AXIS_Y, AXIS_Z, Weapon, axes, point_along_blade, turn, v  # noqa: E402

CLAW, KNUCKLE = (184, 188, 186), (84, 90, 94)
ROCK, CRUST, NIGHT = (46, 52, 57), (62, 69, 73), (16, 19, 22)
GREEN = (110, 255, 160)
HAFT, STRAP = (54, 56, 64), (34, 40, 42)
HEAD, MIDDLE = -3.0, 0.32

w = Weapon("Worldbreaker")

w.cylinder("Haft", 4.6, 0.3, (0, 0, -0.65), HAFT, "Metal", AXIS_Z)
w.cylinder("Grip", 0.92, 0.36, (0, 0, -0.01), STRAP, "Leather", AXIS_Z)

# The world. What hits beside it is the night between it and the claws
w.block("Night", (1.72, 0.74, 0.8), (0.28, 0, HEAD), NIGHT, "SmoothPlastic")
w.cylinder("World", 1.12, 1.0, (MIDDLE, 0, HEAD), ROCK, "Slate", AXIS_Y)
w.cylinder("WorldFront", 1.0, 0.72, (0.71, 0, HEAD), ROCK, "Slate", AXIS_X)

# Its crust has broken into plates, and between them the light shows. No part is a crack: the light lies under the plates, so the cracks open as soon
# as the plates move apart
LEAN = turn("Y", 24)
w.block("Glow", (0.84, 1.2, 0.72), (MIDDLE, 0, HEAD), GREEN, "Neon", LEAN)
for i, (x0, x1, z0, z1, askew, high, color) in enumerate(((-0.44, -0.04, 0.08, 0.37, 3, 1.3, CRUST), (0.04, 0.43, 0.06, 0.38, -4, 1.25, ROCK),
                                                         (-0.43, -0.2, -0.36, 0.01, -4, 1.24, ROCK), (-0.12, 0.19, -0.38, -0.02, 3, 1.32, CRUST),
                                                         (0.27, 0.44, -0.35, -0.03, -5, 1.27, ROCK))):
    w.block(f"Plate{i + 1}", (x1 - x0, high, z1 - z0), v(MIDDLE, 0, HEAD) + LEAN @ v((x0 + x1) / 2, 0, (z0 + z1) / 2), color, "Slate", LEAN @ turn("Y", askew))
w.block("Crack", (0.56, 0.06, 0.62), (0.94, 0.03, HEAD), GREEN, "Neon", turn("X", 28))

# Four claws from one wrist: along the edges, their tips bent before the world
w.block("Wrist", (0.36, 0.7, 0.612), (-0.73, 0, HEAD), KNUCKLE)
w.block("Palm", (0.34, 1.08, 0.9216), (-0.42, 0, HEAD), KNUCKLE)
for up, high in (("Far", -1), ("Near", 1)):
    for name, side in (("Right", 1), ("Left", -1)):
        w.wedge(f"Claw{up}{name}", (0.2, 0.36, 1.38), (0.45, side * 0.46, HEAD + high * 0.3448), CLAW, "Metal", axes(right=(0, high, 0), up=(0, 0, -high)))
        w.wedge(f"Tip{up}{name}", (0.21, 0.34, 0.42), (1.03, side * 0.46, HEAD + high * 0.3148), CLAW, "Metal", axes(right=(0, high, 0), up=(-1, 0, 0)))
for name, side in (("High", -1), ("Low", 1)):
    w.wedge(f"Spur{name}", (0.3, 0.268, 1.0), (-1.396, 0, HEAD + side * 0.134), CLAW, "Metal", axes(right=(0, side, 0), up=(0, 0, side)))
for name, side in (("Right", 1), ("Left", -1)):
    w.wedge(f"Horn{name}", (0.26, 0.19, 0.7), (side * 0.095, 0, HEAD - 0.79), CLAW, "Metal", point_along_blade(side))

# Two talons that hold on to the haft, and at its other end the claw that has nothing to hold
for name, side in (("Right", 1), ("Left", -1)):
    w.wedge(f"Talon{name}", (0.22, 0.32, 0.92), (side * 0.3, 0, -2.16), CLAW, "Metal", axes(right=(0, side, 0), up=(side, 0, 0)))
    w.wedge(f"End{name}", (0.26, 0.3, 0.74), (side * 0.3, 0, 1.9), CLAW, "Metal", turn("Y", side * 14) @ axes(right=(0, side, 0), up=(side, 0, 0)))

w.save()
