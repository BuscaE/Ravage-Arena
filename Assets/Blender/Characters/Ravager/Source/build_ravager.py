"""Ravager: the arena's oldest prisoner. A hunched mountain of shoulders and arms on short legs, an underbite with tusks,
torn shackles on its wrists, and in its back the weapons of everyone who tried. No armour: hide all over.

  blender --background --factory-startup --python-exit-code 1 --python build_ravager.py

Coordinates are cells of 0.4 studs (charkit/voxparts.py): +X its left, -Y its front, z up from the ground.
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
    "Pelvis": (0, 0, 8.5), "Torso": (0, 0, 10), "Neck": (0, -4, 19), "Head": (0, -5, 19), "Jaw": (0, -6, 17),
    "LeftUpperArm": (9.5, -0.5, 19), "LeftForearm": (9.5, -0.5, 12), "LeftHand": (10, -0.5, 6), "LeftFingers": (10, -0.5, 3),
    "LeftThigh": (3.5, 0, 8), "LeftShin": (3.5, 0, 4), "LeftFoot": (3.5, 0, 2),
}


def main():
    b = Builder("Ravager", 2600, (255, 92, 36), JOINTS, anatomy="Ravager")
    b.paint("hide", (84, 70, 90))
    b.paint("mane", (44, 38, 52), "Fabric")
    b.paint("skin", (184, 142, 132))
    b.paint("scar", (232, 178, 164))
    b.paint("bone", (232, 220, 188))
    b.paint("claw", (30, 27, 34))
    b.paint("gum", (120, 48, 58))
    b.paint("iron", (74, 77, 90), "Metal")
    b.paint("steel", (168, 178, 192), "Metal")
    b.paint("eye", (255, 236, 150), "Neon")

    legs(b)
    trunk(b)
    arms(b)
    head(b)
    trophies(b)

    b.save(os.path.join(HERE, "Ravager.blend"))
    export_kit.export(report_path=os.path.join(HERE, "..", "Documentation", "Kit_Report.json"))


def legs(b):
    both = dict(mirror=True)
    b.round((1.5, 6.5), (-3, 2), (4, 8), 1.0, "LeftThigh", "hide", **both)
    b.box((1.5, 5.5), (-2, 2), (2, 4), "LeftShin", "hide", **both)
    b.box((1.5, 5.5), (-4, 2), (0, 2), "LeftFoot", "hide", **both)
    b.box((1.5, 5.5), (-4, -3), (0, 1), "LeftFoot", "skin", layer=1, **both)
    for x in (1.5, 4.5):
        b.box((x, x + 1), (-5, -4), (0, 1), "LeftFoot", "claw", **both)


def trunk(b):
    b.box(cols(-4, 4), (-2, 2), (8, 10), "Pelvis", "hide")
    b.box(cols(-3, 3), (-3, 2), (10, 12), "Torso", "hide")
    b.round((-4.5, 4.5), (-4, 3), (12, 16), 1.0, "Torso", "hide")
    b.round((-6.5, 6.5), (-4, 3), (16, 21), 1.0, "Torso", "hide")
    b.round((-5.5, 5.5), (-3, 4), (19, 23), 1.5, "Torso", "mane", layer=1)
    b.round((-3.5, 3.5), (-1, 4), (23, 24), 1.0, "Torso", "mane", layer=1)
    # The mane runs down the spine; chest and belly are bare skin.
    b.box(cols(-2, 2), (2, 4), (16, 20), "Torso", "mane", layer=1)
    b.box(cols(-1, 1), (2, 3), (12, 16), "Torso", "mane", layer=1)
    b.decal(cols(-4, 4), (-4, -3), (14, 19), "skin", "Torso")
    b.decal(cols(-3, 3), (-4, -3), (12, 14), "skin", "Torso")
    b.decal(cols(-2, 2), (-3, -2), (10, 12), "skin", "Torso")
    # One old cut from the belly up to the shoulder.
    for step in range(8):
        b.decal(cols(step - 3), (-4, -3), (12 + step, 13 + step), "scar", "Torso")


def arms(b):
    both = dict(mirror=True)
    b.box((6.5, 7.5), (-3, 2), (17, 21), "LeftUpperArm", "hide", **both)
    b.box((7.5, 11.5), (-2, 2), (12, 17), "LeftUpperArm", "hide", **both)
    b.round((7.5, 12.5), (-3, 3), (17, 21), 1.0, "LeftUpperArm", "hide", **both)
    b.round((7.5, 10.5), (-2, 3), (21, 22), 1.0, "LeftUpperArm", "mane", **both)
    b.decal((6.5, 12.5), (-4, 4), (20, 21), "mane", "LeftUpperArm", mirror=True)
    b.round((7.5, 12.5), (-3, 2), (6, 12), 1.0, "LeftForearm", "hide", **both)
    # Hand, thumb towards the body, three fingers with claws that point forwards.
    b.box((7.5, 12.5), (-3, 1), (3, 6), "LeftHand", "skin", **both)
    b.box((6.5, 7.5), (-3, -1), (3, 5), "LeftHand", "skin", **both)
    for x in (7.5, 9.5, 11.5):
        b.box((x, x + 1), (-3, 0), (1, 3), "LeftFingers", "skin", **both)
        b.box((x, x + 1), (-5, -3), (1, 2), "LeftFingers", "claw", **both)
    # Shackles; a piece of chain still hangs from the right one.
    b.box((7.5, 12.5), (-3, 2), (7, 9), "LeftForearm", "iron", layer=1, **both)
    b.box((12.5, 13.5), (-1, 0), (7, 9), "LeftForearm", "steel", mirror=True)
    for k, y in enumerate((-1, -2, -1)):
        b.box((-13.5, -12.5), (y - 1 if k % 2 else y, y + 1), (6 - k, 7 - k), "RightForearm", "steel")
    for x, z in ((10.5, 15), (9.5, 14), (8.5, 13)):
        b.decal((x, x + 1), (-3, 3), (z, z + 1), "scar", "LeftUpperArm")


def head(b):
    b.box(cols(-2, 2), (-5, -4), (17, 20), "Neck", "hide")
    b.round((-3.5, 3.5), (-9, -5), (17, 22), 1.0, "Head", "hide")
    b.box(cols(-2, 2), (-7, -5), (22, 23), "Head", "mane")
    b.box(cols(-3, 3), (-10, -7), (20, 22), "Head", "hide", layer=1)  # the brow
    b.box(cols(-2, 2), (-10, -8), (17, 19), "Head", "skin", layer=1)  # the muzzle
    b.box(cols(-1, 1), (-9, -8), (19, 20), "Head", "hide", layer=1)
    b.decal(cols(2), (-9, -8), (19, 20), "eye", "Head", mirror=True)
    b.decal(cols(1), (-10, -9), (18, 19), "gum", "Head", mirror=True)
    # A jaw heavier than the skull, reaching past it, with tusks outside the lip.
    b.box(cols(-3, 3), (-11, -6), (15, 17), "Jaw", "hide")
    b.box(cols(-3, 3), (-12, -10), (15, 16), "Jaw", "skin", layer=1)
    for k in (-1, 1):
        b.box(cols(k), (-11, -10), (16, 17), "Jaw", "bone", layer=1)
    b.box(cols(3), (-12, -11), (16, 18), "Jaw", "bone", mirror=True)
    b.box((3.5, 4.5), (-12, -11), (17, 20), "Jaw", "bone", mirror=True)


def trophies(b):
    # What stayed in its back: two swords to the hilt, two broken shafts. To the game each is a plate: it only sticks in
    # the body, counts for nothing when the Ravager's survival is judged, and comes loose as a whole.
    looks = {"steel": ((168, 178, 192), "Metal"), "brass": ((190, 144, 66), "Metal"), "wood": ((122, 82, 50), "Wood")}
    for name, parts in {
        "Sword": (("steel", -4, -4, (2, 3), (23, 25)), ("brass", -5, -3, (2, 3), (25, 26)), ("wood", -4, -4, (2, 3), (26, 28))),
        "Spear": (("wood", 1, 1, (3, 4), (24, 26)), ("wood", 1, 1, (4, 5), (25, 28))),
        "Pike": (("wood", 4, 4, (3, 5), (21, 22)), ("wood", 4, 4, (4, 6), (22, 23)), ("wood", 4, 4, (5, 7), (23, 24))),
        "Dagger": (("steel", -1, -1, (4, 6), (17, 18)), ("brass", -1, -1, (6, 7), (16, 19)), ("wood", -1, -1, (7, 9), (17, 18))),
    }.items():
        for look, x0, x1, y, z in parts:
            rgb, material = looks[look]
            b.paint(look + name, rgb, material, 100, name)
            b.box(cols(x0, x1), y, z, "Torso", look + name)


main()
