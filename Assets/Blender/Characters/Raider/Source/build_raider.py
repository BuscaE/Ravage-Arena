"""Raider: the standard fighter. Lean, hooded, one spiked shoulder guard, torn cloth.

  blender --background --factory-startup --python-exit-code 1 --python build_raider.py

Coordinates are cells of 0.2 studs (charkit/voxparts.py): +X his left, -Y his front, z up from the ground.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
FRAMEWORK = os.path.normpath(os.path.join(HERE, "..", "..", "..", "Framework"))
sys.dont_write_bytecode = True
sys.path.insert(0, FRAMEWORK)

import export_kit  # noqa: E402
from charkit.voxparts import Builder, cols  # noqa: E402

JOINTS = {
    "Pelvis": (0, 0, 14), "Torso": (0, 0, 16), "Neck": (0, -0.5, 23), "Head": (0, -0.5, 24), "Crown": (0, -0.5, 30),
    "LeftUpperArm": (6, -0.5, 22), "LeftForearm": (6, -0.5, 16), "LeftHand": (6, -0.5, 11), "LeftHandTip": (6, -0.5, 8),
    "LeftThigh": (2, 0, 14), "LeftShin": (2, 0, 8), "LeftFoot": (2, 0, 2), "LeftToe": (2, -3, 1),
}


def main():
    b = Builder("Raider", 1600, (255, 92, 36), JOINTS, centred=False)  # the guards were fitted with this grid
    b.paint("black", (38, 34, 46), "Fabric")
    b.paint("leather", (88, 56, 40), "Fabric")
    b.paint("crimson", (148, 34, 40), "Fabric")
    b.paint("cloak", (112, 28, 36), "Fabric")
    b.paint("iron", (112, 116, 130), "Metal")
    b.paint("wrap", (190, 164, 122), "Fabric")
    b.paint("skin", (168, 138, 122))
    b.paint("bone", (226, 214, 186))
    b.paint("eye", (196, 255, 84), "Neon")

    legs(b)
    trunk(b)
    arms(b)
    head(b)

    b.save(os.path.join(HERE, "Raider.blend"))
    export_kit.export(report_path=os.path.join(HERE, "..", "Documentation", "Kit_Report.json"))


def legs(b):
    both = dict(mirror=True)
    b.box((0.5, 3.5), (-2, 2), (8, 14), "LeftThigh", "black", **both)
    b.box((0.5, 3.5), (-1, 2), (2, 8), "LeftShin", "black", **both)
    b.box((0.5, 3.5), (-2, 2), (2, 4), "LeftShin", "leather", layer=1, **both)
    for z in (5, 7):
        b.box((0.5, 3.5), (-1, 2), (z - 1, z), "LeftShin", "wrap", layer=2, **both)
    b.box((1, 3), (-3, -1), (7, 9), "LeftShin", "iron", layer=3, **both)
    b.box((0.5, 3.5), (-3, 2), (0, 2), "LeftFoot", "leather", **both)
    # Torn loincloth, split so each half follows its leg; unequal tatters on the two sides.
    for side, lengths in (("Left", (10, 8, 9)), ("Right", (9, 11, 7))):
        for k, z in zip((1, 2, 3), lengths):
            x = cols(k if side == "Left" else -k)
            b.box(x, (-3, -2), (z, 14), side + "Thigh", "crimson", layer=2)
    for side, lengths in (("Left", (11, 10, 12)), ("Right", (10, 9, 11))):
        for k, z in zip((1, 2, 3), lengths):
            x = cols(k if side == "Left" else -k)
            b.box(x, (2, 3), (z, 14), side + "Thigh", "crimson", layer=2)


def trunk(b):
    b.box(cols(-3, 3), (-2, 2), (14, 16), "Pelvis", "leather", layer=1)
    b.box(cols(0), (-3, -2), (14, 16), "Pelvis", "bone", layer=2)
    b.box(cols(0), (-3, -2), (12, 14), "Pelvis", "crimson", layer=2)
    # Narrow waist widening to the chest.
    b.box(cols(-2, 2), (-2, 2), (16, 19), "Torso", "skin")
    b.box(cols(-3, 3), (-3, 2), (19, 23), "Torso", "black")
    # One diagonal strap from the guarded shoulder to the other hip, with an iron ring.
    for k, z in zip(range(3, -4, -1), (21, 20, 20, 19, 18, 17, 16)):
        b.box(cols(k), (-4, -3), (z, z + 2), "Torso", "wrap", layer=3)
    b.box(cols(0), (-5, -4), (19, 21), "Torso", "iron", layer=4)
    # Ragged mantle down the back.
    for k, z in zip(range(-3, 4), (16, 18, 15, 17, 14, 17, 16)):
        b.box(cols(k), (2, 3), (max(z, 16), 23), "Torso", "crimson", layer=3)
    b.box(cols(-3, 3), (-3, 3), (22, 23), "Torso", "crimson", layer=4)
    # A torn cloak, wider than his hips: its fringe is what tells his outline from the Player's.
    for k, z in zip(range(-5, 6), (11, 13, 10, 14, 12, 15, 13, 15, 11, 14, 9)):
        b.box(cols(k), (3, 4), (z, 21 if abs(k) == 5 else 22), "Torso", "cloak", layer=3)


def arms(b):
    both = dict(mirror=True)
    b.box((3.5, 4.5), (-2, 1), (20, 23), "LeftUpperArm", "leather", **both)
    # Guarded arm (left): sleeve and iron bracer. Sword arm (right): bare, wrapped to the elbow.
    for side, upper, lower in (("Left", "black", "iron"), ("Right", "skin", "wrap")):
        x = (4.5, 7.5) if side == "Left" else (-7.5, -4.5)
        b.box(x, (-2, 1), (16, 23), side + "UpperArm", upper)
        b.box(x, (-2, 1), (11, 16), side + "Forearm", lower)
        b.box(x, (-2, 1), (8, 11), side + "Hand", "leather")
    for z in (12, 14):
        b.box((-7.5, -4.5), (-2, 1), (z, z + 1), "RightForearm", "leather", layer=1)
    b.box((4.5, 8.5), (-3, 2), (12, 15), "LeftForearm", "iron", layer=1)
    b.box((4.5, 8.5), (-3, 2), (15, 16), "LeftForearm", "leather", layer=2)
    b.box((-7.5, -4.5), (-2, 1), (18, 19), "RightUpperArm", "crimson", layer=1)
    # The spiked guard.
    b.box((3.5, 8.5), (-3, 3), (21, 23), "LeftUpperArm", "iron", layer=5)
    b.box((4.5, 9.5), (-3, 2), (19, 21), "LeftUpperArm", "crimson", layer=4)
    b.box((4.5, 8.5), (-2, 2), (23, 24), "LeftUpperArm", "iron", layer=5)
    b.taper((24, 28), (4.5, 6.5, -1, 1), (5.5, 6.5, 0, 1), "LeftUpperArm", "bone", layer=6)
    b.taper((23, 26), (7.5, 9.5, -1, 1), (8.5, 9.5, 0, 1), "LeftUpperArm", "bone", layer=6)
    b.box((-7.5, -4.5), (-3, 2), (21, 23), "RightUpperArm", "leather", layer=2)


def head(b):
    b.box(cols(-1, 1), (-2, 1), (23, 24), "Neck", "skin")
    b.box(cols(-2, 2), (-3, 2), (24, 29), "Head", "skin")
    # Cloth mask over the lower face, dark sockets, burning eyes.
    b.box(cols(-2, 2), (-4, -3), (24, 26), "Head", "black", layer=2)
    b.box(cols(-2, 2), (-3, -2), (26, 28), "Head", "black", layer=1)
    b.decal(cols(1, 2), (-3, -2), (26, 27), "eye", "Head", mirror=True)
    # Hood: cheeks, back, crown, brow and a point that falls backwards.
    b.box((2.5, 3.5), (-3, 3), (25, 30), "Head", "crimson", layer=3, mirror=True)
    b.box(cols(-3, 3), (2, 3), (24, 30), "Head", "crimson", layer=3)
    b.box(cols(-3, 3), (-3, 3), (29, 30), "Head", "crimson", layer=3)
    b.box(cols(-2, 2), (-4, -3), (28, 30), "Head", "crimson", layer=3)
    b.box(cols(-2, 2), (-2, 3), (30, 31), "Head", "crimson", layer=3)
    b.taper((31, 32), (-1.5, 1.5, 0, 4), (-0.5, 0.5, 2, 5), "Head", "crimson", layer=3)


main()
