"""Gladiator: the honest first opponent. An athlete in worn arena gear: bare chest, one tall shoulder guard, a brimmed
bronze helmet with a half-disc crest worn from ear to ear. Everything but helmet, guard and one greave is soft.

  blender --background --factory-startup --python-exit-code 1 --python build_gladiator.py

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
    "Pelvis": (0, 0, 13), "Torso": (0, 0, 15), "Neck": (0, -0.5, 21), "Head": (0, -0.5, 22), "Crown": (0, -0.5, 28),
    "LeftUpperArm": (7, -0.5, 20), "LeftForearm": (7, -0.5, 15), "LeftHand": (7, -0.5, 10), "LeftHandTip": (7, -0.5, 7),
    "LeftThigh": (2, 0, 13), "LeftShin": (2, 0, 7), "LeftFoot": (2, 0, 2), "LeftToe": (2, -3, 1),
}
BRONZE, DARK = (216, 162, 88), (134, 86, 46)
FLESH = 10  # layer of the body: armour is modelled around it on lower ones


def main():
    b = Builder("Gladiator", 1600, (255, 92, 36), JOINTS)
    b.paint("skin", (142, 92, 66))
    b.paint("leather", (62, 40, 34), "Fabric")
    b.paint("cloth", (26, 112, 116), "Fabric")
    b.paint("linen", (230, 214, 178), "Fabric")
    b.paint("bronze", BRONZE, "Metal")
    b.paint("eye", (196, 255, 84), "Neon")
    b.paint("shade", (38, 26, 28))
    for plate in ("Helmet", "LeftShoulder", "LeftShin"):
        b.paint("bronze" + plate, BRONZE, "Metal", 200, plate)
        b.paint("dark" + plate, DARK, "Metal", 200, plate)
    b.paint("crest", (26, 112, 116), "Fabric", 100, "Helmet")
    b.paint("crestRoot", (230, 214, 178), "Fabric", 100, "Helmet")

    legs(b)
    trunk(b)
    arms(b)
    head(b)

    b.save(os.path.join(HERE, "Gladiator.blend"))
    export_kit.export(report_path=os.path.join(HERE, "..", "Documentation", "Kit_Report.json"))


def legs(b):
    both = dict(mirror=True)
    b.box((0.5, 3.5), (-2, 2), (7, 13), "LeftThigh", "skin", layer=FLESH, **both)
    b.box((0.5, 3.5), (-2, 2), (2, 7), "LeftShin", "skin", layer=FLESH, **both)
    b.box((0.5, 3.5), (-3, 2), (0, 2), "LeftFoot", "leather", **both)
    # Greave on the leading leg, linen on the other.
    b.box((0.5, 3.5), (-3, -2), (2, 7), "LeftShin", "bronzeLeftShin")
    b.box((0.5, 3.5), (-3, -2), (6, 7), "LeftShin", "darkLeftShin", layer=1)
    for z in (2, 4):
        b.box((-3.5, -0.5), (-2, 2), (z, z + 1), "RightShin", "linen", layer=FLESH + 1)
    # Kilt of strips, longer in the middle; each half follows its leg.
    for k, z in zip((1, 2, 3), (8, 9, 9)):
        b.box(cols(k), (-3, -2), (z, 13), "LeftThigh", "cloth", **both)
        b.box(cols(k), (2, 3), (z, 13), "LeftThigh", "cloth", **both)
    b.box((3.5, 4.5), (-2, 2), (10, 13), "LeftThigh", "cloth", **both)


def trunk(b):
    b.box(cols(-3, 3), (-2, 2), (13, 15), "Pelvis", "leather", layer=FLESH)
    b.box(cols(-1, 1), (-3, -2), (13, 15), "Pelvis", "bronze", layer=FLESH)
    b.box(cols(0), (-3, -2), (11, 13), "Pelvis", "linen", layer=FLESH)
    # Narrow waist, wide chest.
    b.box(cols(-2, 2), (-2, 2), (15, 17), "Torso", "skin", layer=FLESH)
    b.box(cols(-3, 3), (-2, 2), (17, 18), "Torso", "skin", layer=FLESH)
    b.box(cols(-4, 4), (-2, 2), (18, 21), "Torso", "skin", layer=FLESH)
    b.box(cols(-3, 3), (-3, -2), (18, 21), "Torso", "skin", layer=FLESH)
    # The strap that carries the shoulder guard, front and back, painted on so that the chest stays calm.
    for k, z in zip(range(4, -4, -1), (20, 19, 19, 18, 17, 17, 16, 15)):
        b.decal(cols(k), (-3, 2), (z, min(z + 2, 21)), "linen", "Torso")


def arms(b):
    both = dict(mirror=True)
    b.box((4.5, 5.5), (-2, 1), (18, 21), "LeftUpperArm", "skin", layer=FLESH, **both)
    b.box((5.5, 8.5), (-2, 1), (15, 21), "LeftUpperArm", "skin", layer=FLESH, **both)
    b.box((5.5, 8.5), (-2, 1), (10, 15), "LeftForearm", "skin", layer=FLESH, **both)
    b.box((5.5, 8.5), (-2, 1), (7, 10), "LeftHand", "skin", layer=FLESH, **both)
    # Sword arm: bound from knuckle to elbow, one bronze ring above it.
    b.box((-8.5, -5.5), (-2, 1), (9, 14), "RightForearm", "linen", layer=FLESH + 1)
    b.box((-8.5, -5.5), (-2, 1), (11, 12), "RightForearm", "leather", layer=FLESH + 2)
    b.box((-8.5, -5.5), (-2, 1), (17, 18), "RightUpperArm", "bronze", layer=FLESH + 1)
    b.box((5.5, 8.5), (-2, 1), (10, 13), "LeftForearm", "leather", layer=FLESH + 1)
    # The guard: a cap over the shoulder with a wall that rises beside the head.
    b.box((5.5, 9.5), (-3, 2), (18, 21), "LeftUpperArm", "bronzeLeftShoulder")
    b.box((5.5, 9.5), (-3, 2), (18, 19), "LeftUpperArm", "darkLeftShoulder", layer=1)
    b.box((4.5, 9.5), (-3, 2), (21, 22), "LeftUpperArm", "bronzeLeftShoulder")
    b.box((4.5, 5.5), (-3, 2), (22, 24), "LeftUpperArm", "bronzeLeftShoulder")
    b.box((4.5, 5.5), (-2, 1), (24, 25), "LeftUpperArm", "darkLeftShoulder")


def head(b):
    b.box(cols(-1, 1), (-2, 1), (21, 22), "Neck", "skin", layer=FLESH)
    b.box(cols(-2, 2), (-3, 2), (22, 26), "Head", "skin", layer=FLESH)
    b.box(cols(-2, 2), (-3, -2), (24, 25), "Head", "shade", layer=FLESH + 1)
    b.decal(cols(1, 2), (-3, -2), (24, 25), "eye", "Head", mirror=True)
    # Bowl, neck guard, cheek plates and a brim that keeps the sun off.
    b.box(cols(-3, 3), (-3, 3), (25, 27), "Head", "bronzeHelmet", layer=FLESH + 2)
    b.box((2.5, 3.5), (-2, 3), (23, 25), "Head", "bronzeHelmet", mirror=True)
    b.box(cols(-3, 3), (2, 3), (22, 25), "Head", "bronzeHelmet")
    b.box((1.5, 3.5), (-4, -2), (22, 24), "Head", "bronzeHelmet", mirror=True)
    b.box(cols(-3, 3), (-5, -3), (25, 26), "Head", "darkHelmet", layer=1)
    b.box(cols(-3, 3), (-4, -3), (26, 27), "Head", "bronzeHelmet", layer=1)
    # The crest: a half disc from ear to ear, pale at the root.
    b.box(cols(-5, 5), (0, 1), (26, 28), "Head", "crest")
    b.box(cols(-4, 4), (0, 1), (28, 29), "Head", "crest")
    b.box(cols(-3, 3), (0, 1), (29, 30), "Head", "crest")
    b.box((3.5, 4.5), (0, 1), (25, 27), "Head", "crestRoot", layer=1, mirror=True)
    b.box(cols(-3, 3), (0, 1), (27, 28), "Head", "crestRoot", layer=1)


main()
