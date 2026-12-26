"""The arena as it stands, seen by a player: every part that VoxelLab/ArenaPlace builds, fighters in it, the light of
ArenaLight as near as a small renderer gets to it. Blender's axes are (-x, z, y) of Roblox.

  "$LUNE" run tools/localtest.luau --script Assets/Blender/Arena/dump_arena.luau > parts.txt      (in the repository's root)
  ../blender.sh view_arena.py -- --parts parts.txt --out view.png [--view start|above|side] [--size 1280x720]
"""
import argparse
import math
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "Framework")))

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
import stance  # noqa: E402
from charkit import render, soft  # noqa: E402

SWAP = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))
SUN = Vector((-0.51, 0.70, -0.40))  # ArenaLight's afternoon, reckoned from its ClockTime and GeographicLatitude

# (kit, weapon, x, z, degrees it is turned to the left of -Z)
CAST = {
    "start": [("Player", "Longsword", -4, 10, 180), ("Colossus", None, 0, 65, 0)],
    "fight": [("Player", "Longsword", -4, 10, 180), ("Raider", "Longsword", 2, 21, 20), ("Sentinel", "Spear", -15, 41, -10),
              ("Colossus", None, 0, 47, 0), ("Stalker", None, -19, 24, 30)],
}
CAST["above"] = CAST["side"] = CAST["fight"]
CAST["ways"] = [("Gladiator", "Gladius", -9, 40, 0)]


def linear(rgb, by=1.0):
    return tuple((c / 255) ** 2.2 * by for c in rgb)


def fighter(name, weapon, x, z, turn, y=0.0):
    _, made = stance.stand(os.path.join(stance.CORE, "Kits", name + ".luau"), weapon)
    at = Matrix.Translation(SWAP @ Vector((x, y, z))) @ (SWAP @ Matrix.Rotation(math.radians(turn), 3, "Y") @ SWAP).to_4x4()
    for ob in made:
        ob.matrix_world = at @ ob.matrix_world


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--parts", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--view", default="start")
    ap.add_argument("--size", default="1280x720")
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    os.environ["REVIEW"] = "fast"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    col = bpy.data.collections.new("Review")
    bpy.context.scene.collection.children.link(col)
    render.setup({"Reference": col}, 60)
    bpy.data.objects["Review_Floor"].hide_render = True
    for ob in stance.weapon_objects("Arena", Matrix.Identity(4), args.parts):
        if ob.name.startswith("Review_Floor"):
            ob.name = "Arena"
    text = open(args.parts, encoding="utf-8").read()
    if "-- COUNT" not in text:
        raise SystemExit("the parts are not complete")
    for kit, weapon, x, z, turn in CAST[args.view]:
        fighter(kit, weapon, x, z, turn, 12 if kit == "Stalker" else 0)

    lamps = [SWAP @ Vector((float(a), 5.4, float(c))) for a, _, c in re.findall(r"-- LAMP (\S+) (\S+) (\S+)", text)]
    rooms = []
    for turn in range(4):  # the chambers behind the gates: ArenaPlan.INSIDE + DEEP and so on
        about = Matrix.Rotation(turn * math.pi / 2, 3, "Z")
        a, b = about @ Vector((-8.6, 53, -0.1)), about @ Vector((8.6, 76, 20.1))
        rooms.append((tuple(min(p, q) for p, q in zip(a, b)), tuple(max(p, q) for p, q in zip(a, b))))
    soft.SCENE.update(
        rooms=rooms,
        sun=tuple(SWAP @ SUN), warm=(1.0, 0.93, 0.84), shade=linear((146, 148, 168)),
        haze=(linear((206, 184, 160)), 0.003, 60), sky=(linear((214, 192, 168)), linear((120, 138, 164))),
        lamps=[(tuple(p), linear((255, 206, 150), 0.7), 15) for p in lamps],
    )
    cam = bpy.context.scene.camera
    res = tuple(int(v) for v in args.size.split("x"))
    data = cam.data
    data.type, data.sensor_fit, data.angle = "PERSP", "VERTICAL", math.radians(70)  # Roblox's own field of view
    if args.view in ("start", "fight"):
        # Behind the first start, as the game holds it: 12.5 studs from the head, looking 12 degrees down.
        head, tilt = Vector((-4, 6.0, 10)), math.radians(12)
        way = Vector((0, -math.sin(tilt), math.cos(tilt)))
        eye = head - way * 12.5
    elif args.view == "above":
        eye, way = Vector((0, 125, -0.01)), Vector((0, -1, 0.0001))
    elif args.view == "ways":  # low over the ground along a kerb, and the backs of the near barricades
        eye, way = Vector((-3, 4.5, 2)), Vector((-0.25, -0.09, 1)).normalized()
    else:
        eye, way = Vector((62, 58, -78)), Vector((-46, -44, 58)).normalized()
    cam.location = SWAP @ eye
    cam.rotation_euler = (SWAP @ way).to_track_quat("-Z", "Y").to_euler()
    bpy.context.view_layer.update()
    soft.render(os.path.abspath(args.out), *res)
    print("VIEW_OK", args.out)


main()
