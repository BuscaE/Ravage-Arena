"""Gaoler (Basic, Underground): has the keys and never used them to open anything. The head sits in a cage of
its own, in a hood of sackcloth; a plum-coloured coat, round iron shoulders, and on the back, held by crossed chains, a key as long as the back is."""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..", "..", "..", "Framework")))
from mathutils import Vector  # noqa: E402
from dresskit import Skin, turn  # noqa: E402

s = Skin("Gaoler")
s.paint("sack", (146, 132, 106), "Fabric")
s.paint("coat", (92, 72, 96), "Fabric")
s.paint("hem", (58, 46, 64), "Fabric")
s.paint("strap", (68, 54, 48), "Leather")
s.paint("iron", (92, 98, 108), "Metal")
s.paint("bright", (152, 158, 166), "Metal")
s.paint("brass", (178, 140, 72), "Metal")
s.paint("dark", (26, 26, 31), "SmoothPlastic")
both = dict(mirror=True)

# Head: sackcloth, pale, so that the bars stand out before it; two holes to look through.
s.fill("sack", ("Head", "Neck"))
s.fill("dark", "Head", x=(8, 9), y=(26, 27), z=(1, 2), **both)
s.fill("iron", "Head", y=(24, 25))

# The coat, closed to the neck.
s.fill("coat", ("Torso", "Pelvis"))
s.fill("hem", "Torso", x=(9, 10), y=(16, 23), z=(0, 2))
s.fill("strap", "Pelvis", y=(14, 16))
s.fill("brass", "Pelvis", x=(8, 11), y=(14, 16), z=(0, 1))
s.fill("hem", "Torso", y=(22, 23))

# Sleeves, iron cuffs, gloves.
s.fill("coat", "LeftUpperArm", **both)
s.fill("hem", "LeftUpperArm", y=(17, 18), **both)
s.fill("coat", "LeftForearm", **both)
s.fill("iron", "LeftForearm", y=(14, 15), **both)
s.fill("strap", "LeftHand", **both)

# The skirts of the coat, boots.
s.fill("coat", "LeftThigh", **both)
s.fill("sack", "LeftThigh", y=(9, 10), z=(6, 7), **both)
s.fill("strap", ("LeftShin", "LeftFoot"), **both)
s.fill("coat", "LeftShin", y=(6, 9), **both)
s.fill("sack", "LeftShin", y=(6, 7), **both)
s.fill("iron", "LeftFoot", z=(0, 2), **both)

# The cage: six bars, a band, four bows that meet over the head with air under them, and the ring.
BAND, PEAK = 30.4, 33.0
for name, z in (("Bar", 0.65), ("BarBack", 7.35)):
    s.block(name, "Head", (0.5, 6.6, 0.5), (6.5, 27.3, z), "iron", kind="crest", near=0.8, **both)
s.block("BarNose", "Head", (0.5, 6.6, 0.5), (9.5, 27.3, 0.6), "iron", kind="crest", near=0.8)
s.block("BarNape", "Head", (0.5, 6.6, 0.5), (9.5, 27.3, 7.4), "iron", kind="crest", near=0.8)
s.block("BandFront", "Head", (6.7, 0.7, 0.66), (9.5, BAND, 0.65), "bright", over="BarNose", kind="crest")
s.block("BandBack", "Head", (6.7, 0.7, 0.66), (9.5, BAND, 7.35), "bright", over="BarNape", kind="crest")
s.block("BandSide", "Head", (0.62, 0.6, 6.0), (6.5, BAND, 4), "bright", over="LeftBarBack", kind="crest", **both)
for k, (x, z, over) in enumerate(((6.5, 0.7, "LeftBar"), (12.5, 0.7, "RightBar"), (6.5, 7.3, "LeftBarBack"), (12.5, 7.3, "RightBarBack"))):
    foot, peak = Vector((x, BAND + 0.2, z)), Vector((9.5, PEAK - 0.02 * k, 4))
    way = peak - foot
    lean = math.degrees(math.atan2(math.hypot(way.x, way.z), way.y))
    s.block(f"Bow{k + 1}", "Head", (0.42, way.length, 0.42), (foot + peak) / 2, "iron", turn("Y", math.degrees(math.atan2(way.x, way.z))) @ turn("X", lean), over=over, kind="crest")

# Shoulders: on each a round lid of iron that faces back, so that nobody else has this outline.
s.cylinder("Round", "LeftUpperArm", 0.6, 4.5, (1.3, 22.35, 6.42), "iron", turn("Y", 90), near=0.5, **both)

# The chains across the back, link by link, flat and on edge.
HUB = Vector((9.5, 19.1, 0))
for k, way in enumerate((40, 140, 220, 320)):
    for i, (far, size) in enumerate(((2.3, (1.9, 0.5, 0.62)), (4.05, (2.0, 1.15, 0.42)))):
        s.block(f"Link{2 * k + i + 1}", "Torso", size, HUB + turn("Z", way) @ Vector((far, 0, 7.24)), "bright", turn("Z", way))

# The key that hangs where they cross.
LEAN = turn("Z", 8)
def key(x, y, z):
    return Vector((9.5, 21.0, 0)) + LEAN @ Vector((x, y, z))
s.cylinder("KeyBow", "Torso", 0.6, 3.5, key(0, 0, 7.78), "brass", LEAN @ turn("Y", 90), kind="cloth", near=0.9)
s.cylinder("KeyHole", "Torso", 0.7, 1.7, key(0, 0, 7.8), "dark", LEAN @ turn("Y", 90), over="KeyBow", kind="cloth")
s.block("KeyStem", "Torso", (0.9, 4.7, 0.5), key(0, -3.6, 7.8), "brass", LEAN, kind="cloth", near=0.9)
for k, (y, long) in enumerate(((-5.3, 2.0), (-3.9, 1.5))):
    s.block(f"KeyBit{k + 1}", "Torso", (long, 0.8, 0.44), key(0.4 + long / 2, y, 7.8), "brass", LEAN, over="KeyStem", kind="cloth")

s.finish()
