"""Spear: a leaf head with two lugs on a long socket, an ash shaft gripped at a third of its length, an iron butt spike."""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))))
from weaponkit import AXIS_Z, Weapon, flare_along_blade, point_along_blade, turn

STEEL, EDGE, IRON = (158, 168, 180), (226, 231, 236), (82, 90, 104)
WOOD, GREEN, CORD = (128, 92, 60), (44, 96, 66), (214, 204, 178)

FRONT, BACK = -3.30, 1.95  # ends of the wood

w = Weapon("Spear")

w.cylinder("Shaft", BACK - FRONT, 0.23, (0, 0, (FRONT + BACK) / 2), WOOD, "Wood", AXIS_Z)
w.cylinder("Grip", 1.05, 0.29, (0, 0, 0), GREEN, "Fabric", AXIS_Z)
for i, z in enumerate((-0.56, 0.56)):
    w.cylinder(f"GripBand{i + 1}", 0.10, 0.34, (0, 0, z), CORD, "Fabric", AXIS_Z)
w.cylinder("Binding", 0.42, 0.31, (0, 0, -2.62), GREEN, "Fabric", AXIS_Z)
w.cylinder("BindingEnd", 0.10, 0.36, (0, 0, -2.38), CORD, "Fabric", AXIS_Z)

# Butt: a short square spike, the counterweight
w.cylinder("ButtSocket", 0.36, 0.32, (0, 0, 1.92), IRON, "Metal", AXIS_Z)
w.block("ButtSpike", (0.18, 0.18, 0.34), (0, 0, 2.24), STEEL, "Metal", turn("Z", 45))

# Socket, lugs, and a head as long as a dagger: the point is the whole weapon
w.cylinder("Socket", 0.80, 0.33, (0, 0, -3.20), IRON, "Metal", AXIS_Z)
w.cylinder("SocketRing", 0.11, 0.41, (0, 0, -2.88), STEEL, "Metal", AXIS_Z)
for name, side in (("Right", 1), ("Left", -1)):
    w.block(f"Lug{name}", (0.42, 0.17, 0.17), (side * 0.32, 0, -3.22), IRON, "Metal", turn("Y", side * 24))
HALF = 0.36
w.block("Midrib", (0.15, 0.22, 0.98), (0, 0, -3.95), IRON)
for name, side in (("Right", 1), ("Left", -1)):
    w.wedge(f"Shoulder{name}", (0.15, HALF, 0.36), (side * HALF / 2, 0, -3.66), STEEL, "Metal", flare_along_blade(side))
    w.block(f"Blade{name}", (HALF, 0.15, 0.30), (side * HALF / 2, 0, -3.99), EDGE)
    w.wedge(f"Point{name}", (0.15, HALF, 0.86), (side * HALF / 2, 0, -4.57), EDGE, "Metal", point_along_blade(side))

w.save()
