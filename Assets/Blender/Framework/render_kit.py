"""Review sheet of a generated kit module, cell by cell as the game builds it: four views, a distant line-up
beside the other kits, and the ember cut surfaces.

  blender --background --factory-startup --python-exit-code 1 --python render_kit.py -- \
      --kit <Name.luau> --out <sheet.jpg> [--others <more.luau> ...]
"""
import argparse
import os
import re
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)

import bpy  # noqa: E402
from charkit import render, voxparts  # noqa: E402

NEIGHBOUR = ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))


def read_kit(path):
    text = open(path, encoding="utf-8").read()
    voxel = float(re.search(r"voxel = ([\d.]+)", text).group(1))
    size = [int(v) for v in re.search(r"size = \{ (\d+), (\d+), (\d+) \}", text).groups()]
    palette = [(int(r), int(g), int(b), m) for r, g, b, m in
               re.findall(r'\{ (\d+), (\d+), (\d+), "(\w+)"(?:, \d+)?(?:, "\w+")? \}', text)]
    bones = [m for m in re.findall(r'\{ "(\w+)", "\w*", ([\d.-]+), ([\d.-]+), ([\d.-]+) \}', text)]
    runs = [int(v) for v in re.search(r'cells = "([^"]*)"', text).group(1).split()]
    cells, index = {}, 0
    for count, bone, paint in zip(runs[::3], runs[1::3], runs[2::3]):
        for _ in range(count):
            if bone:
                x, rest = index % size[0], index // size[0]
                cells[(x, rest % size[1], rest // size[1])] = (bone, paint)
            index += 1
    assert index == size[0] * size[1] * size[2], "cells do not fill the grid"
    flesh = int(re.search(r"flesh = (\d+)", text).group(1))
    return {"voxel": voxel, "size": size, "palette": palette, "bones": [b[0] for b in bones],
            "cells": cells, "flesh": flesh}


SHINE = None  # what Neon is drawn as, a function of its colour (0 to 255); None: as in the file


def dress(mesh, looks):
    """Colours a mesh, one (r, g, b, Enum.Material name) per polygon. The colour is a mesh attribute and there are only
    three materials: a shader per colour would take minutes to compile."""
    kinds = ("Metal", "Neon", "Plain")
    if SHINE:
        looks = [(*SHINE(look[:3]), "Neon") if look[3] == "Neon" else look for look in looks]
    for kind in kinds:
        mat = bpy.data.materials.get("Review" + kind)
        if not mat:
            mat = voxparts.material("Review" + kind, (255, 255, 255), kind)
            tree = mat.node_tree
            bsdf = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
            node = tree.nodes.new("ShaderNodeAttribute")
            node.attribute_name = "paint"
            tree.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
            if kind == "Neon":
                tree.links.new(node.outputs["Color"], bsdf.inputs["Emission Color"])
        mesh.materials.append(mat)
    mesh.polygons.foreach_set("material_index", [kinds.index(k) if k in kinds else 2 for _, _, _, k in looks])
    values = []
    for polygon, (r, g, b, _) in zip(mesh.polygons, looks):
        values += [*(voxparts.srgb_to_linear(c) for c in (r, g, b)), 1.0] * polygon.loop_total
    mesh.color_attributes.new("paint", "FLOAT_COLOR", "CORNER").data.foreach_set("color", values)
    mesh.color_attributes.active_color_index = 0


def kit_object(kit, label, offset=0.0, hide=(), ember=True):
    """Exposed faces in Blender axes: blender = (-x, z, y) of Roblox. `hide` bones are left out to show a cut."""
    s, (sx, _, sz) = kit["voxel"], kit["size"]
    cells = {k: v for k, v in kit["cells"].items() if kit["bones"][v[0] - 1] not in hide}
    verts, faces, looks = [], [], []
    for k, (bone, paint) in cells.items():
        for d in NEIGHBOUR:
            n = tuple(a + b for a, b in zip(k, d))
            if n in cells:
                continue
            axis = next(i for i in range(3) if d[i])
            u, v = (axis + 1) % 3, (axis + 2) % 3
            quad = []
            for du, dv in ((0, 0), (1, 0), (1, 1), (0, 1)):
                p = list(k)
                p[axis] += d[axis] > 0
                p[u] += du
                p[v] += dv
                quad.append(((sx / 2 - p[0]) * s + offset, (p[2] - sz / 2) * s, p[1] * s))
            if d[axis] < 0:
                quad.reverse()
            # Mirroring x flips the winding once.
            quad.reverse()
            faces.append(range(len(verts), len(verts) + 4))
            verts += quad
            looks.append(kit["palette"][(kit["flesh"] if ember and n in kit["cells"] else paint) - 1])
    mesh = bpy.data.meshes.new(label)
    mesh.from_pydata(verts, [], faces)
    dress(mesh, looks)
    ob = bpy.data.objects.new(label, mesh)
    bpy.context.scene.collection.objects.link(ob)
    return ob


MAX_WIDTH = 1600


def stack(paths, out):
    """One review sheet: the images top to bottom, centred on a common width."""
    import numpy as np
    tiles = []
    for path in paths:
        img = bpy.data.images.load(path)
        w, h = img.size
        px = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        tiles.append(px.reshape(h, w, 4))
        bpy.data.images.remove(img)
    width = max(t.shape[1] for t in tiles)
    canvas = np.ones((sum(t.shape[0] for t in tiles), width, 4), dtype=np.float32)
    row = 0
    for t in reversed(tiles):  # Blender's rows run bottom up.
        left = (width - t.shape[1]) // 2
        canvas[row:row + t.shape[0], left:left + t.shape[1]] = t
        row += t.shape[0]
    img = bpy.data.images.new("review", width, canvas.shape[0])
    img.pixels.foreach_set(canvas.ravel())
    if width > MAX_WIDTH:
        img.scale(MAX_WIDTH, round(canvas.shape[0] * MAX_WIDTH / width))
    img.file_format = "JPEG"
    img.save(filepath=out, quality=85)
    bpy.data.images.remove(img)


def beside(paths, out):
    """Images of one height next to each other."""
    import numpy as np
    tiles = []
    for path in paths:
        img = bpy.data.images.load(path)
        w, h = img.size
        px = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        tiles.append(px.reshape(h, w, 4))
        bpy.data.images.remove(img)
    canvas = np.concatenate(tiles, axis=1)
    img = bpy.data.images.new("row", canvas.shape[1], canvas.shape[0])
    img.pixels.foreach_set(canvas.ravel())
    img.filepath_raw, img.file_format = out, "PNG"
    img.save()
    bpy.data.images.remove(img)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--kit", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--others", nargs="*", default=[])
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit = read_kit(os.path.abspath(args.kit))
    name = os.path.splitext(os.path.basename(args.kit))[0]
    height = kit["size"][1] * kit["voxel"]
    col = bpy.data.collections.new("Review")
    bpy.context.scene.collection.children.link(col)
    render.setup({"Reference": col}, 30)
    tmp = tempfile.mkdtemp()
    main_ob = kit_object(kit, name)
    shots = []
    centre, frame = (0, 0, height * 0.5), max(height * 1.12, max(kit["size"][0], kit["size"][2]) * kit["voxel"] * 1.4)  # a view is 3 wide and 4 high
    for view, azimuth in (("front", 0), ("three_quarter", 35), ("side", 90), ("back", 180)):
        shots.append(os.path.join(tmp, view + ".png"))
        render.shot(shots[-1], azimuth, centre, frame, 8, (600, 800))
    rows = [os.path.join(tmp, n + ".png") for n in ("views", "below")]
    render.sheet(shots, rows[0], 4)

    # Second row: a distant view beside the other kits, and the cut surfaces.
    main_ob.hide_render = True
    lineup, x, tall = [], 0.0, 0.0
    for i, path in enumerate([args.kit, *args.others]):
        other = read_kit(os.path.abspath(path))
        half = other["size"][0] * other["voxel"] / 2
        x += half + 1.2 if i else 0
        lineup.append(kit_object(other, f"line{i}", x))
        x += half + 1.2
        tall = max(tall, other["size"][1] * other["voxel"])
    first = kit["size"][0] * kit["voxel"] / 2
    shots = [os.path.join(tmp, "line.png")]
    render.shot(shots[0], 0, ((x - first - 1.2) / 2, 0, tall * 0.5), max(30, x + first + 2), 12, (1200, 800))
    for ob in lineup:
        ob.hide_render = True
    gone = [b for b in ("Head", "Neck", "Jaw", "RightForearm", "RightHand", "RightFingers", "LeftShin", "LeftFoot") if b in kit["bones"]]
    if "FrontLeftLower" in kit["bones"]:
        gone += ["FrontLeftLower", "FrontLeftPaw", "BackRightLower", "BackRightPaw", "Tail2", "Tail3"]
    cut = kit_object(kit, "cut", 0.0, gone)
    for view, azimuth, elevation in (("cut_front", 25, 30), ("cut_top", -30, 55)):
        shots.append(os.path.join(tmp, view + ".png"))
        render.shot(shots[-1], azimuth, centre, frame, elevation, (600, 800))
    cut.hide_render = True
    beside(shots, rows[1])

    # Third row: the outline alone, from the same four sides.
    main_ob.hide_render = False
    render.silhouettes(col)
    shots = []
    for view, azimuth in (("front", 0), ("three_quarter", 35), ("side", 90), ("back", 180)):
        shots.append(os.path.join(tmp, "black_" + view + ".png"))
        render.shot(shots[-1], azimuth, centre, frame, 8, (600, 600))
    rows.append(os.path.join(tmp, "black.png"))
    render.sheet(shots, rows[-1], 4)
    stack(rows, os.path.abspath(args.out))
    print("RENDER_OK", args.out)


if __name__ == "__main__":
    main()
