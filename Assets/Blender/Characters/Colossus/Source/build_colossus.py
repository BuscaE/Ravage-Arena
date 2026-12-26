"""Colossus: a giant that stone has grown over, a hill that walks. Pale slabs lie on dark flesh; on its shoulders stand
menhirs higher than the small head, which sits in a hollow of the chest. The left arm has
grown into a club. A jagged crack in the breastplate shows the light it lives by.

  blender --background --factory-startup --python-exit-code 1 --python build_colossus.py

Coordinates are cells of 0.5 studs (charkit/voxparts.py): +X its left, -Y its front, z up from the ground. Every slab is a
plate one cell thick with a whole body under it. On the legs they go around front and both sides and leave the back open:
that is the weak spot a player is meant to find (docs/asset-contract.md, "Where plates have to be").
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
    "Pelvis": (0, 0.5, 12), "Torso": (0, 0.5, 14), "Neck": (0, -1.5, 23), "Head": (0, -1.5, 24), "Crown": (0, -1.5, 28),
    "Core": (0, -1.5, 20),
    "LeftUpperArm": (9.5, 0.5, 22), "LeftForearm": (9.5, 0.5, 16), "LeftHand": (9.5, 0.5, 11), "LeftHandTip": (9.5, 0.5, 6),
    "LeftThigh": (3.5, 0.5, 12), "LeftShin": (3.5, 0.5, 7), "LeftFoot": (3.5, 0.5, 3), "LeftToe": (3.5, -4, 1),
}
STONE, EDGE = (158, 158, 168), (108, 108, 122)
FLESH = 10  # layer: the body lies on top, the slabs are larger boxes around it


def main():
    b = Builder("Colossus", 3200, (255, 92, 36), JOINTS, anatomy="Colossus")
    b.paint("flesh", (66, 40, 54))
    b.paint("deep", (46, 28, 42))
    b.paint("fist", (84, 84, 100), "Slate", 200)  # hard, but no plate: it goes with the hand
    b.paint("club", STONE, "Slate", 200)
    b.paint("core", (255, 60, 190), "Neon")
    for plate in ("Chest", "Back", "LeftShoulder", "RightShoulder", "LeftThigh", "RightThigh", "LeftShin", "RightShin"):
        b.paint("stone" + plate, STONE, "Slate", 255, plate)
        b.paint("edge" + plate, EDGE, "Slate", 255, plate)

    trunk(b)
    head(b)
    for side, s in (("Left", 1), ("Right", -1)):
        arm(b, side, s)
        leg(b, side, s)
    chest(b)
    back(b)

    b.save(os.path.join(HERE, "Colossus.blend"))
    export_kit.export(report_path=os.path.join(HERE, "..", "Documentation", "Kit_Report.json"))


def trunk(b):
    b.box(cols(-5, 5), (-2, 3), (12, 13), "Pelvis", "flesh", layer=FLESH)
    b.box(cols(-4, 4), (-2, 3), (13, 14), "Pelvis", "flesh", layer=FLESH)
    b.box(cols(-4, 4), (-2, 3), (14, 16), "Torso", "deep", layer=FLESH)
    b.box(cols(-5, 5), (-3, 3), (16, 18), "Torso", "flesh", layer=FLESH)
    b.box(cols(-6, 6), (-3, 4), (18, 23), "Torso", "flesh", layer=FLESH)
    # The hollow for the head: walls beside it and behind it.
    b.box(cols(-6, 6), (1, 4), (23, 26), "Torso", "deep", layer=FLESH)
    b.box(cols(4, 6), (-3, 1), (23, 26), "Torso", "flesh", layer=FLESH, mirror=True)
    b.box(cols(-1, 1), (-3, 0), (18, 22), "Core", "core", layer=FLESH + 1)


def head(b):
    b.box(cols(-2, 2), (-3, 0), (23, 24), "Neck", "deep", layer=FLESH)
    b.box(cols(-2, 2), (-3, 0), (24, 28), "Head", "flesh", layer=FLESH)
    b.box(cols(-2, 2), (-4, -3), (27, 28), "Head", "flesh", layer=FLESH)  # the brow
    b.decal(cols(-2, 2), (-3, -2), (25, 27), "deep", "Head")
    b.decal(cols(1), (-3, -2), (26, 27), "core", "Head", mirror=True)


def arm(b, side, s):
    def x(a, z):
        return tuple(sorted((s * a, s * z)))

    upper, fore, hand = side + "UpperArm", side + "Forearm", side + "Hand"
    b.box(x(6.5, 11.5), (-1, 3), (20, 24), upper, "flesh", layer=FLESH)
    b.box(x(7.5, 11.5), (-1, 3), (16, 20), upper, "flesh", layer=FLESH)
    b.box(x(7.5, 11.5), (-1, 3), (11, 16), fore, "deep", layer=FLESH)
    stone, edge = "stone" + side + "Shoulder", "edge" + side + "Shoulder"
    if s > 0:
        # Stone from the elbow down, thicker towards the end.
        b.box(x(7.5, 12.5), (-2, 4), (12, 14), fore, "club", layer=FLESH)
        b.box(x(7.5, 13.5), (-2, 4), (11, 12), fore, "club", layer=FLESH)
        b.box(x(7.5, 13.5), (-2, 4), (6, 11), hand, "club", layer=FLESH)
        b.box(x(8.5, 12.5), (-1, 3), (5, 6), hand, "fist", layer=FLESH)
        b.decal(x(7.5, 10.5), (-3, 5), (8, 9), "fist", hand)
        b.decal(x(10.5, 13.5), (-3, 5), (9, 10), "fist", hand)
        # A boulder on the shoulder.
        b.box(x(7.5, 12.5), (-2, 4), (19, 25), upper, stone)
        b.box(x(9.5, 12.5), (-1, 3), (25, 26), upper, stone)
        b.box(x(9.5, 12.5), (-2, 4), (18, 19), upper, edge)
        b.box(x(7.5, 9.5), (-2, 4), (20, 21), upper, edge, layer=1)
    else:
        b.box(x(7.5, 12.5), (-2, 3), (8, 11), hand, "fist", layer=FLESH)
        b.box(x(8.5, 12.5), (-2, 3), (7, 8), hand, "fist", layer=FLESH)
        # The other slab broke off long ago; what is left covers the joint.
        b.box(x(7.5, 12.5), (-2, 4), (21, 25), upper, stone)
        b.box(x(9.5, 12.5), (-2, 4), (20, 21), upper, edge)
        b.box(x(9.5, 11.5), (0, 2), (25, 26), upper, edge)


def leg(b, side, s):
    def x(a, z):
        return tuple(sorted((s * a, s * z)))

    thigh, shin, foot = side + "Thigh", side + "Shin", side + "Foot"
    b.box(x(1.5, 5.5), (-2, 3), (7, 12), thigh, "flesh", layer=FLESH)
    b.box(x(1.5, 5.5), (-2, 3), (3, 7), shin, "deep", layer=FLESH)
    b.box(x(1.5, 5.5), (-2, 3), (0, 3), foot, "deep", layer=FLESH)
    b.box(x(1.5, 5.5), (-4, -2), (0, 2), foot, "fist", layer=FLESH)
    b.box(x(1.5, 2.5), (-5, -4), (0, 1), foot, "fist", layer=FLESH)
    b.box(x(3.5, 5.5), (-5, -4), (0, 1), foot, "fist", layer=FLESH)
    # Front and both sides, from the hip to the instep without a gap; one empty column between the two legs.
    b.box(x(0.5, 6.5), (-3, 2), (7, 12), thigh, "stone" + thigh)
    b.box(x(0.5, 6.5), (-3, 2), (3, 7), shin, "stone" + shin)
    b.box(x(0.5, 6.5), (-3, 2), (2, 3), foot, "edge" + shin)
    # One crack each, never the same on both legs.
    cracks = {thigh: ((0.5, 3.5, 8, 9), (3.5, 6.5, 9, 10))}
    if s < 0:
        cracks = {shin: ((0.5, 2.5, 5, 6), (2.5, 6.5, 6, 7))}
    for bone, bars in cracks.items():
        for x0, x1, z0, z1 in bars:
            b.box(x(x0, x1), (-3, 2), (z0, z1), bone, "edge" + bone, layer=1)
    # The kneecap rises over the joint, or a bent leg would show a bare gap in front.
    b.box(x(2.5, 5.5), (-4, -3), (5, 8), shin, "stone" + shin)


def chest(b):
    # A slab with broken corners. Its crack opens before the core.
    open_cells = {(1, 21), (1, 20), (0, 20), (0, 19), (-1, 19), (-1, 18)}
    rows = {16: (-2, 4), 17: (-4, 5), 18: (-5, 5), 19: (-6, 6), 20: (-6, 6), 21: (-6, 6), 22: (-6, 5), 23: (-6, 4)}
    dark = {(2, 22), (2, 23), (3, 23), (-2, 17), (-2, 16), (-3, 17), (4, 17), (5, 18), (-6, 19), (-5, 18), (-6, 23), (5, 22), (4, 23)}
    for z, (x0, x1) in rows.items():
        row = [k for k in range(x0, x1 + 1) if (k, z) not in open_cells]
        while row:
            n = 1
            while n < len(row) and row[n] == row[0] + n and ((row[n], z) in dark) == ((row[0], z) in dark):
                n += 1
            b.box(cols(row[0], row[n - 1]), (-4, -3), (z, z + 1), "Torso", "edgeChest" if (row[0], z) in dark else "stoneChest")
            row = row[n:]


def back(b):
    b.box(cols(-4, 3), (4, 5), (17, 18), "Torso", "edgeBack")
    b.box(cols(-6, 6), (4, 5), (18, 26), "Torso", "stoneBack")
    for x0, x1, z in ((-6, -3, 21), (-3, 0, 20), (1, 1, 21), (1, 6, 22)):
        b.box(cols(x0, x1), (4, 5), (z, z + 1), "Torso", "edgeBack", layer=1)
    # Standing stones, chipped and apart from each other: a ridge that falls from his right shoulder to his left.
    for x0, x1, y0, z0, z1, look in (
            (-8, -5, 2, 26, 30, "stone"), (-8, -6, 2, 30, 33, "stone"), (-7, -6, 2, 33, 34, "edge"),
            (-3, -1, 3, 26, 29, "stone"), (-3, -2, 3, 29, 30, "edge"),
            (4, 6, 2, 26, 30, "stone"), (5, 6, 2, 30, 31, "edge")):
        b.box(cols(x0, x1), (y0, 5), (z0, z1), "Torso", look + "Back")
    b.box(cols(-8, -7), (2, 5), (28, 29), "Torso", "edgeBack", layer=1)
    b.box(cols(-6, -5), (2, 5), (29, 30), "Torso", "edgeBack", layer=1)


main()
