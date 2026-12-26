"""Bend a kit's joints the way the game does (every cell follows one bone rigidly) to see what opens or tears.

  blender --background --factory-startup --python-exit-code 1 --python pose_kit.py -- --kit <Name.luau> --out <sheet.jpg>

Right arm raised 150 with the elbow at 120, left leg at hip 90 and knee 110, torso twisted 40 degrees. Top row:
the whole body; bottom row: shoulder, elbow, hip and knee from the side.
"""
import argparse
import math
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
import export_kit  # noqa: E402
import render_kit  # noqa: E402
from charkit import render  # noqa: E402

POSE = {"Torso": ("Z", 40), "RightUpperArm": ("X", -150), "RightForearm": ("X", -120),
        "LeftThigh": ("X", -90), "LeftShin": ("X", 110)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--kit", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit = render_kit.read_kit(os.path.abspath(args.kit))
    s, (sx, sy, _) = kit["voxel"], kit["size"]
    height = sy * s
    col = bpy.data.collections.new("Review")
    bpy.context.scene.collection.children.link(col)
    render.setup({"Reference": col}, max(height, 6))

    text = open(args.kit, encoding="utf-8").read()
    pivots = {}
    for name in kit["bones"]:
        start = text.index(f'{{ "{name}", ')
        x, y, z = (float(v) for v in text[start:text.index("}", start)].split(",")[2:])
        pivots[name] = Vector(((sx / 2 - x) * s, (z - kit["size"][2] / 2) * s, y * s))

    world, objects = {}, {}
    for name, parent in export_kit.ANATOMY.bones:
        matrix = world[parent].copy() if parent else Matrix.Identity(4)
        if name in POSE:
            axis, angle = POSE[name]
            p = pivots[name]
            matrix = (matrix @ Matrix.Translation(p) @ Matrix.Rotation(math.radians(angle), 4, axis)
                      @ Matrix.Translation(-p))
        world[name] = matrix
        others = tuple(b for b in kit["bones"] if b != name)
        objects[name] = render_kit.kit_object(kit, name, hide=others, ember=False)
        objects[name].matrix_world = matrix

    tmp, shots = tempfile.mkdtemp(), []
    for view, azimuth in (("front", -30), ("right", -90), ("left", 90), ("back", 160)):
        shots.append(os.path.join(tmp, view + ".png"))
        render.shot(shots[-1], azimuth, (0, 0, height * 0.55), height * 1.45, 10, (600, 800))
    row = os.path.join(tmp, "row.png")
    render.sheet(shots, row, 4)
    # Only the two sides of each joint, so nothing else stands in front of it.
    close = []
    for joint, azimuth, shown in (("RightUpperArm", -90, ("Torso", "RightUpperArm", "RightForearm")),
                                  ("RightForearm", -90, ("RightUpperArm", "RightForearm", "RightHand")),
                                  ("LeftThigh", 90, ("Pelvis", "LeftThigh", "LeftShin")),
                                  ("LeftShin", 90, ("LeftThigh", "LeftShin", "LeftFoot"))):
        for name, ob in objects.items():
            ob.hide_render = name not in shown
        close.append(os.path.join(tmp, joint + ".png"))
        render.shot(close[-1], azimuth, world[joint] @ pivots[joint], height * 0.5, 8, (600, 600))
    lower = os.path.join(tmp, "close.png")
    render.sheet(close, lower, 4)
    render_kit.stack([row, lower], os.path.abspath(args.out))
    print("POSE_OK", args.out)


main()
