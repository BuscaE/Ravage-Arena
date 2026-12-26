"""Draws the dumps of play.luau: one figure per moment from the front quarter, the side and above, with the path of the
weapon's tip since the moment before (red while the blow is live). Run through preview.py."""
import math
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(HERE))

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import animkit as kit  # noqa: E402

STEP, HIGH = 7.0, 7.6  # studs between figures and between rows
# Name: (turn about the vertical, further tilt from above), degrees. player: roughly the camera of the game.
ANGLES = {"front": (35, 0), "side": (90, 0), "player": (172, 14), "left": (-90, 0)}
VIEWS = [ANGLES[name] for name in os.environ.get("VIEWS", "front,side").split(",")]
PER_LINE = 7


def frame(values):
    x, y, z, *r = values
    m = Matrix((r[0:3], r[3:6], r[6:9])).to_4x4()
    m.translation = (x, y, z)
    return m


def coloured(name, boxes):
    """One mesh of boxes: (matrix, size, shape, rgb)."""
    verts, faces, colours = [], [], []
    for m, size, shape, rgb in boxes:
        base = len(verts)
        x, y, z = (s / 2 for s in size)
        if shape == "Cylinder":
            ring = 10
            for end in (-x, x):
                verts += [m @ Vector((end, y * math.cos(2 * math.pi * i / ring), z * math.sin(2 * math.pi * i / ring))) for i in range(ring)]
            new = [tuple(range(ring))[::-1], tuple(range(ring, 2 * ring))] + [(i, (i + 1) % ring, ring + (i + 1) % ring, ring + i) for i in range(ring)]
        elif shape == "Wedge":
            verts += [m @ Vector(p) for p in ((-x, -y, -z), (x, -y, -z), (x, -y, z), (-x, -y, z), (-x, y, z), (x, y, z))]
            new = [(0, 1, 2, 3), (2, 5, 4, 3), (0, 4, 5, 1), (0, 3, 4), (1, 5, 2)]
        else:
            verts += [m @ Vector((i * x, j * y, k * z)) for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)]
            new = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        faces += [tuple(base + i for i in f) for f in new]
        colours += [rgb] * len(new)
    return mesh_of(name, verts, faces, colours)


def mesh_of(name, verts, faces, colours):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    layer = mesh.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    flat = []
    for f, rgb in zip(mesh.polygons, colours):
        flat += [*(c / 255 for c in rgb), 1] * f.loop_total
    layer.data.foreach_set("color_srgb", flat)
    return mesh


def bones(data):
    v = data["voxel"]
    out = {}
    for number, _ in enumerate(data["bones"], 1):
        mine = {c: p for c, (b, p) in data["cells"].items() if b == number}
        verts, faces, colours = [], [], []
        for c, paint in mine.items():
            for axis in range(3):
                for way in (1, -1):
                    n = list(c)
                    n[axis] += way
                    if tuple(n) in mine:
                        continue
                    u, w = (axis + 1) % 3, (axis + 2) % 3
                    corners = []
                    for du, dw in ((0, 0), (1, 0), (1, 1), (0, 1)):
                        p = list(c)
                        p[axis] += way > 0
                        p[u] += du
                        p[w] += dw
                        corners.append(Vector(p) * v)
                    if way < 0:
                        corners.reverse()
                    faces.append(tuple(range(len(verts), len(verts) + 4)))
                    verts += corners
                    colours.append(data["palette"][paint - 1][:3])
        out[number] = mesh_of(f"bone{number}", verts, faces, colours)
    return out


def weapon_mesh(name):
    path = os.path.join(kit.CORE, "WeaponModels", name + ".luau")
    if not os.path.exists(path):
        return coloured(name, [(Matrix.Translation((0, 0, -1.8)), (0.3, 0.1, 3.4), "Block", (200, 200, 210))])
    boxes = []
    for shape, size, cf, rgb in re.findall(
            r'shape = "(\w+)", size = \{ ([^}]*) \}, cf = \{ ([^}]*) \}, color = \{ ([^}]*) \}', open(path, encoding="utf-8").read()):
        boxes.append((frame([float(x) for x in cf.split(",")]), [float(x) for x in size.split(",")], shape,
                      [int(x) for x in rgb.split(",")]))
    return coloured(name, boxes)


