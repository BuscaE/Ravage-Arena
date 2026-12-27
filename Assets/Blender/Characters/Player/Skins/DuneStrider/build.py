"""DuneStrider (Basic, Wasteland): somebody who came a long way on foot. A wide hat over an indigo cowl, round goggles, a coat the colour of the
sand that swings at every step, wrapped forearms, and on the back all that they own: a striped blanket and a gourd of water."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "..", "..", "..", "Framework")))
from mathutils import Vector  # noqa: E402
from dresskit import Skin, turn  # noqa: E402

s = Skin("DuneStrider")
s.paint("sand", (188, 170, 130), "Fabric")
s.paint("dust", (138, 124, 96), "Fabric")
s.paint("cream", (208, 198, 172), "Fabric")
s.paint("indigo", (62, 61, 108), "Fabric")
s.paint("night", (42, 40, 78), "Fabric")
s.paint("sky", (94, 100, 150), "Fabric")
s.paint("hide", (82, 60, 50), "Leather")
s.paint("strap", (48, 39, 35), "Leather")
s.paint("rim", (96, 92, 88), "Metal")
s.paint("glass", (146, 190, 198), "Glass")
both = dict(mirror=True)

# Head and neck: all cowl; only a slit is open, and the goggles are in it.
s.fill("indigo", ("Head", "Neck"))
s.fill("strap", "Head", y=(26, 28), z=(1, 7))
s.fill("night", "Head", x=(8, 11), y=(24, 26), z=(1, 2))

# The coat, open in front over dark cloth.
s.fill("sand", ("Torso", "Pelvis"))
s.fill("night", "Torso", x=(8, 11), y=(16, 23), z=(0, 2))
s.fill("indigo", "Torso", y=(22, 23))
s.fill("dust", "Torso", x=(9, 10), y=(16, 22), z=(6, 7))
s.fill("hide", "Pelvis", y=(14, 16))
s.fill("rim", "Pelvis", x=(9, 10), y=(14, 16), z=(0, 1))

# Sleeves of the coat, wraps from the elbow to the knuckles.
s.fill("sand", "LeftUpperArm", **both)
s.fill("indigo", "LeftUpperArm", y=(22, 24), **both)
s.fill("dust", "LeftUpperArm", y=(17, 18), **both)
s.fill("cream", ("LeftForearm", "LeftHand"), **both)
s.fill("dust", "LeftForearm", y=(15, 16), **both)
s.fill("strap", "LeftHand", y=(10, 12), **both)

# Wide trousers, the shins wrapped as the arms are.
s.fill("night", "LeftThigh", **both)
s.fill("sand", "LeftThigh", y=(9, 14), z=(6, 7), **both)
s.fill("dust", "LeftThigh", y=(9, 10), z=(6, 7), **both)
s.fill("cream", "LeftShin", **both)
s.fill("dust", "LeftShin", y=(6, 7), **both)
s.fill("dust", "LeftShin", y=(4, 5), **both)
s.fill("hide", "LeftShin", y=(2, 3), **both)
s.fill("hide", "LeftFoot", **both)

# A wide hat of straw against the sun, tipped back a little, over the cowl that hangs down to the nape. Nobody else is as wide up there.
LEAN = turn("X", -5)
for k in range(8):
    way = LEAN @ turn("Y", 45 * k + 22.5)
    s.block(f"Brim{k + 1}", "Head", (4.5, 0.4, 4.2), Vector((9.5, 29.75, 4.1)) + way @ Vector((0, 0, 3.6)), "cream" if k % 2 else "sand", way @ turn("X", 13), kind="crest")
s.block("Crown", "Head", (3.1, 1.7, 3.1), (9.5, 30.95, 4.3), "sky", LEAN @ turn("Y", 20), kind="crest")
s.block("Nape", "Head", (3.8, 3.9, 0.6), (9.5, 26.2, 7.45), "indigo", turn("X", -6))
s.cylinder("Lens", "Head", 0.8, 1.9, (8.25, 26.9, 0.75), "glass", turn("Y", 90), **both)

# Over the shoulders as a short cape.
s.block("CapeTop", "LeftUpperArm", (4.6, 0.6, 5.2), (1.7, 24.05, 4), "indigo", turn("Z", 14), **both)
s.block("CapeSide", "LeftUpperArm", (0.6, 3.7, 5.0), (-0.75, 21.75, 4), "indigo", turn("Z", -12), near=0.9, **both)

# What they own: a blanket, and water.
s.cylinder("Blanket", "Torso", 5.0, 2.7, (9.5, 22.85, 7.6), "cream", kind="cloth")
for side, sign in (("Left", -1), ("Right", 1)):
    s.cylinder(f"Blanket{side}", "Torso", 3.2, 2.4, (9.5 + sign * 3.8, 22.8, 7.52), "sky", over="Blanket", kind="cloth")
    s.cylinder(f"Strap{side}", "Torso", 0.7, 2.85, (9.5 + sign * 2.6, 22.85, 7.57), "strap", over="Blanket", kind="cloth")
# One gourd, a little aslant. (Two round bottles side by side looked silly from behind.)
s.cylinder("Gourd", "Torso", 1.4, 3.7, (11.5, 17.6, 7.75), "hide", turn("Y", 90), kind="cloth")
s.cylinder("GourdTop", "Torso", 1.2, 2.3, (10.9, 20.0, 7.7), "hide", turn("Y", 90), over="Gourd", kind="cloth")
s.block("GourdCord", "Torso", (2.5, 0.6, 1.6), (11.1, 19.15, 7.75), "sky", turn("Z", 14), over="Gourd", kind="cloth")

# Tails of the coat, one on each leg, wider below.
s.block("Tail", "LeftThigh", (3.3, 4.8, 0.45), (6.9, 11.15, 7.3), "sand", turn("X", 5) @ turn("Z", -5), kind="cloth", **both)
s.wedge("TailSide", "LeftThigh", (0.4, 5.0, 2.3), (3.6, 11.1, 7.28), "dust", turn("X", 5) @ turn("Z", -5) @ turn("Y", 90), over="LeftTail", kind="cloth", **both)

# One more turn of the wraps on each forearm.
s.block("Wrap", "LeftForearm", (3.65, 0.6, 4.65), (2.5, 15.5, 4), "cream", turn("Z", 3), **both)

s.finish()
