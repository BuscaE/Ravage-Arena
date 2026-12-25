"""War hammer: crowned striking face, back spike, top spike, langets and a long haft with two wrapped grips."""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))))
from weaponkit import AXIS_Y, AXIS_Z, Weapon, axes, point_along_blade

IRON, IRON_DARK, STEEL = (104, 108, 120), (64, 66, 76), (186, 190, 198)
BRASS = (178, 138, 66)
WOOD, LEATHER = (108, 74, 46), (62, 34, 26)

HEAD = -3.0  # z of the head's middle
BULK = 1.28  # everything on the head, about its middle: it has to look heavy next to a 6 stud fighter from 40 studs

w = Weapon("Hammer")

w.cylinder("Haft", 4.75, 0.30, (0, 0, -0.675), WOOD, "Wood", AXIS_Z)
w.cylinder("GripFront", 0.92, 0.36, (0, 0, -0.01), LEATHER, "Fabric", AXIS_Z)
w.cylinder("GripRear", 0.80, 0.36, (0, 0, 1.22), LEATHER, "Fabric", AXIS_Z)
for i, z in enumerate((-0.50, 0.48, 0.79, 1.65)):
    w.cylinder(f"Ferrule{i + 1}", 0.08, 0.40, (0, 0, z), BRASS, "Metal", AXIS_Z)
w.cylinder("PommelCap", 0.20, 0.50, (0, 0, 1.79), IRON, "Metal", AXIS_Z)
w.cylinder("PommelSpike", 0.24, 0.22, (0, 0, 1.99), IRON_DARK, "Metal", AXIS_Z)

# Head: the striking face leads at +X
w.block("HeadCore", (0.90, 0.80, 0.72), (0, 0, HEAD), IRON)
w.block("FaceNeck", (0.22, 0.66, 0.58), (0.54, 0, HEAD), IRON_DARK)
w.block("Face", (0.26, 0.90, 0.82), (0.76, 0, HEAD), STEEL)
for i, (y, z) in enumerate(((-0.22, -0.20), (0.22, -0.20), (-0.22, 0.20), (0.22, 0.20))):
    w.block(f"Crown{i + 1}", (0.13, 0.30, 0.27), (0.94, y, HEAD + z), STEEL)
w.block("Band", (0.15, 0.85, 0.77), (0.30, 0, HEAD), BRASS)

w.cylinder("Seal", 0.86, 0.40, (-0.08, 0, HEAD), BRASS, "Metal", AXIS_Y)

# Back spike
w.block("SpikeNeck", (0.28, 0.50, 0.48), (-0.57, 0, HEAD), IRON_DARK)
for name, side in (("High", -1), ("Low", 1)):
    w.wedge(f"Spike{name}", (0.30, 0.21, 0.78), (-1.09, 0, HEAD + side * 0.105), STEEL, "Metal",
            axes(right=(0, side, 0), up=(0, 0, side)))

# Top spike
for name, side in (("Right", 1), ("Left", -1)):
    w.wedge(f"TopSpike{name}", (0.24, 0.15, 0.56), (side * 0.075, 0, HEAD - 0.63), STEEL, "Metal", point_along_blade(side))

# Langets riveted down the haft
for name, side in (("Top", 1), ("Bottom", -1)):
    w.block(f"Langet{name}", (0.17, 0.07, 1.20), (0, side * 0.17, HEAD + 0.93), IRON)
for i, z in enumerate((HEAD + 0.75, HEAD + 1.30)):
    w.cylinder(f"Rivet{i + 1}", 0.45, 0.10, (0, 0, z), BRASS, "Metal", AXIS_Y)

for o in list(__import__("bpy").context.scene.collection.objects):
    if o.name.startswith(("Head", "Face", "Crown", "Band", "Seal", "Spike", "TopSpike")):
        w.enlarge(o, BULK, (0, 0, HEAD))

w.save()
