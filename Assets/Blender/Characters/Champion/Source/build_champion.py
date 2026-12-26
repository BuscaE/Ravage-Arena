"""Champion: the best of them, and he knows it. Heroic proportions, ivory plate edged with gold over black, one winged
temple, one great pauldron on the sword side and half a cape over the other. Plate covers head, throat, chest, sword shoulder
and shins; elbows, thighs, waist, the caped arm and the back are open to whoever finds the angle.

  blender --background --factory-startup --python-exit-code 1 --python build_champion.py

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
    "Pelvis": (0, 0, 15), "Torso": (0, 0, 17), "Neck": (0, -0.5, 24), "Head": (0, -0.5, 25), "Crown": (0, -0.5, 30),
    "LeftUpperArm": (7, -0.5, 23), "LeftForearm": (7, -0.5, 17), "LeftHand": (7, -0.5, 12), "LeftHandTip": (7, -0.5, 9),
    "LeftThigh": (2, 0, 15), "LeftShin": (2, 0, 8), "LeftFoot": (2, 0, 2), "LeftToe": (2, -3, 1),
}
IVORY, GOLD = (236, 230, 214), (232, 178, 62)
FLESH = 10  # layer of the body: armour is modelled around it on lower ones


def main():
    b = Builder("Champion", 2000, (255, 92, 36), JOINTS)
    b.paint("black", (34, 32, 42), "Fabric")
    b.paint("cape", (92, 44, 128), "Fabric")
    b.paint("ivory", IVORY)
    b.paint("gold", GOLD, "Metal")
    b.paint("eye", (214, 240, 255), "Neon")
    for plate in ("Helmet", "Collar", "Chest", "RightShoulder", "LeftShin", "RightShin"):
        b.paint("ivory" + plate, IVORY, "Metal", 200, plate)
        b.paint("gold" + plate, GOLD, "Metal", 200, plate)

    legs(b)
    trunk(b)
    arms(b)
    head(b)
    cape(b)

    b.save(os.path.join(HERE, "Champion.blend"))
    export_kit.export(report_path=os.path.join(HERE, "..", "Documentation", "Kit_Report.json"))


def legs(b):
    both = dict(mirror=True)
    b.box((0.5, 3.5), (-2, 2), (8, 15), "LeftThigh", "black", layer=FLESH, **both)
    b.box((0.5, 3.5), (-2, 2), (2, 8), "LeftShin", "black", layer=FLESH, **both)
    b.box((0.5, 3.5), (-3, 2), (0, 2), "LeftFoot", "ivory", layer=FLESH, **both)
    b.box((0.5, 3.5), (-4, -3), (0, 1), "LeftFoot", "gold", layer=FLESH, **both)
    for side, x in (("Left", (0.5, 3.5)), ("Right", (-3.5, -0.5))):
        b.box(x, (-3, -2), (2, 8), side + "Shin", "ivory" + side + "Shin")
        b.box(x, (-3, -2), (6, 8), side + "Shin", "gold" + side + "Shin", layer=1)
    # Hip plates at the sides, a purple cloth between them.
    b.box((3.5, 4.5), (-3, 2), (11, 15), "LeftThigh", "ivory", **both)
    b.box((3.5, 4.5), (-3, 2), (11, 12), "LeftThigh", "gold", layer=1, **both)
    b.box((2.5, 3.5), (-3, -2), (12, 15), "LeftThigh", "ivory", **both)
    for side, z in (("Left", 9), ("Right", 7)):
        b.box((0.5, 2.5) if side == "Left" else (-2.5, -0.5), (-3, -2), (z, 15), side + "Thigh", "cape")


def trunk(b):
    b.box(cols(-3, 3), (-2, 2), (15, 17), "Pelvis", "black", layer=FLESH)
    b.box(cols(-3, 3), (-3, -2), (16, 17), "Pelvis", "gold", layer=FLESH)
    b.box(cols(-1, 1), (-3, -2), (15, 16), "Pelvis", "gold", layer=FLESH)
    b.box(cols(-2, 2), (-2, 2), (17, 19), "Torso", "black", layer=FLESH)
    b.box(cols(-4, 4), (-2, 2), (19, 24), "Torso", "black", layer=FLESH)
    b.box(cols(-2, 2), (-3, -2), (17, 19), "Torso", "ivory", layer=FLESH)
    # Cuirass: a broad chest that narrows in a point, gold at the collar and along the lower edge.
    b.box(cols(-4, 4), (-3, -2), (21, 24), "Torso", "ivoryChest")
    b.box(cols(-3, 3), (-4, -2), (20, 23), "Torso", "ivoryChest")
    b.box(cols(-4, 4), (-3, -2), (20, 21), "Torso", "goldChest")
    b.box(cols(-2, 2), (-3, -2), (19, 20), "Torso", "goldChest")
    b.box(cols(-4, 4), (-3, -2), (23, 24), "Torso", "goldChest", layer=1)


def arms(b):
    both = dict(mirror=True)
    b.box((4.5, 5.5), (-2, 1), (21, 24), "LeftUpperArm", "black", layer=FLESH, **both)
    b.box((5.5, 8.5), (-2, 1), (17, 24), "LeftUpperArm", "black", layer=FLESH, **both)
    b.box((5.5, 8.5), (-2, 1), (12, 17), "LeftForearm", "ivory", layer=FLESH, **both)
    b.box((5.5, 8.5), (-2, 1), (15, 16), "LeftForearm", "gold", layer=FLESH + 1, **both)
    b.box((5.5, 8.5), (-2, 1), (9, 12), "LeftHand", "black", layer=FLESH, **both)
    # The sword shoulder: three overlapping plates, the top one swept up and outwards.
    p, g = "ivoryRightShoulder", "goldRightShoulder"
    b.box((-9.5, -5.5), (-3, 2), (19, 21), "RightUpperArm", p)
    b.box((-9.5, -5.5), (-3, 2), (19, 20), "RightUpperArm", g, layer=1)
    b.box((-10.5, -5.5), (-4, 3), (21, 24), "RightUpperArm", p)
    b.box((-10.5, -5.5), (-4, 3), (21, 22), "RightUpperArm", g, layer=1)
    b.box((-10.5, -5.5), (-3, 2), (24, 25), "RightUpperArm", p)
    b.box((-11.5, -8.5), (-2, 1), (25, 26), "RightUpperArm", p)
    b.box((-11.5, -10.5), (-2, 1), (24, 27), "RightUpperArm", g)


def head(b):
    b.box(cols(-1, 1), (-2, 1), (24, 25), "Neck", "black", layer=FLESH)
    # A collar closes the gap between helm and cuirass, but not behind.
    b.box(cols(-2, 2), (-3, -2), (24, 25), "Neck", "goldCollar")
    b.box(cols(2), (-2, 1), (24, 25), "Neck", "goldCollar", mirror=True)
    b.box(cols(-2, 2), (-3, 2), (25, 29), "Head", "black", layer=FLESH)
    # A small smooth helm: closed cheeks, a black visor with cold eyes, a gold brow that runs back over the skull.
    b.box(cols(-2, 2), (-4, 3), (28, 30), "Head", "ivoryHelmet")
    b.box((2.5, 3.5), (-4, 3), (25, 29), "Head", "ivoryHelmet", mirror=True)
    b.box(cols(-2, 2), (2, 3), (25, 28), "Head", "ivoryHelmet")
    b.box((0.5, 2.5), (-4, -3), (25, 27), "Head", "ivoryHelmet", mirror=True)
    b.box(cols(0), (-5, 4), (29, 31), "Head", "goldHelmet", layer=1)
    b.box(cols(0), (-5, -4), (28, 29), "Head", "goldHelmet", layer=1)
    b.decal(cols(1, 2), (-3, -2), (27, 28), "eye", "Head", mirror=True)
    # One golden wing, on his left only, spreading away from the head as it rises.
    for x, y, z0, z1 in ((3.5, -1, 27, 29), (3.5, 0, 27, 30), (3.5, 1, 27, 30), (3.5, 2, 28, 30), (4.5, 0, 29, 31),
                         (4.5, 1, 29, 32), (4.5, 2, 29, 32), (4.5, 3, 30, 32), (5.5, 2, 31, 32), (5.5, 3, 31, 32),
                         (5.5, 4, 31, 32)):
        b.box((x, x + 1), (y, y + 1), (z0, z1), "Head", "goldHelmet")


def cape(b):
    # Over the left shoulder it follows the arm; the rest hangs from the back, longer on the left.
    b.box((5.5, 9.5), (-3, 2), (20, 24), "LeftUpperArm", "cape")
    b.box((5.5, 9.5), (-3, 2), (24, 25), "LeftUpperArm", "cape")
    b.box((8.5, 9.5), (-2, 2), (17, 20), "LeftUpperArm", "cape")
    b.box((5.5, 7.5), (-4, -3), (22, 24), "LeftUpperArm", "gold")
    for k, z in zip(range(-2, 6), (13, 12, 11, 10, 8, 7, 6, 5)):
        b.box(cols(k), (2, 3), (max(z, 17), 24), "Torso", "cape")
        b.box(cols(k), (3, 4), (max(z, 11), 20), "Torso", "cape")
        if z < 13:
            b.box(cols(k), (4, 5), (z, 13), "Torso", "cape")
            b.box(cols(k), (4, 5), (z, z + 1), "Torso", "gold", layer=1)


main()
