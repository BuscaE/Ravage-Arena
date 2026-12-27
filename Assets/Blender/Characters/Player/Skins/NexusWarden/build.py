"""NexusWarden (Basic, Nexus): guards a throne that nobody sits on. Grey-white ceramic over a dark suit, a visor in one piece with a thin line to see
through, the back of a throne behind the head, shoulders like walls. Everything stands straight; nothing hangs, nothing is worn out."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..", "..", "..", "Framework")))
from dresskit import Skin, turn  # noqa: E402

s = Skin("NexusWarden")
s.paint("ceramic", (170, 177, 186), "SmoothPlastic")
s.paint("edge", (194, 200, 207), "SmoothPlastic")
s.paint("grey", (112, 120, 132), "SmoothPlastic")
s.paint("suit", (44, 48, 58), "Fabric")
s.paint("seam", (28, 30, 38), "SmoothPlastic")
s.paint("line", (96, 168, 184), "SmoothPlastic")  # the only colour, and only as one line: down the back, down the chest
both = dict(mirror=True)

# Head: closed all round. The slit runs from ear to ear.
s.fill("ceramic", "Head")
s.fill("grey", "Head", y=(24, 25))
s.fill("seam", "Head", y=(26, 27), z=(1, 5))
s.fill("line", "Head", x=(9, 10), y=(24, 30), z=(6, 7))
s.fill("suit", "Neck")

# Trunk: dark, with the plate of the chest in front.
s.fill("suit", ("Torso", "Pelvis"))
s.fill("ceramic", "Torso", x=(5, 14), y=(18, 22), z=(0, 1))
s.fill("edge", "Torso", x=(5, 14), y=(21, 22), z=(0, 1))
s.fill("line", "Torso", x=(9, 10), y=(18, 22), z=(0, 1))
s.fill("grey", "Pelvis", y=(15, 16))

# Arms: ceramic with dark joints.
s.fill("suit", ("LeftUpperArm", "LeftForearm", "LeftHand"), **both)
s.fill("ceramic", "LeftUpperArm", y=(19, 24), **both)
s.fill("ceramic", "LeftForearm", y=(14, 16), **both)
s.fill("grey", "LeftHand", y=(12, 14), **both)

# Legs: the same.
s.fill("suit", ("LeftThigh", "LeftShin"), **both)
s.fill("ceramic", "LeftThigh", y=(9, 13), z=(0, 5), **both)
s.fill("ceramic", "LeftShin", y=(2, 7), **both)
s.fill("grey", "LeftShin", y=(2, 3), **both)
s.fill("grey", "LeftFoot", **both)

s.block("VisorTop", "Head", (4.7, 2.7, 0.6), (9.5, 28.5, 0.75), "edge")
s.block("VisorLow", "Head", (4.7, 1.7, 0.6), (9.5, 25.1, 0.75), "edge")

# What is known in black: the back of the throne that nobody sits on, a slab upright behind the head and cut off straight. (A step at its top looked
# like a chimney or like the Raider's hood; an empty frame looked like the handle of a bucket.) The halves meet under the middle and lie on its cells
# too: a blow at the side breaks off that half, one in the middle takes all of it.
WIDE, LOW, TOP = 5.2, 26.9, 33.3
s.block("Throne", "Head", (WIDE / 2, TOP - LOW, 0.7), (9.5 - WIDE / 4, (TOP + LOW) / 2, 7.42), "ceramic", kind="crest", **both)
s.block("ThroneMid", "Head", (3.1, TOP - LOW + 0.1, 0.8), (9.5, (TOP + LOW) / 2 + 0.1, 7.5), "edge", kind="crest")
s.block("ThroneLine", "Head", (0.7, TOP - LOW + 0.3, 0.26), (9.5, (TOP + LOW) / 2 + 0.05, 7.87), "line", over="ThroneMid", kind="crest")

# Shoulders: a lid, and at its end a wall that stands up to the chin.
s.block("Lid", "LeftUpperArm", (4.4, 0.7, 4.9), (1.85, 23.95, 4), "ceramic", **both)
s.block("Wall", "LeftUpperArm", (0.9, 4.5, 4.6), (-0.35, 22.35, 4), "edge", near=0.9, **both)

# The back: one slab in three parts, straight as a door, with the line down its middle.
for k, (y, high) in enumerate(((17.45, 2.7), (20.35, 2.7), (23.25, 2.7))):
    s.block(f"Slab{k + 1}", "Torso", (5.0, high, 0.8), (9.5, y, 7.42), "ceramic" if k < 2 else "edge", kind="cloth")
    s.block(f"SlabLine{k + 1}", "Torso", (0.7, high - 0.1, 0.3), (9.5, y, 7.86), "line", over=f"Slab{k + 1}", kind="cloth")

# Two plates behind the thighs, cut straight.
s.block("Skirt", "LeftThigh", (3.6, 4.2, 0.6), (6.8, 10.85, 7.35), "ceramic", kind="cloth", **both)
s.block("SkirtHem", "LeftThigh", (3.7, 0.8, 0.74), (6.8, 8.95, 7.38), "grey", over="LeftSkirt", kind="cloth", **both)

s.finish()