def read(path):
    trail, shots = [], []
    for line in open(path, encoding="utf-8"):
        kind, *rest = line.split()
        if kind == "T":
            t, x, y, z, live, armed = map(float, rest)
            trail.append((t, Vector((x, y, z)), live > 0, armed > 0))
        elif kind == "S":
            shots.append({"t": float(rest[0]), "label": rest[1], "live": rest[2] == "1", "weapon": rest[3], "bones": {}})
        elif kind == "G":
            shots[-1]["ground"] = frame([float(x) for x in rest])
        elif kind == "W":
            shots[-1]["grip"] = frame([float(x) for x in rest])
        elif kind == "B":
            shots[-1]["bones"][int(rest[0])] = frame([float(x) for x in rest[1:]])
    return trail, shots


B4 = kit.BORDER.to_4x4()


def strip(dump, kit_name, out):
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    scene = bpy.context.scene
    data = kit.read_kit(kit_name)
    meshes = bones(data)
    trail, shots = read(dump)
    weapons = {}

    def add(mesh, m):
        ob = bpy.data.objects.new(mesh.name, mesh)
        ob.matrix_world = m
        scene.collection.objects.link(ob)
        return ob

    tiles = coloured("tiles", [(Matrix.Translation((x * 1.0, -0.02, z * 1.0)), (1, 0.02, 1), "Block",
                                (150, 156, 164) if (x + z) % 2 else (122, 128, 137)) for x in range(-3, 4) for z in range(-3, 4)])
    high = max(HIGH, data["size"][1] * data["voxel"] + 1.4)
    for i, s in enumerate(shots):
        here = s["ground"].translation
        if s["weapon"] not in weapons and s["weapon"] != "-":
            weapons[s["weapon"]] = weapon_mesh(s["weapon"])
        since = shots[i - 1]["t"] if i else s["t"] - 0.08
        points = [(p, live) for t, p, live, armed in trail if since - 1e-6 <= t <= s["t"] + 1e-6]
        ribbon = []
        for (a, la), (b, lb) in zip(points, points[1:]):
            d = b - a
            if d.length > 1e-4:
                m = Matrix.Translation((a + b) / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
                ribbon.append((m, (0.09, 0.09, d.length * 1.05), "Block", (235, 40, 30) if la or lb else (250, 190, 40)))
        path = coloured("path", ribbon) if ribbon else None
        # tiles stay with the world: sliding feet show against them
        snap = Vector((here.x % 2, 0, here.z % 2))
        line, column = i // PER_LINE, i % PER_LINE
        for view, (azimuth, tilted) in enumerate(VIEWS):
            row = line * len(VIEWS) + view
            place = Matrix.Translation((column * STEP, 0, -row * high)) @ Matrix.Rotation(math.radians(tilted), 4, "X") \
                @ Matrix.Rotation(math.radians(azimuth), 4, "Z") @ B4 \
                @ Matrix.Translation(-here)
            for number, m in s["bones"].items():
                add(meshes[number], place @ m)
            add(tiles, place @ Matrix.Translation(here - snap))
            if s["weapon"] != "-":
                add(weapons[s["weapon"]], place @ s["grip"])
            if path:
                add(path, place)
        text = bpy.data.curves.new("t", "FONT")
        text.body = f"{s['t']:.2f} {s['label']}{' *' if s['live'] else ''}"
        text.size = 0.75
        add(text, Matrix.Translation((column * STEP - 2.6, -4, high - 1.6 - line * len(VIEWS) * high)) @ Matrix.Rotation(math.radians(90), 4, "X"))

    scene.render.engine = "BLENDER_WORKBENCH"
    shade = scene.display.shading
    shade.light, shade.color_type, shade.show_shadows = "STUDIO", "VERTEX", False
    shade.show_cavity, shade.cavity_type = True, "BOTH"
    shade.background_type, shade.background_color = "VIEWPORT", (0.23, 0.25, 0.29)
    scene.display.render_aa = "5"
    scene.view_settings.view_transform = "Standard"
    n, rows = min(PER_LINE, len(shots)), len(VIEWS) * math.ceil(len(shots) / PER_LINE)
    wide, tall = n * STEP, rows * high + 0.4
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera.data.type, camera.data.ortho_scale = "ORTHO", max(wide, tall)
    tilt = math.radians(9)
    centre = Vector(((n - 1) * STEP / 2, 0, high - 1.0 - tall / 2))
    camera.rotation_euler = (math.radians(90) - tilt, 0, 0)
    camera.location = centre + Vector((0, -200 * math.cos(tilt), 200 * math.sin(tilt)))
    camera.data.clip_end = 1000
    scale = min(1900 / wide, 1500 / tall)
    scene.render.resolution_x, scene.render.resolution_y = int(wide * scale), int(tall * scale)
    scene.render.filepath = out
    scene.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)
    print("STRIP", out)


args = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
for at in range(0, len(args), 3):
    strip(*args[at:at + 3])
