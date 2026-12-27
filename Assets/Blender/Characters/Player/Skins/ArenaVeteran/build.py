"""ArenaVeteran (Basic, Underground): nothing fits, and everything has a story. A quarter of somebody's shield for a shoulder, one bandaged eye, an
olive sash, and along the belt the points of broken blades, one for every fight."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..", "..", "..", "Framework")))
from mathutils import Vector  # noqa: E402
from dresskit import Skin, turn  # noqa: E402

s = Skin("ArenaVeteran")
s.paint("hide", (76, 60, 48), "Leather")
s.paint("strap", (46, 37, 33), "Leather")
s.paint("olive", (108, 116, 66), "Fabric")
s.paint("moss", (74, 80, 48), "Fabric")
s.paint("bandage", (204, 197, 178), "Fabric")
s.paint("mail", (90, 96, 106), "Metal")
s.paint("iron", (62, 66, 74), "Metal")
s.paint("blade", (178, 182, 188), "Metal")
s.paint("faded", (82, 112, 120), "Wood")
s.paint("scuffed", (164, 158, 142), "Wood")
s.paint("grey", (148, 150, 154), "Fabric")
s.paint("skin", (100, 68, 52), "SmoothPlastic")
s.paint("eye", (24, 24, 28), "SmoothPlastic")

# Head: cropped grey hair, a bandage that comes down over one eye.
s.fill("grey", "Head")
s.fill("skin", "Head", y=(24, 27), z=(1, 5))
s.fill("skin", "Head", x=(7, 12), y=(24, 29), z=(1, 2))
s.fill("bandage", "Head", y=(27, 29), z=(2, 7))
s.fill("bandage", "Head", x=(8, 12), y=(28, 29), z=(1, 2))
s.fill("bandage", "Head", x=(9, 12), y=(27, 28), z=(1, 2))
s.fill("bandage", "Head", x=(10, 12), y=(25, 27), z=(1, 2))
s.fill("eye", "Head", x=(8, 9), y=(26, 27), z=(1, 2))
s.fill("skin", "Neck")

# Trunk: a jerkin, mended twice, a wide belt.
s.fill("hide", ("Torso", "Pelvis"))
s.fill("mail", "Torso", x=(5, 14), y=(18, 22), z=(0, 1))
s.fill("olive", "Torso", x=(10, 14), y=(20, 22), z=(0, 1))
s.fill("olive", "Torso", x=(7, 12), y=(18, 20), z=(0, 1))
s.fill("strap", "Torso", x=(5, 7), y=(18, 22), z=(0, 1))
s.fill("scuffed", "Torso", x=(6, 9), y=(16, 18), z=(6, 7))
s.fill("strap", "Pelvis", y=(14, 16))
s.fill("iron", "Pelvis", x=(8, 11), y=(14, 16), z=(0, 1))

# Arms: mail and a borrowed plate on the left, rags on the right.
s.fill("mail", "LeftUpperArm")
s.fill("iron", "LeftUpperArm", y=(21, 22))
s.fill("iron", "LeftUpperArm", y=(19, 20))
s.fill("strap", "LeftForearm")
s.fill("hide", "LeftHand")
s.fill("moss", "RightUpperArm")
s.fill("bandage", "RightUpperArm", y=(18, 19))
s.fill("skin", "RightUpperArm", y=(14, 18))
s.fill("bandage", "RightForearm")
s.fill("skin", "RightHand")
s.fill("bandage", "RightHand", y=(12, 14))

# Legs: one greave is left, the other shin is wrapped.
s.fill("moss", ("LeftThigh", "RightThigh"))
s.fill("hide", ("LeftShin", "LeftFoot", "RightShin", "RightFoot"))
s.fill("scuffed", "RightThigh", x=(10, 13), y=(9, 11), z=(5, 7))
s.fill("mail", "LeftShin", y=(2, 9), z=(0, 3))
s.fill("strap", "LeftShin", y=(6, 7), z=(3, 6))
s.fill("strap", "LeftShin", y=(3, 4), z=(3, 6))
s.fill("bandage", "RightShin", y=(3, 8))
s.fill("scuffed", "RightShin", y=(5, 6))
s.fill("strap", ("LeftFoot", "RightFoot"))

# Head: hair tied up that falls to the left, the ends of the bandage at the right.
s.cylinder("HairTie", "Head", 1.1, 1.7, (9.7, 30.4, 5.0), "strap", turn("Z", 90))
s.block("HairTail", "Head", (2.2, 2.2, 1.9), (9.5, 32.0, 5.05), "grey", turn("Z", 6), over="HairTie", kind="crest")
s.wedge("HairEnd", "Head", (1.6, 2.1, 3.3), (7.15, 31.65, 5.1), "grey", turn("Z", 14) @ turn("Y", 90), over="HairTie", kind="crest")
s.block("Knot", "Head", (1.5, 1.4, 0.8), (11.0, 28.4, 7.2), "bandage", turn("Z", 20))
s.block("BandageEnd1", "Head", (4.0, 1.15, 0.35), (13.3, 29.75, 7.35), "bandage", turn("Z", 26), over="Knot", kind="crest")
s.block("BandageEnd2", "Head", (3.0, 1.15, 0.35), (13.1, 28.65, 7.55), "scuffed", turn("Z", 2), over="Knot", kind="crest")

# On the left shoulder blade what was left of a round shield, broken along the grain: from behind it faces its owner in every pose.
HUB = Vector((6.1, 19.75, 0))
for k, (x, low, high, paint, over) in enumerate(((4.9, 16.7, 23.1, "scuffed", None), (3.2, 17.7, 22.1, "scuffed", "Plank1"), (6.7, 18.0, 23.4, "faded", None),
                                                 (8.5, 19.3, 23.0, "scuffed", None), (10.0, 20.7, 22.3, "scuffed", None))):
    s.block(f"Plank{k + 1}", "Torso", (1.72, high - low, 0.5), (x, (low + high) / 2, 7.45 + (0.05 if paint == "faded" else 0.025 * k)), paint, over=over, kind="cloth", near=0.9)
for k, (degrees, long, over) in enumerate(((66, 2.45, "Plank3"), (102, 2.45, "Plank3"), (138, 2.45, "Plank1"), (180, 4.0, "Plank2"), (219, 3.0, "Plank1"))):
    s.block(f"Rim{k + 1}", "Torso", (0.7, long, 0.6), HUB + turn("Z", degrees) @ Vector((3.35, 0, 7.62 + 0.03 * (k % 2))), "iron", turn("Z", degrees), over=over, kind="cloth")
s.cylinder("Boss", "Torso", 0.8, 2.5, HUB + Vector((0, 0, 7.55)), "blade", turn("Y", 90), over="Plank3", kind="cloth")

# The sash, from the right shoulder to the left hip, and its long end.
for k, (x, y) in enumerate(((12.2, 21.2), (9.7, 18.7), (7.2, 16.2))):
    s.block(f"Sash{k + 1}", "Torso", (3.75, 1.9, 0.5), (x, y, 7.12), "olive", turn("Z", 45))
s.block("SashEnd", "Pelvis", (2.0, 7.2, 0.4), (5.3, 12.0, 7.55), "olive", turn("Z", -7), kind="cloth", near=0.7)

# One point of a blade for every fight.
for k, (x, long, lean) in enumerate(((7.4, 4.6, -4), (8.9, 3.2, 6), (10.4, 4.9, -3), (11.8, 3.9, -8), (13.0, 3.2, -15))):
    way = turn("Z", lean)
    s.wedge(f"Point{k + 1}", "Pelvis", (0.3, 1.25, long), Vector((x, 15.6, 7.14 + 0.025 * k)) + way @ Vector((0, -long / 2, 0)), "blade",
            way @ turn("X", -90) @ turn("Z", 90 if k % 2 else -90), kind="cloth")

s.finish()
