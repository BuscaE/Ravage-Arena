"""BrimstoneTyrant (Epic, Wasteland): a crater that got up and walked. The breast is broken open from the collarbone to the belly, and it glows in there. The
head is the vent, with a rim of basalt columns round it that goes on behind the neck and over the shoulders. Ash-grey skin, burnt black towards the hands, pale
crusts of sulphur where the heat comes out. It glows only between stones, never on skin, in a gold that is no wound and no sign of a trap."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..", "..", "..", "Framework")))
from mathutils import Vector  # noqa: E402
from dresskit import Skin, turn  # noqa: E402

s = Skin("BrimstoneTyrant", tier="Epic")
s.paint("ash", (150, 148, 146), "Slate")
s.paint("white", (196, 193, 186), "Slate")
s.paint("soot", (104, 102, 104), "Slate")
s.paint("char", (46, 45, 50), "Slate")
s.paint("cloth", (56, 52, 58), "Fabric")
s.paint("basalt", (74, 77, 84), "Slate")
s.paint("night", (52, 54, 61), "Slate")
s.paint("rise", (98, 101, 108), "Slate")
s.paint("sulphur", (204, 190, 118), "Slate")
s.paint("glow", (200, 130, 0), "Neon")
both = dict(mirror=True)


# Skin of ash, burnt darker and darker towards the hands and feet.
s.fill("ash", "*")
s.fill("char", "Head", y=(24, 26))
s.fill("char", "Head", x=(8, 11), y=(26, 27), z=(1, 2))
s.fill("soot", "Torso", x=(4, 5), **both)
s.fill("soot", "LeftUpperArm", y=(15, 18), **both)
s.fill("night", ("LeftForearm", "LeftHand"), **both)
s.fill("char", "LeftHand", y=(10, 12), **both)
s.fill("cloth", "Pelvis")
s.fill("ash", "Pelvis", x=(5, 14), y=(14, 17), z=(0, 3))
s.fill("soot", "LeftThigh", **both)
s.fill("ash", "LeftThigh", x=(6, 9), y=(9, 14), z=(2, 5), **both)
s.fill("cloth", "LeftThigh", y=(12, 14), z=(5, 7), **both)
s.fill("night", ("LeftShin", "LeftFoot"), **both)
s.fill("soot", "LeftShin", y=(7, 9), **both)
s.fill("char", "LeftFoot", **both)

# Dark where it is open, and sulphur grown from its edges and from the feet of the stones.
s.fill("night", "Torso", x=(7, 12), y=(16, 23), z=(0, 2))
s.fill("night", "Pelvis", x=(8, 11), y=(14, 17), z=(0, 2))
s.fill("sulphur", "Torso", x=(5, 7), y=(21, 23), z=(0, 2))
s.fill("sulphur", "Torso", x=(5, 7), y=(17, 19), z=(0, 2))
s.fill("sulphur", "Torso", x=(12, 14), y=(20, 23), z=(0, 2))
s.fill("sulphur", "Torso", x=(12, 14), y=(16, 19), z=(0, 2))
s.fill("ash", "Torso", x=(13, 14), y=(18, 21), z=(0, 2))
s.fill("sulphur", "Pelvis", x=(7, 13), y=(14, 16), z=(1, 2))
s.fill("sulphur", "Torso", x=(5, 14), y=(17, 23), z=(6, 7))
s.fill("sulphur", "Head", x=(8, 10), y=(29, 30), z=(1, 3))
s.fill("sulphur", "LeftUpperArm", x=(0, 2), y=(20, 22), z=(2, 3), **both)


def column(name, bone, x, z, low, top, wide, yaw, out=0, back=0, paint="basalt", ash=False, **more):
    """One stone of the rim: out leans it away from the middle of the body, back away from the front. ash: a pale core
    stands out of its top, which is what the player sees of a stone from above, and what keeps its outline in a dark arena."""
    lean = turn("Z", out) @ turn("X", back) @ turn("Y", yaw)
    middle, high = Vector((x, (low + top) / 2, z)), top - low
    s.block(name, bone, (wide, high, wide * 0.94), middle, paint, lean, **more)
    if ash:
        s.block(name + "Ash", bone, (wide - 0.2, high, wide * 0.94 - 0.2), middle + lean @ Vector((0, 0.3, 0)), "white", lean, over=name, kind=more.get("kind"))


# The vent: stones round the head, open towards the front; within them the glow, in a crust of sulphur.
crest = dict(kind="crest", near=0.9)
for name, x, z, top, wide, yaw, out, back, paint in (
        ("VentA", 7.3, 6.5, 32.9, 1.7, 20, 9, 9, "basalt"), ("VentB", 9.2, 7.0, 31.3, 1.8, -8, 0, 10, "night"), ("VentC", 11.3, 6.7, 33.2, 1.8, 28, -8, 9, "rise"),
        ("VentD", 6.8, 4.5, 31.6, 1.6, 40, 10, 0, "night"), ("VentE", 7.3, 2.4, 30.9, 1.5, 12, 9, -6, "basalt"), ("VentF", 12.2, 4.6, 31.9, 1.6, -14, -10, 0, "basalt"),
        ("VentG", 11.8, 2.5, 30.7, 1.5, 34, -9, -6, "night")):
    column(name, "Head", x, z, 28.3, top, wide, yaw, out, back, paint, name in ("VentA", "VentC", "VentF"), **crest)
s.block("Pool", "Head", (2.5, 1.0, 2.5), (9.5, 30.4, 3.9), "glow", turn("Y", 45), kind="crest")
s.block("PoolCrust", "Head", (1.7, 0.9, 1.3), (8.5, 30.25, 2.1), "sulphur", turn("Y", 24), kind="crest")

# The face is stone too, and cracked: a brow, under it one slit, a shard that parts it, and from the slit the crack runs down over the cheek.
s.block("Brow", "Head", (5.6, 1.1, 1.0), (9.5, 27.95, 0.85), "basalt", turn("X", -8) @ turn("Z", -5))
s.block("Eyes", "Head", (3.9, 0.55, 0.3), (9.5, 26.75, 0.98), "glow", turn("Z", -5))
s.block("Ridge", "Head", (1.0, 3.3, 0.9), (9.3, 26.0, 0.8), "rise", turn("Z", 9) @ turn("X", 5))
s.block("FaceCrack", "Head", (0.42, 2.5, 0.3), (10.75, 25.5, 1.05), "glow", turn("Z", 16))

# The breast, broken open: the rim gives way at the collar, and from there it runs down to the belly, to and fro and narrower and narrower. More on its
# right side, because on guard the left forearm lies before the other. The glow lies on the body, the stones along it reach over its edges and are turned
# up towards the gap, so that one looks down between them.
fissure = dict(near=0.15)
s.block("Fissure1", "Torso", (3.2, 2.6, 0.8), (9.5, 22.2, 0.85), "glow", turn("Z", -20) @ turn("X", 34), **fissure)
s.block("Fissure2", "Torso", (2.9, 3.0, 0.5), (10.6, 20.0, 0.12), "glow", turn("Z", 27), **fissure)
s.block("Fissure3", "Torso", (2.0, 3.5, 0.7), (9.7, 17.7, 0.5), "glow", turn("Z", -26) @ turn("X", -8), **fissure)
s.block("Fissure4", "Pelvis", (1.4, 2.8, 0.5), (10.3, 15.1, 0.12), "glow", turn("Z", 20), **fissure)
for name, bone, x, y, z, wide, high, lean, rise, paint in (
        ("LipA", "Torso", 6.6, 20.9, 0.1, 2.5, 2.6, 27, 11, "basalt"), ("LipB", "Torso", 7.8, 18.75, 0.1, 2.8, 2.0, -24, 10, "rise"),
        ("LipC", "Torso", 7.7, 16.6, 0.75, 2.0, 2.2, 18, 12, "night"), ("LipD", "Torso", 13.1, 21.0, 0.2, 1.9, 2.8, -20, -10, "rise"),
        ("LipE", "Torso", 12.4, 18.7, 0.05, 2.8, 1.9, 25, -10, "basalt"), ("LipF", "Torso", 11.9, 16.7, 0.75, 1.9, 2.1, -18, -12, "night"),
        ("LipG", "Pelvis", 8.5, 14.8, 0.1, 1.8, 1.9, -14, 10, "basalt"), ("LipH", "Pelvis", 12.0, 14.7, 0.65, 1.9, 2.1, 12, -12, "rise")):
    s.block(name, bone, (wide, high, 0.95), (x, y, z), paint, turn("Z", lean) @ turn("Y", rise), near=0.5)
s.block("Island", "Torso", (1.3, 2.0, 0.8), (10.5, 22.3, 0.6), "night", turn("Z", -38) @ turn("X", 30), near=0.5)

# The rim behind the neck: stones broken off at different heights, low in the middle, where the head goes back when a blow comes from the front
# (dressviews nod). The outer ones are cracked across, as basalt breaks; a blow takes half of one. Behind the gaps lies the glow.
rim = dict(kind="sign", near=0.8)
for name, x, z, low, top, wide, yaw, out, back, paint in (
        ("RimLowA", 5.5, 7.75, 17.3, 20.6, 1.8, 7, 2.4, 2.2, "night"), ("RimTopA", 5.5, 8.1, 20.95, 25.5, 1.95, 14, 12, 9, "basalt"),
        ("RimB", 8.2, 8.0, 17.7, 21.4, 1.95, -8, 3, 15, "rise"), ("RimC", 10.85, 8.05, 17.8, 22.1, 1.95, 10, -4, 17, "basalt"),
        ("RimLowD", 13.6, 7.75, 17.1, 21.0, 1.8, -7, -3.4, 1.5, "basalt"), ("RimTopD", 13.6, 8.1, 21.35, 26.0, 1.95, -14, -17, 6, "night")):
    column(name, "Torso", x, z, low, top, wide, yaw, out, back, paint, "Low" not in name, **{**rim, "near": 0.4 if name in ("RimB", "RimC") else 0.8})
for i, (x, low, top, lean) in enumerate(((6.9, 17.15, 22.85, 2), (12.2, 17.15, 22.85, 3))):
    s.block(f"Seam{i + 1}", "Torso", (1.4, top - low, 0.5), (x, (low + top) / 2, 7.12), "glow", turn("Z", lean), kind="sign", near=0.15)

# On the shoulders the rim goes on, outwards and lower.
for side, stones in (("Left", ((0.2, 3.0, 19.9, 23.1, 1.9, 14, 20, "night"), (0.7, 5.6, 20.2, 24.3, 1.9, -12, 16, "basalt"), (2.9, 4.6, 21.6, 24.3, 1.7, 24, 6, "rise"))),
                     ("Right", ((0.2, 3.2, 19.9, 24.0, 1.9, -16, 18, "basalt"), (0.8, 5.7, 20.2, 23.4, 1.9, 12, 14, "rise"), (3.0, 4.4, 21.6, 23.8, 1.7, -22, 6, "night")))):
    left = side == "Left"
    for i, (x, z, low, top, wide, yaw, out, paint) in enumerate(stones):
        column(f"{side}Stone{i + 1}", side + "UpperArm", x if left else 19 - x, z, low, top, wide, yaw, out if left else -out, 0, paint, i == 1, near=0.8)

# Forearms and shins are stone themselves. The cracks in the forearms are what an opponent sees of them on guard.
s.block("ArmCrack", "LeftForearm", (0.3, 2.9, 0.42), (0.98, 15.4, 4.6), "glow", turn("X", 22), **both)
s.block("Greave", "LeftShin", (1.7, 4.2, 1.6), (6.3, 5.2, 5.2), "basalt", turn("Z", 5) @ turn("Y", 14), near=0.8, **both)
s.block("LegCrack", "RightShin", (0.6, 3.2, 0.4), (11.6, 5.0, 6.1), "glow", turn("Z", -8))

# Burnt cloth under the stones, torn into three strips, the hems gone to ash.
for name, x, low, wide, lean, off in (("TailLeft", 6.5, 12.3, 1.8, 6, 0), ("TailMiddle", 9.4, 9.9, 2.0, -3, 0.13), ("TailRight", 12.3, 11.2, 1.8, -9, 0)):
    tilt, middle = turn("Z", lean), Vector((x, (15.6 + low) / 2, 7.45 + off))
    s.block(name, "Pelvis", (wide, 15.6 - low, 0.5), middle, "cloth", tilt, kind="cloth", near=0.8)
    s.block(name + "Hem", "Pelvis", (wide - 0.5, 15.6 - low, 0.3), middle + tilt @ Vector((0.12, -1.5, 0)), "white", tilt @ turn("Z", 4), over=name, kind="cloth")

s.finish()
