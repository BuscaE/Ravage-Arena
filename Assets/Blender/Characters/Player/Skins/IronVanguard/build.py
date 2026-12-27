"""IronVanguard (Basic, Colosseum): the soldier who came first. Weathered steel in bands, dark leather, off-white cloth, and a crest from ear to ear
in black and white that is known from the far side of the ring."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..", "..", "..", "Framework")))
from mathutils import Vector  # noqa: E402
from dresskit import Skin, turn  # noqa: E402

s = Skin("IronVanguard")
s.paint("steel", (136, 142, 150), "Metal")
s.paint("bright", (180, 186, 194), "Metal")  # edges that are worn by use
s.paint("iron", (76, 82, 92), "Metal")
s.paint("leather", (60, 44, 38), "Leather")
s.paint("strap", (42, 33, 31), "Leather")
s.paint("cloth", (206, 202, 190), "Fabric")
s.paint("black", (36, 37, 43), "Fabric")
s.paint("brass", (170, 136, 74), "Metal")
s.paint("skin", (100, 68, 52), "SmoothPlastic")
s.paint("eye", (24, 24, 28), "SmoothPlastic")
both = dict(mirror=True)

# Head: an open helmet with cheek guards and a rim of brass.
s.fill("steel", "Head")
s.fill("brass", "Head", y=(25, 26), z=(2, 7))
s.fill("iron", "Head", y=(24, 25), z=(2, 7))
s.fill("skin", "Head", x=(8, 11), y=(24, 28), z=(1, 2))
s.fill("eye", "Head", x=(8, 9), y=(26, 27), z=(1, 2), **both)
s.fill("bright", "Head", y=(28, 29), z=(1, 2))
s.fill("bright", "Head", x=(9, 10), y=(26, 30), z=(4, 7))
s.fill("skin", "Neck")

# Trunk: a breastplate of bands, closed in front with brass; dark leather behind, so that the chevrons stand out.
s.fill("leather", ("Torso", "Pelvis"))
s.fill("steel", "Torso", x=(5, 14), y=(18, 22), z=(0, 1))
s.fill("bright", "Torso", x=(5, 14), y=(21, 22), z=(0, 1))
s.fill("iron", "Torso", x=(5, 14), y=(19, 20), z=(0, 1))
s.fill("brass", "Torso", x=(9, 10), y=(18, 22), z=(0, 1))
s.fill("cloth", "Torso", x=(6, 13), y=(22, 23), z=(1, 7))
s.fill("strap", "Pelvis", y=(14, 16))
s.fill("brass", "Pelvis", x=(8, 11), y=(14, 16), z=(0, 1))

# Arms: plates on the shoulder, a dark sleeve, a bracer of steel, gloves.
s.fill("leather", "LeftUpperArm", **both)
s.fill("steel", "LeftUpperArm", y=(20, 24), **both)
s.fill("iron", "LeftUpperArm", y=(20, 21), **both)
s.fill("steel", "LeftForearm", **both)
s.fill("strap", "LeftHand", **both)

# Legs: a white skirt with a black hem, greaves, boots.
s.fill("leather", ("LeftThigh", "LeftShin", "LeftFoot"), **both)
s.fill("cloth", "LeftThigh", y=(9, 14), z=(6, 7), **both)
s.fill("black", "LeftThigh", y=(9, 10), z=(6, 7), **both)
s.fill("iron", "LeftShin", y=(5, 6), **both)
s.fill("iron", "LeftShin", y=(3, 4), **both)
s.fill("steel", "LeftShin", y=(2, 9), z=(0, 3), **both)
s.fill("bright", "LeftShin", y=(7, 9), z=(0, 2), **both)
s.fill("strap", "LeftFoot", **both)

# The crest: seven brushes in a fan over a brass bar. No higher: it stands before the belly of an opponent 8 studs ahead (dressviews, hides).
s.block("CrestBar", "Head", (5.5, 0.5, 1.9), (9.5, 30.1, 3.6), "brass")
for i in range(7):
    way = (i - 3) * 21.5
    out = turn("Z", -way) @ Vector((0, 3.85, 0))
    s.block(f"Crest{i + 1}", "Head", (1.6, 3.7, 1.2 if i % 2 else 1.0), (9.5 + out.x, 27.45 + out.y, 3.6), "cloth" if i % 2 else "black", turn("Z", -way), kind="crest")
s.wedge("Nape", "Head", (5.6, 1.3, 1.2), (9.5, 24.9, 7.35), "steel", turn("X", 180))

# Shoulders: three plates that lie over one another.
for k, (x, y, lean, wide) in enumerate(((2.35, 24.05, 8, 3.6), (0.15, 23.1, 38, 2.6), (-0.75, 21.4, 68, 2.4))):
    s.block(f"Shoulder{k + 1}", "LeftUpperArm", (wide, 0.6, 4.9 - 0.3 * k), (x, y, 4), ("bright", "steel", "steel")[k], turn("Z", lean), **both)

# Back: three chevrons of steel, the mark of whoever goes first. Each half leans back a little, so that the two meet in a ridge.
for k in range(3):
    s.block(f"Chevron{k + 1}", "Torso", (4.5, 1.25, 0.6), (7.45, 21.0 - 2.05 * k, 7.15 + 0.02 * k), ("bright", "steel", "steel")[k], turn("Y", -7) @ turn("Z", -24), **both)

# Forearms: a guard on the outer side.
s.block("Guard", "LeftForearm", (0.5, 3.4, 3.4), (0.85, 15.4, 4), "iron", **both)

# Thighs: splints of steel at the sides.
for k, z in enumerate((2.9, 4.9)):
    s.block(f"Strap{k + 1}", "LeftThigh", (0.4, 4.6, 1.5), (5.7, 11.4, z), ("steel", "iron")[k], turn("Z", -4), **both)

# Cloth behind, between the legs.
s.block("Cloth", "Pelvis", (2.8, 5.8, 0.4), (9.5, 11.7, 7.5), "cloth", turn("X", -7), kind="cloth")

s.finish()
