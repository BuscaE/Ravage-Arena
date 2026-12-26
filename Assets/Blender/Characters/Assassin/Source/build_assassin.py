"""Assassin: narrow, dark, bound in cloth, behind a pale beaked mask. Everything on him is soft; what he has is speed.
The long yellow scarf streams behind him, so that one always sees where he came from and where he turns.

  blender --background --factory-startup --python-exit-code 1 --python build_assassin.py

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
    "Pelvis": (0, -0.5, 14), "Torso": (0, -0.5, 16), "Neck": (0, -0.5, 21), "Head": (0, -0.5, 22), "Crown": (0, -0.5, 28),
    "LeftUpperArm": (4.5, -0.5, 20), "LeftForearm": (4.5, -0.5, 15), "LeftHand": (4.5, -0.5, 10), "LeftHandTip": (4.5, -0.5, 7),
    "LeftThigh": (1.5, -0.5, 14), "LeftShin": (1.5, -0.5, 8), "LeftFoot": (1.5, -0.5, 2), "LeftToe": (1.5, -3, 1),
}


def main():
    b = Builder("Assassin", 1200, (255, 92, 36), JOINTS)
    b.paint("night", (44, 40, 56), "Fabric")
    b.paint("shade", (24, 22, 30), "Fabric")
    b.paint("wrap", (138, 130, 146), "Fabric")
    b.paint("scarf", (248, 190, 56), "Fabric")
    b.paint("mask", (232, 226, 212))
    b.paint("eye", (196, 255, 84), "Neon")

    legs(b)
    trunk(b)
    arms(b)
    head(b)
    scarf(b)

    b.save(os.path.join(HERE, "Assassin.blend"))
    export_kit.export(report_path=os.path.join(HERE, "..", "Documentation", "Kit_Report.json"))


def legs(b):
    both = dict(mirror=True)
    # Loose trousers gathered below the knee, bound shins, split shoes.
    b.box((0.5, 2.5), (-3, 2), (9, 13), "LeftThigh", "night", **both)
    b.box((0.5, 2.5), (-2, 2), (8, 14), "LeftThigh", "night", **both)
    b.box((0.5, 2.5), (-2, 1), (2, 8), "LeftShin", "wrap", **both)
    b.box((0.5, 2.5), (-2, 1), (4, 5), "LeftShin", "night", layer=1, **both)
    b.box((0.5, 2.5), (-3, 1), (0, 2), "LeftFoot", "shade", **both)


def trunk(b):
    b.box(cols(-2, 2), (-2, 2), (14, 16), "Pelvis", "wrap")
    b.box(cols(-1), (-3, -2), (11, 16), "Pelvis", "wrap")
    b.box(cols(-1, 1), (-2, 1), (16, 18), "Torso", "night")
    b.box(cols(-2, 2), (-2, 1), (17, 21), "Torso", "night")
    # Crossed bands on the chest.
    for k, z in zip(range(-2, 3), (16, 17, 18, 18, 19)):
        b.decal(cols(k), (-2, 1), (z, z + 1), "wrap", "Torso")


def arms(b):
    both = dict(mirror=True)
    b.box((2.5, 3.5), (-2, 1), (18, 21), "LeftUpperArm", "night", **both)
    b.box((3.5, 5.5), (-2, 1), (15, 21), "LeftUpperArm", "night", **both)
    b.box((3.5, 5.5), (-2, 1), (10, 15), "LeftForearm", "wrap", **both)
    b.box((3.5, 5.5), (-2, 1), (12, 13), "LeftForearm", "night", layer=1, **both)
    b.box((3.5, 5.5), (-2, 1), (7, 10), "LeftHand", "shade", **both)


def head(b):
    b.box(cols(-1, 1), (-2, 1), (21, 22), "Neck", "shade")
    b.box(cols(-2, 2), (-3, 2), (22, 27), "Head", "night")
    b.box(cols(-1, 1), (-3, 2), (27, 28), "Head", "night")
    b.box(cols(-1, 1), (2, 3), (24, 28), "Head", "night")
    b.box(cols(0), (3, 4), (26, 28), "Head", "night")
    # The mask: a pale shield with a beak; the eyes sit in its dark sockets.
    b.box(cols(-2, 2), (-4, -3), (24, 27), "Head", "mask", layer=2)
    b.box(cols(-1, 1), (-4, -3), (22, 24), "Head", "mask", layer=2)
    b.box(cols(0), (-6, -4), (23, 25), "Head", "mask", layer=2)
    b.box(cols(0), (-7, -6), (22, 24), "Head", "shade", layer=2)
    b.box(cols(1, 2), (-4, -3), (25, 26), "Head", "shade", layer=3, mirror=True)
    b.decal(cols(1), (-4, -3), (25, 26), "eye", "Head", mirror=True)


def scarf(b):
    b.box(cols(-3, 3), (-4, -2), (19, 21), "Torso", "scarf", layer=4)
    b.box(cols(-3, 3), (1, 3), (19, 21), "Torso", "scarf", layer=4)
    b.decal(cols(-2, 2), (-2, 1), (20, 21), "scarf", "Torso")
    for side in ("Left", "Right"):
        b.decal((2.5, 3.5) if side == "Left" else (-3.5, -2.5), (-2, 1), (19, 21), "scarf", side + "UpperArm")
    # Two tails, streaming back and down in steps; the long one ends behind the knees.
    for y, z0, z1 in ((3, 18, 21), (4, 16, 20), (5, 14, 18), (6, 12, 16), (7, 10, 14), (8, 9, 12)):
        b.box((0.5, 3.5) if y > 5 else (0.5, 2.5), (y, y + 1), (z0, z1), "Torso", "scarf", layer=4)
    for y, z0, z1 in ((3, 17, 20), (4, 15, 19), (5, 13, 17)):
        b.box((-2.5, -0.5), (y, y + 1), (z0, z1), "Torso", "scarf", layer=4)


main()
