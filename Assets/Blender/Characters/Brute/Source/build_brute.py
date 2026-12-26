"""Brute: the heavy. About 7 studs, hunched, a small head sunk between huge shoulders, thick arms, short legs.
Helmet, gorget and shoulders are iron plates that stop a blade until they break off; elbows, the sides of the neck, the
gut and the legs are open.

  blender --background --factory-startup --python-exit-code 1 --python build_brute.py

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
    "Pelvis": (0, 0, 10), "Torso": (0, 0, 13), "Neck": (0, -3, 27), "Head": (0, -3, 28), "Crown": (0, -3, 34),
    "LeftUpperArm": (10, 0, 25), "LeftForearm": (10, 0, 17), "LeftHand": (10, 0, 11), "LeftHandTip": (10, 0, 7),
    "LeftThigh": (4, 0, 10), "LeftShin": (4, 0, 6), "LeftFoot": (4, 0, 2), "LeftToe": (4, -4, 1),
}


def main():
    b = Builder("Brute", 3200, (255, 92, 36), JOINTS, centred=False)  # the guards were fitted with this grid
    b.paint("hide", (134, 128, 102))
    b.paint("iron", (62, 64, 78), "Metal")
    b.paint("steel", (130, 132, 144), "Metal")
    b.paint("leather", (84, 52, 34), "Fabric")
    b.paint("rust", (142, 62, 34), "Metal")
    b.paint("bone", (222, 208, 172))
    b.paint("black", (32, 28, 34), "Fabric")
    b.paint("eye", (196, 255, 84), "Neon")
    for plate in ("Helmet", "Chest", "LeftShoulder", "RightShoulder"):
        b.paint("iron" + plate, (62, 64, 78), "Metal", 200, plate)
        b.paint("rust" + plate, (142, 62, 34), "Metal", 200, plate)
    b.paint("steelLeftShoulder", (130, 132, 144), "Metal", 200, "LeftShoulder")
    for plate in ("Helmet", "LeftShoulder"):  # horns and spikes go with their plate, but one cut takes them off
        b.paint("bone" + plate, (222, 208, 172), "SmoothPlastic", 100, plate)

    legs(b)
    trunk(b)
    arms(b)
    head(b)

    b.save(os.path.join(HERE, "Brute.blend"))
    export_kit.export(report_path=os.path.join(HERE, "..", "Documentation", "Kit_Report.json"))


def legs(b):
    both = dict(mirror=True)
    b.box((1.5, 6.5), (-2, 2), (6, 10), "LeftThigh", "black", **both)
    b.box((2.5, 6.5), (-2, 2), (2, 6), "LeftShin", "leather", **both)
    b.box((2.5, 6.5), (-3, -2), (2, 6), "LeftShin", "iron", layer=1, **both)
    b.box((2.5, 6.5), (-3, -2), (5, 6), "LeftShin", "rust", layer=2, **both)
    b.box((1.5, 6.5), (-4, 2), (0, 2), "LeftFoot", "iron", **both)
    b.box((1.5, 6.5), (-4, -3), (0, 2), "LeftFoot", "steel", layer=1, **both)
    # Hide flaps hanging from the belt, one set per leg.
    for side, sign in (("Left", 1), ("Right", -1)):
        for k, z in zip((2, 3, 4, 5), (6, 7, 5, 8) if sign > 0 else (7, 5, 8, 6)):
            b.box(cols(sign * k), (-4, -3), (z, 10), side + "Thigh", "leather", layer=2)


def trunk(b):
    b.box(cols(-5, 5), (-3, 2), (10, 13), "Pelvis", "leather")
    b.box(cols(-5, 5), (-4, -3), (11, 12), "Pelvis", "iron", layer=1)
    b.box(cols(-1, 1), (-5, -4), (10, 13), "Pelvis", "bone", layer=2)
    b.decal(cols(1), (-5, -4), (11, 12), "black", "Pelvis", mirror=True)
    # A round gut that leads the body, strapped with iron bands.
    b.round((-4.5, 4.5), (-5, 2), (13, 14), 2.0, "Torso", "hide")
    b.round((-5.5, 5.5), (-6, 2), (14, 19), 2.5, "Torso", "hide")
    b.box(cols(-3, 3), (-7, -6), (14, 18), "Torso", "rust", layer=1)
    for z in (15, 17):
        b.box(cols(-3, 3), (-7, -6), (z, z + 1), "Torso", "iron", layer=2)
    # Barrel chest, rounded towards the shoulders, under an iron breastplate and one wide strap.
    b.round((-6.5, 6.5), (-5, 2), (19, 25), 2.0, "Torso", "hide")
    b.round((-5.5, 5.5), (-4, 2), (25, 27), 1.5, "Torso", "hide")
    b.box(cols(-5, 5), (-5, 2), (19, 20), "Torso", "leather", layer=1)
    for k in range(-4, 5):
        z = round(22.5 + k * 0.6)
        b.box(cols(k), (-6, -5), (z - 1, min(z + 1, 25)), "Torso", "leather", layer=2)
    b.box(cols(-4, 4), (-6, -5), (24, 25), "Torso", "ironChest", layer=3)
    b.box(cols(-3, 3), (-6, -5), (22, 24), "Torso", "ironChest", layer=3)
    b.box(cols(-2, 2), (-6, -5), (21, 22), "Torso", "rustChest", layer=3)
    # The hunch: traps beside the head and a hump that rises well above the jaw.
    b.box((3.5, 6.5), (-3, 3), (27, 29), "Torso", "hide", mirror=True)
    b.box(cols(-4, 4), (0, 3), (26, 30), "Torso", "hide", layer=1)
    b.box(cols(-3, 3), (1, 3), (30, 32), "Torso", "hide", layer=1)
    for y, z in ((2, 19), (2, 22), (3, 25), (3, 28), (2, 32)):
        b.box(cols(0), (y, y + 1), (z, z + 2), "Torso", "iron", layer=3)


def arms(b):
    both = dict(mirror=True)
    # Thin at the top, thickening to forearms and fists like mauls.
    b.box((5.5, 8.5), (-3, 1), (21, 26), "LeftUpperArm", "hide", **both)
    b.box((8.5, 11.5), (-2, 2), (17, 26), "LeftUpperArm", "hide", **both)
    b.box((7.5, 12.5), (-3, 2), (11, 17), "LeftForearm", "hide", **both)
    b.box((7.5, 12.5), (-3, 2), (7, 11), "LeftHand", "hide", **both)
    b.box((7.5, 12.5), (-4, -3), (8, 10), "LeftHand", "steel", layer=1, **both)
    b.box((8.5, 11.5), (-2, 2), (20, 21), "LeftUpperArm", "leather", layer=1, **both)
    # Left: bound forearm. Right: an iron gauntlet.
    for z in (12, 14):
        b.box((7.5, 12.5), (-3, 2), (z, z + 1), "LeftForearm", "leather", layer=1)
    b.box((-12.5, -7.5), (-3, 2), (11, 16), "RightForearm", "iron", layer=1)
    b.box((-12.5, -7.5), (-3, 2), (11, 12), "RightForearm", "rust", layer=2)
    b.box((-12.5, -7.5), (-3, 2), (15, 16), "RightForearm", "steel", layer=2)
    # One great spiked shoulder plate, one small one. The arm goes on inside them, so that it stays when they fall.
    b.box((8.5, 11.5), (-2, 2), (24, 26), "LeftUpperArm", "hide", layer=6)
    b.box((8.5, 11.5), (-1, 1), (22, 24), "LeftUpperArm", "hide", layer=6)
    b.box((7.5, 12.5), (-3, 3), (24, 28), "LeftUpperArm", "ironLeftShoulder", layer=4)
    b.box((8.5, 12.5), (-2, 2), (22, 24), "LeftUpperArm", "rustLeftShoulder", layer=3)
    b.box((8.5, 11.5), (-2, 2), (28, 29), "LeftUpperArm", "steelLeftShoulder", layer=4)
    for x, z, h in ((8.5, 29, 4), (10.5, 29, 3)):
        b.taper((z, z + h), (x, x + 2, -1, 1), (x + 1, x + 2, -0.5, 0.5), "LeftUpperArm", "boneLeftShoulder", layer=5)
    b.box((-10.5, -7.5), (-2, 1), (25, 26), "RightUpperArm", "hide", layer=6)
    b.box((-11.5, -7.5), (-3, 2), (25, 27), "RightUpperArm", "ironRightShoulder", layer=4)
    b.box((-10.5, -8.5), (-2, 1), (27, 28), "RightUpperArm", "rustRightShoulder", layer=4)


def head(b):
    b.box(cols(-1, 1), (-4, -1), (26, 28), "Neck", "hide", layer=2)
    b.box(cols(-2, 2), (-6, -1), (28, 33), "Head", "hide")
    # Underbite with tusks.
    b.box(cols(-2, 2), (-7, -6), (28, 30), "Head", "hide", layer=1)
    b.box(cols(-2), (-8, -7), (28, 30), "Head", "bone", layer=3, mirror=True)
    # Iron helm with a burning slit and two horns, over a whole skull.
    b.box(cols(-2, 2), (-6, -2), (28, 33), "Head", "hide", layer=6)
    b.box(cols(-2, 2), (-7, -1), (31, 34), "Head", "ironHelmet", layer=2)
    b.box((2.5, 3.5), (-6, -1), (30, 33), "Head", "ironHelmet", layer=2, mirror=True)
    b.box(cols(-2, 2), (-7, -6), (30, 31), "Head", "black", layer=2)
    b.decal(cols(1, 2), (-7, -6), (30, 31), "eye", "Head", mirror=True)
    b.box(cols(0), (-8, -7), (30, 34), "Head", "rustHelmet", layer=3)
    b.box((3.5, 5.5), (-4, -2), (31, 32), "Head", "boneHelmet", layer=3, mirror=True)
    b.box((4.5, 6.5), (-4, -2), (32, 36), "Head", "boneHelmet", layer=3, mirror=True)


main()
