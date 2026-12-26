"""A sheet of set pieces, each beside the Player. `Name@1` shows it after its movement, `Name+Group` with a hidden group.

  ../blender.sh review_pieces.py -- --out sheet.png Spikes Spikes@1 FallingPillar+Cracks FallingPillar@1 ...
"""
import argparse
import math
import os
import re
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..", "Framework")))

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
import stance  # noqa: E402
from charkit import render  # noqa: E402

PIECES = os.path.normpath(os.path.join(HERE, "..", "..", "..", "src", "ServerStorage", "VoxelLab", "ArenaPieces"))
SWAP = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))
floats = lambda text: [float(v) for v in text.split(",")]  # noqa: E731


def moves(text):
    """group -> 4x4 matrix (Roblox axes) of its whole movement."""
    out = {}
    block = re.search(r"\tmoves = \{\n(.*?)\n\t\}", text, re.S)
    for group, fields in re.findall(r"(\w+) = \{ (.*) \},", block[1] if block else ""):
        get = lambda k, d: floats(m[1]) if (m := re.search(k + r" = \{ ([^}]*) \}", fields)) else d  # noqa: E731, B023
        about, axis, degrees = Vector(get("about", [0, 0, 0])), Vector(get("axis", [0, 1, 0])), re.search(r"turn = (-?[\d.]+)", fields)
        spin = Matrix.Rotation(math.radians(float(degrees[1]) if degrees else 0), 4, axis)
        out[group] = Matrix.Translation(Vector(get("by", [0, 0, 0]))) @ Matrix.Translation(about) @ spin @ Matrix.Translation(-about)
    return out


def state(name, end=False, show=()):
    """The text of a piece's data as it looks in that state."""
    text = open(os.path.join(PIECES, name + ".luau"), encoding="utf-8").read()
    way, lines = moves(text), []
    for line in text.splitlines():
        cf = re.search(r"cf = \{ ([^}]*) \}", line)
        if not cf:
            continue
        group = re.search(r'group = "(\w+)"', line)
        group = group[1] if group else ""
        if "hidden = true" in line and group not in show and not (end and group in way):
            continue
        if end and group in way:
            c = floats(cf[1])
            m = Matrix((c[3:6], c[6:9], c[9:12])).to_4x4()
            m.translation = Vector(c[:3])
            m = way[group] @ m
            c = [*m.translation, *m[0][:3], *m[1][:3], *m[2][:3]]
            line = line.replace(cf[1], ", ".join(f"{v:.5f}" for v in c))
        lines.append(line)
    return "\n".join(lines)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--columns", type=int, default=4)
    ap.add_argument("--turn", type=float, default=28)
    ap.add_argument("--rise", type=float, default=16)
    ap.add_argument("pieces", nargs="+")
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    os.environ["REVIEW"] = "fast"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    col = bpy.data.collections.new("Review")
    bpy.context.scene.collection.children.link(col)
    render.setup({"Reference": col}, 60)
    tmp, shots = tempfile.mkdtemp(), []
    for k, what in enumerate(args.pieces):
        name, end, shown = re.match(r"(\w+)(@1)?((?:\+\w+)*)", what).groups()
        path = os.path.join(tmp, f"{k}.luau")
        open(path, "w").write(state(name, bool(end), shown.split("+")[1:]))
        made = stance.weapon_objects("Piece", Matrix.Identity(4), path)
        points = [ob.matrix_world @ Vector(c) for ob in made for c in ob.bound_box]
        points = [p for p in points if p.z > -0.5]
        low, high = (Vector(f(p[i] for p in points) for i in range(3)) for f in (min, max))
        size = max(high.z * 1.3, (high.x - low.x) * 0.95 + 4, (high.y - low.y) * 0.8 + 4, 8)
        _, man = stance.stand(os.path.join(stance.CORE, "Kits", "Player.luau"), "Longsword")
        for ob in man:
            ob.matrix_world = Matrix.Translation((low.x - 2.5, low.y * 0.5 - 1, 0)) @ ob.matrix_world
        bpy.data.objects["Review_Floor"].hide_render = "Pit" in name
        shots.append(os.path.join(tmp, f"{k}.png"))
        middle = (low + high) / 2
        render.shot(shots[-1], args.turn, (middle.x - 1, middle.y, high.z * 0.45), size * 1.15, args.rise, (440, 400))
        for ob in made + man:
            ob.hide_render = True
    render.sheet(shots, os.path.abspath(args.out), args.columns)
    print("REVIEW_OK", args.out)


main()
