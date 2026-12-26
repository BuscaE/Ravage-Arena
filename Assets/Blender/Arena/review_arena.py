"""Review sheet of the set pieces: each beside the Player, then all of them together as a player sees them.

  blender --background --factory-startup --python-exit-code 1 --python review_arena.py -- --out Documentation/Arena_Review.jpg
"""
import argparse
import math
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "Framework")))

import bpy  # noqa: E402
from mathutils import Matrix  # noqa: E402
import render_kit  # noqa: E402
import stance  # noqa: E402
from charkit import render  # noqa: E402

PIECES = os.path.normpath(os.path.join(HERE, "..", "..", "..", "src", "ServerStorage", "VoxelLab", "ArenaPieces"))
HIGH = {"Wall": 26, "Gate": 30, "Pillar": 12, "Barricade": 6, "Brazier": 6, "Banner": 14}


def place(name, x=0.0, y=0.0, z=0.0, turn=0.0):
    """x: to the left of whoever looks into the arena from the wall, y: away from it, z: up (Blender axes)."""
    at = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(turn), 4, "Z")
    return stance.weapon_objects(name, at, os.path.join(PIECES, name + ".luau"))


def fighter(name, x, y, z=0.0, turn=0.0, weapon=None):
    _, made = stance.stand(os.path.join(stance.CORE, "Kits", name + ".luau"), weapon)
    at = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(turn), 4, "Z")
    for ob in made:
        ob.matrix_world = at @ ob.matrix_world
    return made


def clear(objects):
    for ob in objects:
        ob.hide_render = True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    col = bpy.data.collections.new("Review")
    bpy.context.scene.collection.children.link(col)
    render.setup({"Reference": col}, 60)
    tmp, shots, rows = tempfile.mkdtemp(), [], []
    for name, high in HIGH.items():
        wide = max(high, 24 if high > 20 else 14)
        made = place(name, z=high - 1 if name == "Banner" else 0.0)
        made += fighter("Player", -wide * 0.36, -6, weapon="Longsword")
        shots.append(os.path.join(tmp, name + ".png"))
        render.shot(shots[-1], 28, (0, 0, high * 0.5), wide * 1.25, 10, (530, 530))
        clear(made)
    rows.append(os.path.join(tmp, "pieces.png"))
    render.sheet(shots, rows[-1], 3)

    # One side of the arena with everything in its place.
    place("Gate")
    for side in (-1, 1):
        place("Wall", side * 20)
        place("Wall", side * 40)
        place("Banner", side * 20, z=22.6)
        place("Brazier", side * 10, -7)
    place("Pillar", 21, -13)
    place("Barricade", -14, -18, turn=14)
    fighter("Colossus", 0, -3)
    fighter("Stalker", 21, -13, 12, 20)
    fighter("Player", -6, -34, 0, 170, "Longsword")
    fighter("Raider", -14, -11, 0, 10, "Katana")
    cam = bpy.context.scene.camera.data
    cam.type, cam.sensor_fit, cam.angle = "PERSP", "VERTICAL", math.radians(70)
    rows.append(os.path.join(tmp, "arena.png"))
    render.shot(rows[-1], -10, (3, -14, 11), 60, 5, (1600, 900))
    render_kit.stack(rows, os.path.abspath(args.out))
    print("REVIEW_OK", args.out)


main()
