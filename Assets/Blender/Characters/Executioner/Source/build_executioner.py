"""Executioner: the condemned's last hour, with a cracked iron bell for a head and one red eye in the crack. Slab shoulders and a black breastplate over
an ashen body, long bare arms, an apron the colour of dried blood. Iron stops a blade on bell and shoulders and around
the front and sides of the trunk; the arms and the bare back do not. His blade is long: the place to be is close to him.

  blender --background --factory-startup --python-exit-code 1 --python build_executioner.py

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
    "Pelvis": (0, 0, 14), "Torso": (0, 0, 16), "Neck": (0, -0.5, 25), "Head": (0, -0.5, 26), "Crown": (0, -0.5, 33),
    "LeftUpperArm": (9.5, 0, 23), "LeftForearm": (9.5, 0, 17), "LeftHand": (9.5, 0, 11), "LeftHandTip": (9.5, 0, 7),
    "LeftThigh": (3.5, 0, 14), "LeftShin": (3.5, 0, 8), "LeftFoot": (3.5, 0, 2), "LeftToe": (3.5, -4, 1),
}
IRON, EDGE = (50, 50, 60), (92, 94, 108)
FLESH = 10  # layer of the body: armour is modelled around it on lower ones


def main():
    b = Builder("Executioner", 3200, (255, 92, 36), JOINTS)
    b.paint("ash", (164, 154, 150))
    b.paint("black", (36, 34, 42), "Fabric")
    b.paint("blood", (82, 30, 28), "Fabric")
    b.paint("leather", (64, 42, 36), "Fabric")
    b.paint("iron", IRON, "Metal")
    b.paint("dark", (16, 15, 20), "Fabric")
    b.paint("eye", (255, 40, 48), "Neon")
    for plate in ("Chest", "LeftShoulder", "RightShoulder"):
        b.paint("iron" + plate, IRON, "Metal", 210, plate)
        b.paint("edge" + plate, EDGE, "Metal", 210, plate)
    b.paint("bloodChest", (82, 30, 28), "Fabric", 100, "Chest")
    b.paint("bellHelmet", (58, 57, 68), "Metal", 210, "Helmet")
    b.paint("lipHelmet", (150, 112, 62), "Metal", 210, "Helmet")

    legs(b)
    trunk(b)
    arms(b)
    head(b)

    b.save(os.path.join(HERE, "Executioner.blend"))
    export_kit.export(report_path=os.path.join(HERE, "..", "Documentation", "Kit_Report.json"))


def legs(b):
    both = dict(mirror=True)
    b.box((1.5, 5.5), (-2, 2), (8, 14), "LeftThigh", "black", layer=FLESH, **both)
    b.box((1.5, 5.5), (-2, 2), (2, 8), "LeftShin", "black", layer=FLESH, **both)
    b.box((1.5, 5.5), (-4, 2), (0, 2), "LeftFoot", "iron", layer=FLESH, **both)
    # The apron hangs in two halves, each with its leg, ending at the knee so that it does not stand out when he lifts it; black cloth at the sides and behind.
    b.box((0.5, 4.5), (-4, -3), (7, 14), "LeftThigh", "blood", **both)
    b.box((0.5, 5.5), (-3, -2), (9, 14), "LeftThigh", "blood", **both)
    b.box((5.5, 6.5), (-3, 2), (8, 14), "LeftThigh", "black", **both)
    b.box((0.5, 6.5), (2, 3), (7, 14), "LeftThigh", "black", **both)
    b.box((-2.5, -0.5), (-4, -3), (5, 7), "RightThigh", "blood")
    b.box((2.5, 4.5), (-4, -3), (6, 7), "LeftThigh", "blood")


def trunk(b):
    b.box(cols(-5, 5), (-3, 2), (14, 16), "Pelvis", "leather", layer=FLESH)
    b.box(cols(-1, 1), (-4, -3), (14, 16), "Pelvis", "iron", layer=FLESH)
    # From a narrow waist to a back like a door.
    for half, back, z in ((4, 2, (16, 19)), (5, 3, (19, 21)), (6, 3, (21, 25))):
        b.box(cols(-half + 1, half - 1), (-2, back), z, "Torso", "ash", layer=FLESH)
        b.box(cols(-half, half), (1, back), z, "Torso", "ash", layer=FLESH)
        b.box(cols(-half, half), (-3, 1), z, "Torso", "ironChest")
    b.box(cols(-6, 6), (-2, 3), (21, 25), "Torso", "ash", layer=FLESH)  # where the arms are joined on
    # One cell of iron goes around front and sides from the belt to the arms: an open layer there would let one slash
    # through the whole trunk. On it the upper apron and the heavy plate.
    b.box(cols(-3, 3), (-4, -3), (16, 19), "Torso", "bloodChest")
    b.box(cols(-5, 5), (-4, -3), (20, 25), "Torso", "ironChest")
    b.box(cols(-4, 4), (-5, -4), (22, 25), "Torso", "ironChest")
    b.box(cols(-4, 4), (-4, -3), (19, 20), "Torso", "edgeChest")
    b.box(cols(-3, 3), (-5, -4), (21, 22), "Torso", "edgeChest")
    # Behind, only the crossed straps that hold it.
    for k in range(-5, 6):
        for z in {21 + int(k / 2), 21 - int(k / 2)}:
            b.decal(cols(k), (2, 3), (z, z + 2), "black", "Torso")


def arms(b):
    both = dict(mirror=True)
    b.box((6.5, 7.5), (-2, 2), (21, 25), "LeftUpperArm", "ash", layer=FLESH, **both)
    b.box((7.5, 11.5), (-2, 2), (17, 25), "LeftUpperArm", "ash", layer=FLESH, **both)
    b.box((7.5, 11.5), (-2, 2), (11, 17), "LeftForearm", "ash", layer=FLESH, **both)
    b.box((7.5, 11.5), (-2, 2), (7, 11), "LeftHand", "black", layer=FLESH, **both)
    b.box((7.5, 11.5), (-2, 2), (11, 15), "LeftForearm", "black", layer=FLESH + 1, **both)
    b.box((7.5, 11.5), (-3, 2), (12, 14), "LeftForearm", "leather", layer=FLESH + 2, **both)
    # Two slabs per shoulder, the upper one wider than the man.
    for side, sign in (("Left", 1), ("Right", -1)):
        def x(a, c):
            return (sign * a, sign * c) if sign > 0 else (-c, -a)
        b.box(x(7.5, 12.5), (-3, 3), (21, 23), side + "UpperArm", "iron" + side + "Shoulder")
        b.box(x(7.5, 13.5), (-4, 4), (23, 26), side + "UpperArm", "iron" + side + "Shoulder")
        b.box(x(12.5, 13.5), (-4, 4), (23, 24), side + "UpperArm", "edge" + side + "Shoulder", layer=1)
        b.box(x(7.5, 13.5), (-4, -3), (23, 24), side + "UpperArm", "edge" + side + "Shoulder", layer=1)
        b.box(x(7.5, 13.5), (3, 4), (23, 24), side + "UpperArm", "edge" + side + "Shoulder", layer=1)
        b.box(x(8.5, 12.5), (-3, 3), (26, 27), side + "UpperArm", "iron" + side + "Shoulder")


def head(b):
    b.box(cols(-1, 1), (-3, 1), (25, 26), "Neck", "ash", layer=FLESH)
    b.box(cols(-2, 2), (-3, 2), (26, 31), "Head", "dark", layer=FLESH)
    # The bell covers the head down to the shoulders: a bright worn lip, a long waist, a shoulder and the ring it once
    # hung from. Its front is left open along the crack, and the one eye burns in the dark behind it.
    b.box(cols(-4, 4), (3, 4), (26, 28), "Head", "lipHelmet")
    b.box((3.5, 4.5), (-4, 3), (26, 28), "Head", "lipHelmet", mirror=True)
    b.box((2.5, 3.5), (-3, 3), (26, 33), "Head", "bellHelmet", mirror=True)
    b.box(cols(-3, 3), (2, 3), (26, 33), "Head", "bellHelmet")
    b.box(cols(-2, 2), (-3, 3), (31, 34), "Head", "bellHelmet")
    b.box((2.5, 3.5), (-4, 3), (28, 29), "Head", "bellHelmet", mirror=True)
    b.box(cols(-3, 3), (3, 4), (28, 29), "Head", "bellHelmet")
    # row by row: the crack's first and last column
    for z0, z1, first, last in ((26, 28, 1, 1), (28, 29, 0, 1), (29, 31, 0, 1), (31, 32, -1, 0), (32, 33, -1, -1)):
        for x in ((-2.5, first - 0.5), (last + 0.5, 2.5)):
            b.box(x, (-4, -3), (z0, z1), "Head", "bellHelmet")
        if z0 == 26:
            b.box((-4.5, first - 0.5), (-5, -4), (z0, z1), "Head", "lipHelmet")
            b.box((last + 0.5, 4.5), (-5, -4), (z0, z1), "Head", "lipHelmet")
    b.box(cols(-1, 1), (-1, 0), (34, 35), "Head", "lipHelmet")
    b.decal(cols(0, 1), (-3, -2), (29, 31), "eye", "Head")


main()
