"""Stalker: a hunter on four legs, low and long, whose bones grow out of its dark hide: a bare skull with a snout full of
teeth and three slits of eyes on each side, wide horns, vertebrae like quills, a blade at the end of the tail. Lean
in the waist, with haunches that stand wide of the forelegs and carry its leap.

  blender --background --factory-startup --python-exit-code 1 --python build_stalker.py

Coordinates are cells of 0.25 studs (charkit/voxparts.py): +X its left, -Y its front, z up from the ground. It is modelled
at rest: legs straight down, neck and head straight forwards, tail straight back.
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
    "Pelvis": (0, 5, 13), "Spine": (0, 2, 13), "Chest": (0, -2, 13), "Neck": (0, -8, 13.5), "Head": (0, -12, 14.5),
    "Jaw": (0, -13, 13), "Tail1": (0, 7, 14), "Tail2": (0, 10, 14), "Tail3": (0, 13, 14),
    "FrontLeftUpper": (3, -5, 11), "FrontLeftLower": (3, -5, 6), "FrontLeftPaw": (3, -5, 2),
    "BackLeftUpper": (7, 5, 11), "BackLeftLower": (7, 5, 6), "BackLeftPaw": (7, 5, 2),
}


def main():
    b = Builder("Stalker", 2600, (255, 92, 36), JOINTS, anatomy="Stalker")
    b.paint("hide", (62, 76, 86))
    b.paint("back", (38, 46, 56))
    b.paint("belly", (98, 108, 108))
    b.paint("paw", (28, 30, 38))
    b.paint("bone", (226, 216, 186))
    b.paint("maw", (128, 30, 44))
    b.paint("eye", (110, 220, 255), "Neon")

    trunk(b)
    legs(b)
    head(b)
    tail(b)

    b.save(os.path.join(HERE, "Stalker.blend"))
    export_kit.export(report_path=os.path.join(HERE, "..", "Documentation", "Kit_Report.json"))


def trunk(b):
    # A deep, narrow chest, a waist like a greyhound's, and the hips high behind it.
    b.box(cols(-2, 2), (-8, -2), (9, 15), "Chest", "hide")
    b.box(cols(-1, 1), (-8, -2), (15, 16), "Chest", "back")
    b.box(cols(0), (-8, -2), (8, 9), "Chest", "belly")
    b.box(cols(-2, 2), (-2, 2), (11, 15), "Spine", "hide")
    b.box(cols(-1, 1), (-2, 2), (10, 11), "Spine", "belly")
    b.box(cols(-2, 2), (2, 7), (10, 15), "Pelvis", "hide")
    b.box(cols(-1, 1), (2, 7), (15, 16), "Pelvis", "back")
    b.decal(cols(-2, 2), (-8, 7), (14, 15), "back")
    # Vertebrae: a bone every other cell, highest between the shoulders.
    for bone, y, base, top in (("Chest", -8, 16, 18), ("Chest", -6, 16, 19), ("Chest", -4, 16, 19), ("Spine", -2, 15, 18),
                               ("Spine", 0, 15, 17), ("Pelvis", 2, 16, 18), ("Pelvis", 4, 16, 18), ("Pelvis", 6, 16, 17)):
        b.box(cols(0), (y, y + 1), (base, top), bone, "bone")


def legs(b):
    both = dict(mirror=True)
    # Front: a shoulder blade beside the chest, a thin foreleg set close under it, a long paw.
    b.box((2.5, 5.5), (-7, -3), (9, 14), "FrontLeftUpper", "hide", **both)
    b.box((2.5, 4.5), (-6, -3), (14, 15), "FrontLeftUpper", "back", **both)
    b.box((1.5, 4.5), (-7, -4), (6, 9), "FrontLeftUpper", "hide", **both)
    b.box((1.5, 4.5), (-6, -3), (2, 6), "FrontLeftLower", "hide", **both)
    b.box((1.5, 4.5), (-8, -3), (0, 2), "FrontLeftPaw", "paw", **both)
    # Back: haunches more than twice as deep as the leg below them, and a hock that stands out behind. They stand
    # wholly outside the forelegs: from the front a long body hides itself, and four legs are what tells the animal.
    b.box((2.5, 6.5), (1, 8), (10, 15), "BackLeftUpper", "hide", **both)
    b.box((2.5, 5.5), (2, 7), (15, 16), "BackLeftUpper", "back", **both)
    b.box((5.5, 8.5), (2, 7), (8, 13), "BackLeftUpper", "hide", **both)
    b.box((5.5, 8.5), (3, 6), (6, 8), "BackLeftUpper", "hide", **both)
    b.box((5.5, 8.5), (4, 8), (4, 6), "BackLeftLower", "hide", **both)
    b.box((5.5, 8.5), (4, 7), (2, 4), "BackLeftLower", "hide", **both)
    b.box((5.5, 8.5), (2, 7), (0, 2), "BackLeftPaw", "paw", **both)
    b.box((5.5, 8.5), (8, 9), (5, 6), "BackLeftLower", "bone", **both)
    for bone, y, inner in (("FrontLeftPaw", -8, 1.5), ("BackLeftPaw", 2, 5.5)):
        for x in (inner, inner + 2):
            b.box((x, x + 1), (y - 2, y), (0, 1), bone, "bone", **both)
    b.decal((1.5, 4.5), (-9, 9), (2, 4), "paw", "FrontLeftLower", mirror=True)
    b.decal((5.5, 8.5), (-9, 9), (2, 4), "paw", "BackLeftLower", mirror=True)


def head(b):
    b.box(cols(-1, 1), (-12, -8), (11, 16), "Neck", "hide")
    b.box(cols(-2, 2), (-12, -8), (12, 15), "Neck", "hide")
    b.decal(cols(-2, 2), (-12, -8), (15, 16), "back", "Neck")
    b.box(cols(0), (-10, -9), (16, 18), "Neck", "bone")
    # A bare skull: a broad brain case, a long narrow snout, horns that sweep outwards and back.
    b.box(cols(-2, 2), (-15, -12), (13, 16), "Head", "bone")
    b.box(cols(-1, 1), (-13, -12), (12, 13), "Head", "bone")
    b.box(cols(-1, 1), (-16, -12), (16, 17), "Head", "bone")
    b.box(cols(-1, 1), (-20, -15), (13, 15), "Head", "bone")
    b.box(cols(-1, 1), (-17, -15), (15, 16), "Head", "bone")
    for x, y0, y1, z0, z1 in ((2, -14, -12, 16, 17), (3, -13, -11, 16, 18), (4, -12, -10, 17, 19), (5, -11, -9, 18, 20),
                              (6, -10, -8, 19, 20)):
        b.box(cols(x), (y0, y1), (z0, z1), "Head", "bone", mirror=True)
    b.decal(cols(2), (-15, -12), (15, 16), "paw", "Head", mirror=True)  # the sockets
    for x, y, z in ((2, -15, 15), (2, -13, 15), (1, -17, 15)):
        b.decal(cols(x), (y, y + 1), (z, z + 1), "eye", "Head", mirror=True)
    b.box(cols(-1, 1), (-20, -13), (11, 13), "Jaw", "hide")
    # Teeth: bone and gum in turns along both edges, two fangs that stand beside the snout.
    for y in range(-20, -14):
        b.decal(cols(-1, 1), (y, y + 1), (13, 14), "maw" if y % 2 else "bone", "Head")
        b.decal(cols(-1, 1), (y, y + 1), (12, 13), "bone" if y % 2 else "maw", "Jaw")
    b.decal(cols(0), (-19, -13), (12, 14), "maw")
    b.decal(cols(-1, 1), (-20, -19), (12, 13), "hide", "Jaw")
    b.box(cols(2), (-19, -18), (11, 15), "Jaw", "bone", mirror=True)


def tail(b):
    b.box(cols(-1, 1), (7, 10), (13, 16), "Tail1", "hide")
    b.box(cols(-1, 1), (10, 13), (13, 15), "Tail2", "hide")
    b.decal(cols(-1, 1), (7, 13), (14, 16), "back")
    b.box(cols(0), (13, 16), (13, 15), "Tail3", "back")
    b.box(cols(0), (8, 9), (16, 17), "Tail1", "bone")
    b.box(cols(0), (11, 12), (15, 16), "Tail2", "bone")
    b.box(cols(0), (14, 17), (12, 14), "Tail3", "bone")
    b.box(cols(0), (15, 18), (14, 16), "Tail3", "bone")


main()
