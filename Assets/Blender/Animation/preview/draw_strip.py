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
VIEWS = [ANGLES[name] for name in os.environ.get("VIEWS", "front,side").split(",") if name in ANGLES]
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


def weapon_mesh(name, scale=1.0, shaft=1.0):
    mesh = own_weapon_mesh(name)
    if scale > 1:
        # as VoxelNet/Giant has it: the head grows evenly away from the grip, the haft is drawn out and thicker
        neck = max(1.0, -max(v.co.z for v in mesh.vertices if abs(v.co.x) > 0.3 or abs(v.co.y) > 0.3) if name == "Hammer" else 1.0)
        hand = 0.77
        for v in mesh.vertices:
            d = -v.co.z
            if d >= neck - 1e-3:
                v.co *= scale
            elif d > hand:
                v.co = Vector((v.co.x * shaft, v.co.y * shaft, -(hand + (d - hand) / (neck - hand) * (neck * scale - hand))))
    return mesh


def own_weapon_mesh(name):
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
            shots.append({"t": float(rest[0]), "label": rest[1], "live": rest[2] == "1", "weapon": rest[3], "bones": {},
                          "size": tuple(round(float(x), 2) for x in rest[4:6]) or (1.0, 1.0)})
        elif kind == "G":
            shots[-1]["ground"] = frame([float(x) for x in rest])
        elif kind == "W":
            shots[-1]["grip"] = frame([float(x) for x in rest])
            shots[-1]["held"] = [shots[-1]["grip"]]
        elif kind == "O":  # the same in the other hand
            shots[-1]["held"].append(frame([float(x) for x in rest]))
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
    high, step, per_line = max(HIGH, data["size"][1] * data["voxel"] + 1.4), STEP, PER_LINE
    if any(s["size"][0] > 1 for s in shots):  # a giant weapon: room for it, so that no figure stands behind the next one's
        across, up = 0, 0
        for s in shots:
            if s["weapon"] != "-":
                m = Matrix.Translation(-s["ground"].translation) @ s["grip"]
                for v in weapon_mesh(s["weapon"], *s["size"]).vertices:
                    at = m @ v.co
                    across, up = max(across, abs(at.x), abs(at.z)), max(up, at.y)
        step, high, per_line = max(step, 1.25 * across), max(high, up + 1.5), 4
    for i, s in enumerate(shots):
        here = s["ground"].translation
        armed = (s["weapon"], s["size"])
        if armed not in weapons and s["weapon"] != "-":
            weapons[armed] = weapon_mesh(s["weapon"], *s["size"])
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
        line, column = i // per_line, i % per_line
        for view, (azimuth, tilted) in enumerate(VIEWS):
            row = line * len(VIEWS) + view
            place = Matrix.Translation((column * step, 0, -row * high)) @ Matrix.Rotation(math.radians(tilted), 4, "X") \
                @ Matrix.Rotation(math.radians(azimuth), 4, "Z") @ B4 \
                @ Matrix.Translation(-here)
            for number, m in s["bones"].items():
                add(meshes[number], place @ m)
            add(tiles, place @ Matrix.Translation(here - snap))
            if s["weapon"] != "-":
                for grip in s["held"]:
                    add(weapons[armed], place @ grip)
            if path:
                add(path, place)
        text = bpy.data.curves.new("t", "FONT")
        text.body = f"{s['t']:.2f} {s['label']}{' *' if s['live'] else ''}"
        text.size = 0.75 * step / STEP
        add(text, Matrix.Translation((column * step - 2.6, -4, high - 1.6 - line * len(VIEWS) * high)) @ Matrix.Rotation(math.radians(90), 4, "X"))

    shade(scene)
    n, rows = min(per_line, len(shots)), len(VIEWS) * math.ceil(len(shots) / per_line)
    wide, tall = n * step, rows * high + 0.4
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera.data.type, camera.data.ortho_scale = "ORTHO", max(wide, tall)
    tilt = math.radians(9)
    centre = Vector(((n - 1) * step / 2, 0, high - 1.0 - tall / 2))
    camera.rotation_euler = (math.radians(90) - tilt, 0, 0)
    camera.location = centre + Vector((0, -200 * math.cos(tilt), 200 * math.sin(tilt)))
    camera.data.clip_end = 1000
    scale = min(1900 / wide, 1500 / tall)
    scene.render.resolution_x, scene.render.resolution_y = int(wide * scale), int(tall * scale)
    scene.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print("STRIP", out)


