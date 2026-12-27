"""BrimstoneTyrant (Epic, Wasteland): a crater that got up and walked. Its rim of basalt columns stands about the neck, higher at the sides than in the
middle, the head is the vent, ash-grey skin is burnt black towards the hands, and sulphur yellow stands in the seams between the stones, nowhere on the skin,
where a glow could be taken for a wound."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..", "..", "..", "Framework")))
from mathutils import Vector  # noqa: E402
from dresskit import Skin, turn  # noqa: E402

s = Skin("BrimstoneTyrant", tier="Epic")
s.paint("ash", (150, 148, 146), "Slate")
s.paint("soot", (104, 102, 104), "Slate")
s.paint("char", (46, 45, 50), "Slate")
s.paint("cloth", (56, 52, 58), "Fabric")
s.paint("basalt", (74, 77, 84), "Slate")
s.paint("night", (52, 54, 61), "Slate")
s.paint("rise", (98, 101, 108), "Slate")
s.paint("sulphur", (196, 180, 92), "Slate")
s.paint("glow", (180, 160, 0), "Neon")
both = dict(mirror=True)

# Skin of ash, burnt darker and darker towards the hands; sulphur has settled where the stones break out.
s.fill("ash", "*")
s.fill("char", "Head", y=(24, 26))
s.fill("char", "Head", x=(8, 11), y=(26, 27), z=(1, 2))
s.fill("sulphur", "Torso", x=(5, 14), y=(17, 23), z=(6, 7))
s.fill("ash", "Torso", x=(7, 12), y=(16, 18), z=(6, 7))
s.fill("night", "Torso", x=(5, 14), y=(19, 22), z=(0, 1))
s.fill("soot", "LeftUpperArm", y=(15, 18), **both)
s.fill("night", ("LeftForearm", "LeftHand"), **both)
s.fill("char", "LeftHand", y=(10, 12), **both)
s.fill("cloth", "Pelvis")
s.fill("basalt", "Pelvis", y=(15, 17))
s.fill("ash", "LeftThigh", **both)
s.fill("cloth", "LeftThigh", y=(11, 14), **both)
s.fill("soot", "LeftThigh", y=(6, 9), **both)
s.fill("night", ("LeftShin", "LeftFoot"), **both)
s.fill("soot", "LeftShin", y=(7, 9), **both)
s.fill("char", "LeftFoot", **both)


def column(name, bone, x, z, low, top, wide, yaw, out=0, back=0, paint="basalt", ash=False, **more):
    """One stone of the rim: out leans it away from the middle of the body, back away from the front. ash: a pale core
    stands out of its top, which is what the player sees of a stone from above, and what keeps its outline in a dark arena."""
    lean = turn("Z", out) @ turn("X", back) @ turn("Y", yaw)
    middle, high = Vector((x, (low + top) / 2, z)), top - low
    s.block(name, bone, (wide, high, wide * 0.94), middle, paint, lean, **more)
    if ash:
        s.block(name + "Ash", bone, (wide - 0.2, high, wide * 0.94 - 0.2), middle + lean @ Vector((0, 0.3, 0)), "ash", lean, over=name, kind=more.get("kind"))


# The vent: stones round the head, open towards the front; within them the glow, in a crust of sulphur.
crest = dict(kind="crest", near=0.9)
for name, x, z, top, wide, yaw, out, back, paint in (
        ("VentA", 7.3, 6.5, 32.9, 1.7, 20, 9, 9, "basalt"), ("VentB", 9.2, 7.0, 31.3, 1.8, -8, 0, 10, "night"), ("VentC", 11.3, 6.7, 33.2, 1.8, 28, -8, 9, "rise"),
        ("VentD", 6.8, 4.5, 31.6, 1.6, 40, 10, 0, "night"), ("VentE", 7.3, 2.4, 30.9, 1.5, 12, 9, -6, "basalt"), ("VentF", 12.2, 4.6, 31.9, 1.6, -14, -10, 0, "basalt"),
        ("VentG", 11.8, 2.5, 30.7, 1.5, 34, -9, -6, "night")):
    column(name, "Head", x, z, 28.3, top, wide, yaw, out, back, paint, name in ("VentA", "VentC", "VentF"), **crest)
s.block("Pool", "Head", (2.5, 0.5, 2.5), (9.5, 30.15, 4.2), "glow", turn("Y", 45), kind="crest")
s.block("PoolCrust", "Head", (3.1, 0.7, 1.1), (9.4, 30.3, 2.0), "sulphur", turn("Y", 8), kind="crest")

# The face: a brow of stone, two slits.
s.block("Brow", "Head", (5.6, 1.0, 1.0), (9.5, 27.95, 0.85), "basalt", turn("X", -8))
s.block("Eye", "Head", (1.1, 0.42, 0.3), (8.35, 26.75, 0.98), "glow", turn("Z", -12), **both)
s.block("Jaw", "Head", (3.6, 1.2, 0.9), (9.5, 24.5, 0.8), "night", turn("X", 6))

# The rim behind the neck: stones broken off at different heights, a notch in the middle, where the head stands. Each is cracked across once, as basalt
# breaks; a blow takes half of one. Behind the gaps lies the glow.
rim = dict(kind="sign", near=0.8)
for i, (x, foot, cut, top, yaw, out, back, low_paint, top_paint) in enumerate((
        (5.5, 17.3, 20.6, 25.5, 14, 12, 9, "night", "basalt"), (8.2, 17.1, 21.4, 23.7, -10, 3, 12, "basalt", "rise"),
        (10.85, 17.6, 20.2, 24.5, 12, -4, 11, "night", "basalt"), (13.6, 17.1, 21.0, 26.0, -14, -17, 6, "basalt", "night"))):
    column(f"RimLow{i + 1}", "Torso", x, 7.75, foot, cut, 1.8, yaw * 0.5, out * 0.2, back * 0.25, low_paint, **rim)
    column(f"RimTop{i + 1}", "Torso", x, 8.1, cut + 0.35, top, 1.95, yaw, out, back, top_paint, True, **rim)
for i, (x, low, top, lean) in enumerate(((6.9, 17.15, 22.85, 2), (9.5, 17.2, 22.7, -2), (12.15, 17.15, 22.85, 3))):
    s.block(f"Seam{i + 1}", "Torso", (1.4, top - low, 0.5), (x, (low + top) / 2, 7.12), "glow", turn("Z", lean), kind="sign", near=0.15)

# In front it closes, low, so that the face is free.
s.block("CollarLeft", "Torso", (3.3, 1.6, 1.2), (7.3, 22.0, 0.45), "basalt", turn("Z", -9) @ turn("X", -6) @ turn("Y", 8), near=0.8)
s.block("CollarRight", "Torso", (3.2, 1.5, 1.2), (11.7, 21.9, 0.45), "night", turn("Z", 11) @ turn("X", -5) @ turn("Y", -10), near=0.8)

# On the shoulders the rim goes on, outwards and lower, and there too it glows between the stones.
for side, stones in (("Left", ((0.2, 3.0, 19.9, 23.1, 1.9, 14, 20, "night"), (0.7, 5.6, 20.2, 24.3, 1.9, -12, 16, "basalt"), (2.9, 4.6, 21.6, 24.3, 1.7, 24, 6, "rise"))),
                     ("Right", ((0.2, 3.2, 19.9, 24.0, 1.9, -16, 18, "basalt"), (0.8, 5.7, 20.2, 23.4, 1.9, 12, 14, "rise"), (3.0, 4.4, 21.6, 23.8, 1.7, -22, 6, "night")))):
    left = side == "Left"
    for i, (x, z, low, top, wide, yaw, out, paint) in enumerate(stones):
        column(f"{side}Stone{i + 1}", side + "UpperArm", x if left else 19 - x, z, low, top, wide, yaw, out if left else -out, 0, paint, i == 1, near=0.8)
s.block("ShoulderGlow", "LeftUpperArm", (2.2, 0.5, 2.6), (1.6, 23.2, 4.2), "glow", turn("Y", 10), **both)

# Forearms and shins are stone themselves, each with one crack.
s.block("ArmCrack", "LeftForearm", (0.3, 2.9, 0.42), (0.98, 15.4, 4.6), "glow", turn("X", 22), **both)
s.block("Greave", "LeftShin", (1.7, 4.2, 1.6), (6.3, 5.2, 5.2), "basalt", turn("Z", 5) @ turn("Y", 14), near=0.8, **both)
s.block("GreaveBack", "LeftShin", (1.5, 3.4, 1.1), (8.2, 4.7, 6.1), "rise", turn("X", 5) @ turn("Y", -8), near=0.8, **both)
s.block("LegCrack", "LeftShin", (0.6, 3.2, 0.4), (7.2, 5.0, 6.1), "glow", turn("Z", 8), **both)

# Burnt cloth under the stones, its rags stiff with sulphur, and slabs at the hips.
for name, x, low, wide, lean, off in (("TailLeft", 6.9, 9.9, 2.4, 5, 0), ("TailMiddle", 9.5, 9.0, 2.5, -2, 0.13), ("TailRight", 12.1, 10.4, 2.4, -6, 0)):
    tilt, middle = turn("Z", lean), Vector((x, (15 + low) / 2, 7.45 + off))
    s.block(name, "Pelvis", (wide, 15 - low, 0.5), middle, "cloth", tilt, kind="cloth", near=0.8)
    s.block(name + "Rag", "Pelvis", (wide - 0.8, 15 - low, 0.3), middle + tilt @ Vector((0.15, -0.7, 0)), "sulphur", tilt @ turn("Z", 3), over=name, kind="cloth")
s.block("Hip", "Pelvis", (0.9, 2.6, 3.2), (4.8, 14.7, 3.8), "basalt", turn("Z", -8), near=0.8, **both)
s.block("Buckle", "Pelvis", (3.4, 2.4, 0.9), (9.5, 15.2, -0.15), "rise", turn("Z", 6), near=0.8)

s.finish()
