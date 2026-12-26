"""The arena as it stands, seen by a player: every part that VoxelLab/ArenaPlace builds, fighters in it, the light of
ArenaLight as near as a small renderer gets to it. Blender's axes are (-x, z, y) of Roblox.

  ./view.sh Colosseum OldRing 1 0 start,above       arena, layout, number of the trap set, how far its traps have moved, views
  ../blender.sh view_arena.py -- --parts parts.txt --out view.png --eye 0,6,-20 --to 0,4,0 --cast "Player:Longsword:0,0,180; Colossus::0,30,0"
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
# What ArenaLight says of each arena, as near as this renderer gets: direction to the sun (from ClockTime and GeographicLatitude), its
# colour, the shade, the haze (colour, share per stud, studs from which on), the sky (horizon, overhead).
MOODS = {
    "Colosseum": ((-0.51, 0.70, -0.40), (1.0, 0.93, 0.84), (146, 148, 168), ((206, 184, 160), 0.003, 60), ((214, 192, 168), (120, 138, 164))),
    "Underground": ((-0.13, 0.95, -0.29), (0.42, 0.44, 0.45), (105, 112, 124), ((62, 70, 74), 0.006, 50), ((24, 28, 32), (14, 16, 18))),
    "Nexus": ((-0.12, 0.97, -0.22), (0.70, 0.70, 0.67), (118, 119, 124), ((40, 41, 44), 0.004, 70), ((24, 25, 28), (12, 12, 14))),
    "Wasteland": ((0.56, 0.62, -0.42), (1.0, 0.95, 0.88), (138, 138, 150), ((168, 158, 152), 0.005, 60), ((176, 164, 156), (112, 112, 122))),
}

# (kit, weapon, x, z, degrees it is turned to the left of -Z)
CAST = {
    "start": [("Player", "Longsword", -4, 10, 180), ("Colossus", None, 0, 65, 0)],
    "fight": [("Player", "Longsword", -4, 10, 180), ("Raider", "Longsword", 2, 21, 20), ("Sentinel", "Spear", -15, 41, -10),
              ("Colossus", None, 0, 47, 0), ("Stalker", None, -19, 24, 30)],
}
CAST["above"] = CAST["side"] = CAST["fight"]
CAST["ways"] = [("Gladiator", "Gladius", -9, 40, 0)]


CAST["plan"] = []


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
    ap.add_argument("--eye", help="x,y,z in studs, Roblox axes; with --to instead of a view")
    ap.add_argument("--to")
    ap.add_argument("--cast", help="kit:weapon:x,z,degrees[,height]; ...")
    ap.add_argument("--size", default="1280x720")
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    os.environ["REVIEW"] = "fast"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    col = bpy.data.collections.new("Review")
    bpy.context.scene.collection.children.link(col)
    render.setup({"Reference": col}, 60)
    bpy.data.objects["Review_Floor"].hide_render = True
    made = []
    for ob in stance.weapon_objects("Arena", Matrix.Identity(4), args.parts):
        if ob.name.startswith("Review_Floor"):
            ob.name = "Arena"
        made.append(ob)
    text = open(args.parts, encoding="utf-8").read()
    for ob, line in zip(made, re.findall(r'shape = "\w+".*', text), strict=True):
        ob["dull"] = "shadow = false" in line
    sun, warm, shade, haze, sky = MOODS[re.search(r"-- ARENA (\w+)", text)[1]]
    if "-- COUNT" not in text:
        raise SystemExit("the parts are not complete")
    cast = [(*c, 12 if c[0] == "Stalker" else 0) for c in CAST.get(args.view, ())]
    if args.cast is not None:
        cast = []
        for one in filter(str.strip, args.cast.split(";")):
            kit, weapon, where = one.strip().split(":")
            x, z, turn, *y = (float(v) for v in where.split(","))
            cast.append((kit, weapon or None, x, z, turn, y[0] if y else 0))
    for one in cast:
        fighter(*one)

    lamps = []  # point, colour, range, half the angle of a cone straight down (0: to all sides)
    for row in re.findall(r"^-- LAMP (.*)$", text, re.M):
        x, y, z, reach, bright, r, g, b, angle = (float(v) for v in row.split())
        lamps.append((tuple(SWAP @ Vector((x, y, z))), linear((r * 255, g * 255, b * 255), bright * 0.9), reach, math.radians(angle / 2)))
    rooms = []
    for corners in re.findall(r"-- ROOM (\S+) (\S+) (\S+) (\S+) (\S+) (\S+)", text):
        c = [float(v) for v in corners]
        a, b = SWAP @ Vector(c[:3]), SWAP @ Vector(c[3:])
        rooms.append((tuple(min(p, q) for p, q in zip(a, b)), tuple(max(p, q) for p, q in zip(a, b))))
    soft.SCENE.update(
        rooms=rooms,
        sun=tuple(SWAP @ Vector(sun)), warm=warm, shade=linear(shade),
        haze=(linear(haze[0]), 0 if args.view in ("plan", "above") else haze[1], haze[2]), sky=tuple(map(linear, sky)),
        lamps=lamps,
    )
    cam = bpy.context.scene.camera
    res = tuple(int(v) for v in args.size.split("x"))
    data = cam.data
    data.type, data.sensor_fit, data.angle = "PERSP", "VERTICAL", math.radians(70)  # Roblox's own field of view
    if args.eye:
        eye, to = (Vector([float(v) for v in t.split(",")]) for t in (args.eye, args.to))
        way = (to - eye).normalized()
    elif args.view == "plan":  # straight down, without perspective
        eye, way = Vector((0, 200, -0.01)), Vector((0, -1, 0.0001))
        data.type, data.ortho_scale = "ORTHO", 150 * max(res) / min(res) * 0.78
    elif args.view in ("start", "fight"):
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