def shade(scene):
    scene.render.engine = "BLENDER_WORKBENCH"
    look = scene.display.shading
    look.light, look.color_type, look.show_shadows = "STUDIO", "VERTEX", False
    look.show_cavity, look.cavity_type = True, "BOTH"
    look.background_type, look.background_color = "VIEWPORT", (0.23, 0.25, 0.29)
    scene.display.render_aa = "5"
    scene.view_settings.view_transform = "Standard"
    scene.render.image_settings.file_format = "PNG"


# The camera of the game: over the player's left shoulder, looking down on them.
BEHIND, ABOVE, ASIDE, DOWN, FOV = 11.0, 6.7, -1.75, math.radians(20), math.radians(70)
COLUMNS = 6
WIDE, TALL = 0.50, 0.56  # of a moment: cut out of the middle of a screen that is 1 high
LOW, RIGHT = 0.16, 0.10  # how far below and to the right of the middle of the screen that cut lies
FOE = float(os.environ.get("FOE") or 6)  # studs: the same for an opponent who stands so far ahead of the player and faces them
if "foe" in os.environ.get("VIEWS", ""):
    LOW, RIGHT = -0.10, 0.07
    if FOE > 8:  # a monster: nearly the whole screen
        WIDE, TALL, LOW, RIGHT, COLUMNS = 1.0, 0.86, -0.05, 0.05, 4
LIGHT = Vector((-0.35, 0.85, 0.40)).normalized()


def triangles(mesh):
    import numpy as np
    mesh.calc_loop_triangles()
    n = len(mesh.loop_triangles)
    corners, loops, polygons = (np.empty(k, dtype=np.int32) for k in (n * 3, n * 3, n))
    mesh.loop_triangles.foreach_get("vertices", corners)
    mesh.loop_triangles.foreach_get("loops", loops)
    mesh.loop_triangles.foreach_get("polygon_index", polygons)
    at = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
    mesh.vertices.foreach_get("co", at)
    colour = np.empty(len(mesh.loops) * 4, dtype=np.float32)
    mesh.color_attributes["Col"].data.foreach_get("color_srgb", colour)
    return at.reshape(-1, 3)[corners].reshape(-1, 3, 3), colour.reshape(-1, 4)[loops].reshape(-1, 3, 4)


