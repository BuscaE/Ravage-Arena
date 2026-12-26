"""Sentinel: a gatehouse that walks. Tall and upright, plate in front and quilted cloth behind, a closed helm crowned with
battlements, and a shield of voxels on the left forearm that carries a tower. The answer to him is his back: no plate
covers it, nor the backs of his legs and neck, nor the elbows.

  blender --background --factory-startup --python-exit-code 1 --python build_sentinel.py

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
    "Pelvis": (0, 0, 15), "Torso": (0, 0, 17), "Neck": (0, -0.5, 24), "Head": (0, -0.5, 25), "Crown": (0, -0.5, 31),
    "LeftUpperArm": (7, -0.5, 23), "LeftForearm": (7, -0.5, 17), "LeftHand": (7, -0.5, 12), "LeftHandTip": (7, -0.5, 9),
    "LeftThigh": (2, 0, 15), "LeftShin": (2, 0, 8), "LeftFoot": (2, 0, 2), "LeftToe": (2, -3, 1),
}
STEEL, DARK = (152, 164, 180), (84, 94, 112)
GREEN, CREAM = (38, 92, 62), (232, 222, 194)
FLESH = 10  # layer of the body: armour is modelled around it on lower ones


def main():
    b = Builder("Sentinel", 2000, (255, 92, 36), JOINTS)
    b.paint("green", GREEN, "Fabric")
    b.paint("cream", CREAM, "Fabric")
    b.paint("mail", (58, 62, 74), "Fabric")
    b.paint("leather", (84, 58, 42), "Fabric")
    b.paint("steel", STEEL, "Metal")
    b.paint("black", (24, 26, 32), "Fabric")
    b.paint("eye", (120, 255, 176), "Neon")
    for plate in ("Helmet", "Collar", "Chest", "LeftShoulder", "RightShoulder", "LeftShin", "RightShin", "Shield"):
        b.paint("steel" + plate, STEEL, "Metal", 200, plate)
        b.paint("dark" + plate, DARK, "Metal", 200, plate)
    b.paint("greenShield", GREEN, "Metal", 200, "Shield")
    b.paint("creamShield", CREAM, "Metal", 200, "Shield")

    legs(b)
    trunk(b)
    arms(b)
    head(b)
    shield(b)

    b.save(os.path.join(HERE, "Sentinel.blend"))
    export_kit.export(report_path=os.path.join(HERE, "..", "Documentation", "Kit_Report.json"))


def legs(b):
    both = dict(mirror=True)
    b.box((0.5, 3.5), (-2, 2), (8, 15), "LeftThigh", "mail", layer=FLESH, **both)
    b.box((0.5, 3.5), (-2, 2), (2, 8), "LeftShin", "mail", layer=FLESH, **both)
    b.box((0.5, 3.5), (-3, 2), (0, 2), "LeftFoot", "leather", layer=FLESH, **both)
    for side, x in (("Left", (0.5, 3.5)), ("Right", (-3.5, -0.5))):
        b.box(x, (-3, -2), (2, 8), side + "Shin", "steel" + side + "Shin")
        b.box(x, (-3, -2), (7, 8), side + "Shin", "dark" + side + "Shin", layer=1)
    # Long coat, split for the stride: a cream border runs down its opening.
    for y in ((-3, -2), (2, 3)):
        b.box((0.5, 4.5), y, (9, 15), "LeftThigh", "green", **both)
        b.box(cols(1), y, (9, 15), "LeftThigh", "cream", layer=1, **both)
    b.box((3.5, 4.5), (-2, 2), (10, 15), "LeftThigh", "green", **both)


def trunk(b):
    b.box(cols(-4, 4), (-2, 2), (15, 17), "Pelvis", "leather", layer=FLESH)
    b.box(cols(-1, 1), (-3, -2), (15, 17), "Pelvis", "steel", layer=FLESH)
    b.box(cols(-3, 3), (-2, 2), (17, 19), "Torso", "green", layer=FLESH)
    b.box(cols(-4, 4), (-2, 2), (19, 24), "Torso", "green", layer=FLESH)
    b.box(cols(-1, 1), (2, 3), (17, 24), "Torso", "cream", layer=FLESH)
    # Breastplate with a keel; nothing on the back.
    b.box(cols(-4, 4), (-3, -2), (19, 24), "Torso", "steelChest")
    b.box(cols(-3, 3), (-3, -2), (17, 19), "Torso", "darkChest")
    b.box(cols(0), (-4, -3), (18, 23), "Torso", "steelChest")


def arms(b):
    both = dict(mirror=True)
    b.box((4.5, 5.5), (-2, 1), (21, 24), "LeftUpperArm", "mail", layer=FLESH, **both)
    b.box((5.5, 8.5), (-2, 1), (17, 24), "LeftUpperArm", "green", layer=FLESH, **both)
    b.box((5.5, 8.5), (-2, 1), (12, 17), "LeftForearm", "mail", layer=FLESH, **both)
    b.box((5.5, 8.5), (-2, 1), (9, 12), "LeftHand", "leather", layer=FLESH, **both)
    for side, x in (("Left", (5.5, 9.5)), ("Right", (-9.5, -5.5))):
        b.box(x, (-3, 2), (21, 24), side + "UpperArm", "steel" + side + "Shoulder")
        b.box(x, (-3, 2), (20, 21), side + "UpperArm", "dark" + side + "Shoulder")
        b.box(x, (-3, 2), (24, 25), side + "UpperArm", "steel" + side + "Shoulder")


def head(b):
    b.box(cols(-1, 1), (-2, 1), (24, 25), "Neck", "mail", layer=FLESH)
    # A collar closes the gap between helm and breastplate, but not behind.
    b.box(cols(-2, 2), (-3, -2), (24, 25), "Neck", "darkCollar")
    b.box(cols(2), (-2, 1), (24, 25), "Neck", "darkCollar", mirror=True)
    b.box(cols(-2, 2), (-3, 2), (25, 29), "Head", "black", layer=FLESH)
    # A tower: square walls, one unbroken slit, a grille below it, and battlements.
    b.box(cols(-3, 3), (-4, 3), (25, 30), "Head", "steelHelmet")
    b.box(cols(-3, 3), (-4, 3), (29, 30), "Head", "darkHelmet", layer=1)
    b.box(cols(-2, 2), (-4, -3), (27, 28), "Head", "eye", layer=FLESH)
    b.box(cols(1), (-4, -3), (25, 27), "Head", "darkHelmet", layer=1, mirror=True)
    for x in ((-3.5, -1.5), (-0.5, 0.5), (1.5, 3.5)):
        for y in ((-4, -3), (2, 3)):
            b.box(x, y, (30, 31), "Head", "steelHelmet")
    b.box((2.5, 3.5), (-1, 0), (30, 31), "Head", "steelHelmet", mirror=True)


def shield(b):
    bone = "LeftForearm"
    b.box((8.5, 9.5), (-2, 1), (13, 16), bone, "leather", layer=FLESH)  # the strap it hangs on
    # Two and a half studs of iron: a steel rim around one green field, narrowing downwards, its long edges bent back.
    for y, z in (((-5, 4), (11, 20)), ((-4, 3), (10, 11)), ((-3, 2), (9, 10)), ((-2, 1), (8, 9))):
        b.box((9.5, 10.5), y, z, bone, "steelShield")
    for y, z in (((-4, 3), (11, 19)), ((-3, 2), (10, 11)), ((-2, 1), (9, 10))):
        b.box((9.5, 10.5), y, z, bone, "greenShield", layer=1)
    for y in ((-5, -4), (3, 4)):
        b.box((8.5, 10.5), y, (11, 20), bone, "steelShield")
    # The tower stands out by one cell, so that a blow takes it off before the shield goes.
    for y, z in (((-3, 2), (11, 12)), ((-2, 1), (12, 16)), ((-3, 2), (16, 17)), ((-3, -2), (17, 18)), ((-1, 0), (17, 18)), ((1, 2), (17, 18))):
        b.box((10.5, 11.5), y, z, bone, "creamShield")


main()