def compare(dumps, kit_name, out):
    """What the player sees: a row of moments per dump, the same moments below each other. All of it is projected here and
    drawn flat in one picture."""
    import numpy as np
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    scene = bpy.context.scene
    data = kit.read_kit(kit_name)
    cache, meshes, weapons = {}, bones(data), {}
    tiles = coloured("tiles", [(Matrix.Translation((x * 1.0, -0.02, z * 1.0)), (1, 0.02, 1), "Block",
                                (150, 156, 164) if (x + z) % 2 else (122, 128, 137)) for x in range(-24, 25) for z in range(-40, 7)])
    loaded = [read(dump) for dump in dumps]
    count = min(len(shots) for _, shots in loaded)
    columns = min(COLUMNS, count)
    blocks = math.ceil(count / columns)
    everything, paint = [], []
    focal = 0.5 / math.tan(FOV / 2)

    def draw(mesh, m, camera, centre, cut=False):
        if mesh.name not in cache:
            cache[mesh.name] = triangles(mesh)
        at, colour = cache[mesh.name]
        m = np.array(m, dtype=np.float64)
        world = at @ m[:3, :3].T + m[:3, 3]
        normal = np.cross(world[:, 1] - world[:, 0], world[:, 2] - world[:, 0])
        normal /= np.maximum(1e-9, np.linalg.norm(normal, axis=1, keepdims=True))
        light = 0.62 + 0.38 * np.clip(normal @ np.array(LIGHT), -0.6, 1)
        c = np.array(camera.inverted(), dtype=np.float64)
        seen = world @ c[:3, :3].T + c[:3, 3]
        keep = (seen[:, :, 2] < -0.5).all(axis=1)
        depth = -seen[:, :, 2:3]
        flat = np.concatenate([seen[:, :, :2] * focal / depth, -4 / depth], axis=2)
        flat[:, :, 0] -= RIGHT
        flat[:, :, 1] += LOW
        if cut:
            middle = flat.mean(axis=1)
            keep &= (abs(middle[:, 0]) < WIDE / 2) & (abs(middle[:, 1]) < TALL / 2)
        flat[:, :, 0] += centre[0]
        flat[:, :, 1] += centre[1]
        flat[:, :, 2] *= -1
        shaded = colour.copy()
        shaded[:, :, :3] *= light[:, None, None]
        everything.append(flat[keep])
        paint.append(shaded[keep])

    for row, (trail, shots) in enumerate(loaded):
        for i, s in enumerate(shots[:count]):
            centre = ((i % columns) * WIDE, -((i // columns) * (len(dumps) * TALL + 0.03) + row * TALL))
            viewer = s["ground"] if LOW > 0 else shots[0]["ground"] @ Matrix.Translation((0, 0, -FOE)) @ Matrix.Rotation(math.pi, 4, "Y")
            camera = viewer @ Matrix.Translation((ASIDE, ABOVE, 0)) @ Matrix.Rotation(-DOWN, 4, "X") @ Matrix.Translation((0, 0, BEHIND))
            here = s["ground"].translation
            draw(tiles, Matrix.Translation(Vector((round(here.x / 2) * 2, 0, round(here.z / 2) * 2))), camera, centre, True)
            for number, m in s["bones"].items():
                draw(meshes[number], m, camera, centre)
            if s["weapon"] != "-":
                armed = (s["weapon"], s["size"])
                if armed not in weapons:
                    weapons[armed] = weapon_mesh(s["weapon"], *s["size"])
                    weapons[armed].name = f"weapon {armed}"
                for grip in s["held"]:
                    draw(weapons[armed], grip, camera, centre)
            ribbon = []
            points = [(p, live) for t, p, live, armed in trail if s["t"] - 0.10 <= t <= s["t"] + 1e-6]
            for (a, la), (b, lb) in zip(points, points[1:]):
                if (la or lb) and (b - a).length > 1e-4:
                    m = Matrix.Translation((a + b) / 2) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
                    ribbon.append((m, (0.09, 0.09, (b - a).length * 1.05), "Block", (250, 235, 160)))
            if ribbon:
                draw(coloured(f"path{row}.{i}", ribbon), Matrix(), camera, centre)
            text = bpy.data.curves.new("t", "FONT")
            text.body, text.size = f"{s['t']:.2f} {s['label']}{' *' if s['live'] else ''}", 0.034
            label = bpy.data.objects.new("t", text)
            label.location = (centre[0] - WIDE / 2 + 0.015, centre[1] + TALL / 2 - 0.045, 8)
            scene.collection.objects.link(label)
    at = np.concatenate(everything).reshape(-1, 3).astype(np.float32)
    colour = np.concatenate(paint).reshape(-1, 4)
    n = len(at) // 3
    mesh = bpy.data.meshes.new("all")
    mesh.vertices.add(n * 3)
    mesh.vertices.foreach_set("co", at.ravel())
    mesh.loops.add(n * 3)
    mesh.loops.foreach_set("vertex_index", np.arange(n * 3, dtype=np.int32))
    mesh.polygons.add(n)
    mesh.polygons.foreach_set("loop_start", np.arange(0, n * 3, 3, dtype=np.int32))
    mesh.update()
    layer = mesh.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    layer.data.foreach_set("color_srgb", np.clip(colour, 0, 1).astype(np.float32).ravel())
    scene.collection.objects.link(bpy.data.objects.new("all", mesh))
    shade(scene)
    scene.display.shading.light, scene.display.shading.show_cavity = "FLAT", False
    wide, tall = columns * WIDE, blocks * (len(dumps) * TALL + 0.03)
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera.data.type, camera.data.ortho_scale = "ORTHO", max(wide, tall)
    camera.location = ((columns - 1) * WIDE / 2, TALL / 2 - tall / 2, 50)
    scale = min(1900 / wide, 1700 / tall)
    scene.render.resolution_x, scene.render.resolution_y = int(wide * scale), int(tall * scale)
    scene.render.filepath = out
    bpy.ops.render.render(write_still=True)
    print("STRIP", out)


args = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
for at in range(0, len(args), 3):
    if "|" in args[at] or os.environ.get("VIEWS") in ("camera", "foe"):
        compare(args[at].split("|"), *args[at + 1:at + 3])
    else:
        strip(*args[at:at + 3])
