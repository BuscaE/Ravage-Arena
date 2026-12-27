"""A kit standing ready with its weapon, for judging silhouettes: not the game's animation, only a plain guard.

  blender --background --factory-startup --python-exit-code 1 --python stance.py -- --out <sheet.jpg> <Kit[:Weapon[*2]]> ...

Renders the given fighters side by side: from the front, from behind, as black shapes, and as seen from 40 studs with
the game's 70 degree camera. `Raider:Katana`, `Assassin:TwinBlades*2` (one in each hand), `Colossus`,
`Player+IronVanguard:Longsword+Daybreak` (a skin of VoxelCore/Looks, a look of VoxelCore/WeaponLooks).
"""
import argparse
import math
import os
import re
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
import render_kit  # noqa: E402
from charkit import render  # noqa: E402

CORE = os.path.normpath(os.path.join(HERE, "..", "..", "..", "src", "ReplicatedStorage", "VoxelCore"))
SWAP = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))  # Blender <-> Roblox, its own inverse
# bone -> degrees about Blender's X (negative = forwards) and Z, joint by joint
READY = {"RightUpperArm": (-25, 10), "RightForearm": (-65, 0), "LeftUpperArm": (-15, -8), "LeftForearm": (-55, 0),
         "LeftThigh": (-18, 0), "LeftShin": (14, 0), "RightThigh": (14, 0), "RightShin": (8, 0)}
SHIELD = {"LeftUpperArm": (-40, -70), "LeftForearm": (-125, 0)}  # the forearm upright, its outer side to the enemy
# A monster on two legs: heavy arms hang, bent a little, palms to the front; nothing is held up
LOOM = {**{k: v for k, v in READY.items() if "Arm" not in k and "Forearm" not in k},
        "RightUpperArm": (-14, 7), "RightForearm": (-24, 0), "LeftUpperArm": (6, -7), "LeftForearm": (-20, 0)}
PROWL = {"Neck": (18, 0), "Head": (-10, 0), "Jaw": (22, 0), "Tail1": (14, 0), "Tail2": (12, 10), "Tail3": (10, 14),
         "FrontLeftUpper": (-34, 0), "FrontLeftLower": (22, 0), "FrontRightUpper": (24, 0), "FrontRightLower": (-40, 0),
         "BackLeftUpper": (26, 0), "BackLeftLower": (-34, 0), "BackRightUpper": (-22, 0), "BackRightLower": (12, 0)}


def pivots(path, kit):
    text = open(path, encoding="utf-8").read()
    s, (sx, _, sz) = kit["voxel"], kit["size"]

    def point(x, y, z):
        return Vector(((sx / 2 - x) * s, (z - sz / 2) * s, y * s))

    parents, out = {}, {}
    for name, parent, x, y, z in re.findall(r'\{ "(\w+)", "(\w*)", ([\d.-]+), ([\d.-]+), ([\d.-]+) \}', text):
        parents[name], out[name] = parent, point(float(x), float(y), float(z))
    grips = {n: point(*(float(v) for v in xyz)) for n, *xyz in
             re.findall(r"(\w+) = \{ ([\d.-]+), ([\d.-]+), ([\d.-]+) \}", text[text.index("grips"):text.index("palette")])}
    return parents, out, grips


def part_object(name, shape, size, cf, look, matrix):
    """A Block, Wedge or Cylinder of the game as a Blender object: cf as in CFrame.new, look = (r, g, b, material), `matrix` places its space."""
    x, y, z = (v / 2 for v in size)
    if shape == "Cylinder":
        ring = [(math.cos(k * math.pi / 8) * y, math.sin(k * math.pi / 8) * y) for k in range(16)]
        verts = [(-x, p, q) for p, q in ring] + [(x, p, q) for p, q in ring]
        faces = [tuple(reversed(range(16))), tuple(range(16, 32))] + [(k, (k + 1) % 16, 16 + (k + 1) % 16, 16 + k) for k in range(16)]
    elif shape == "Wedge":
        verts = [(-x, -y, -z), (x, -y, -z), (-x, -y, z), (x, -y, z), (-x, y, z), (x, y, z)]
        faces = [(0, 1, 3, 2), (2, 3, 5, 4), (0, 4, 5, 1), (0, 2, 4), (1, 5, 3)]
    else:
        verts = [(i * x, j * y, k * z) for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)]
        faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([SWAP @ Vector(p) for p in verts], [], faces)
    render_kit.dress(mesh, [look] * len(faces))
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(ob)
    local = (SWAP @ Matrix((cf[3:6], cf[6:9], cf[9:12])) @ SWAP).to_4x4()
    local.translation = SWAP @ Vector(cf[:3])
    ob.matrix_world = matrix @ local
    return ob


def weapon_objects(name, matrix, path=None):
    """The generated weapon model as Blender objects; `matrix` places the grip. "Longsword+Daybreak": in that look. path: another
    module of such parts."""
    weapon, _, look = name.partition("+")
    path = path or os.path.join(CORE, *(("WeaponLooks", look) if look else ("WeaponModels", weapon))) + ".luau"
    pattern = (r'shape = "(\w+)", size = \{ ([^}]*) \}, cf = \{ ([^}]*) \}, color = \{ (\d+), (\d+), (\d+) \}, material = "(\w+)"')
    return [part_object(name, shape, [float(v) for v in size.split(",")], [float(v) for v in cf.split(",")], (int(r), int(g), int(b), material), matrix)
            for shape, size, cf, r, g, b, material in re.findall(pattern, open(path, encoding="utf-8").read())]


def wear(kit, skin):
    """Puts a skin (VoxelCore/Looks) on a kit that was read: its cells in other paint, and kit["dress"] = its ornaments."""
    text = open(os.path.join(CORE, "Looks", skin + ".luau"), encoding="utf-8").read()
    palette = [(int(r), int(g), int(b), m) for r, g, b, m in
               re.findall(r'\{ (\d+), (\d+), (\d+), "(\w+)" \}', text[text.index("palette"):text.index("paint =")])]
    runs = [int(v) for v in re.search(r"paint = \{ ([^}]*) \}", text)[1].split(",")]
    paints = [p for n, p in zip(runs[::2], runs[1::2]) for _ in range(n)]
    order = sorted(kit["cells"], key=lambda k: (k[2], k[1], k[0]))
    assert len(paints) == len(order), f"{skin}: {len(paints)} paints for {len(order)} cells"
    shift = len(kit["palette"])
    kit["palette"] = [*kit["palette"], *palette]
    kit["cells"] = {k: (kit["cells"][k][0], shift + p) for k, p in zip(order, paints)}
    kit["dress"] = []
    sx, sy, _ = kit["size"]
    for name, bone, shape, size, cf, r, g, b, material, on in re.findall(
            r'name = "(\w+)", bone = "(\w+)", shape = "(\w+)", size = \{ ([^}]*) \}, cf = \{ ([^}]*) \}, color = \{ (\d+), (\d+), (\d+) \}, '
            r'material = "(\w+)", on = \{ ([^}]*) \}', text):
        first = [int(v) for v in on.split(",") if v.strip()]  # a draft may have one that lies on nothing
        cells = [(i % sx, i // sx % sy, i // (sx * sy)) for at, n in zip(first[::2], first[1::2]) for i in range(at, at + n)]
        kit["dress"].append({"name": name, "bone": bone, "shape": shape, "size": [float(v) for v in size.split(",")],
                             "cf": [float(v) for v in cf.split(",")], "look": (int(r), int(g), int(b), material), "on": cells})
    return kit


def dress_objects(kit, world, gone=()):
    """The ornaments of a kit that wears a skin, each on its bone (world[bone]) as long as no cell under it is gone or cut open."""
    open_ = {(x + a, y + b, z + c) for x, y, z in gone for a, b, c in ((0, 0, 0), (1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))}
    s, (sx, _, sz) = kit["voxel"], kit["size"]
    middle = Matrix.Translation((sx / 2 * s, -sz / 2 * s, 0))  # the space of a kit begins at the corner of its grid, a drawn body stands about its middle
    return [part_object("Dress" + d["name"], d["shape"], d["size"], d["cf"], d["look"], world[d["bone"]] @ middle)
            for d in kit.get("dress", ()) if d["bone"] in world and not open_.intersection(d["on"])]


def stand(path, weapon=None, both=False, offset=0.0, pose=None):
    """Objects of a kit in the ready stance with its weapon, standing at x = offset. Player+IronVanguard: in that skin."""
    path, _, skin = path.partition("+")
    path, skin = (path + ".luau", skin.replace(".luau", "")) if skin else (path, "")
    kit = render_kit.read_kit(path)
    if skin:
        wear(kit, skin)
    parents, joint, grips = pivots(path, kit)
    bones = kit["bones"]
    pose = dict(pose or (PROWL if "Tail1" in bones else LOOM if "LeftFingers" in bones or "Core" in bones else READY))
    if '"Shield"' in open(path, encoding="utf-8").read():
        pose.update(SHIELD)
    world, objects = {}, []
    lift = Matrix.Translation((offset, 0, 0))
    for name in kit["bones"]:
        matrix = world[parents[name]].copy() if parents[name] else lift.copy()
        if name in pose:
            p, (rx, rz) = joint[name], pose[name]
            matrix = (matrix @ Matrix.Translation(p) @ Matrix.Rotation(math.radians(rz), 4, "Z")
                      @ Matrix.Rotation(math.radians(rx), 4, "X") @ Matrix.Translation(-p))
        world[name] = matrix
        ob = render_kit.kit_object(kit, f"{name}_{offset}", hide=tuple(b for b in kit["bones"] if b != name), ember=False)
        ob.matrix_world = matrix
        objects.append(ob)
    objects += dress_objects(kit, world)
    if weapon:
        for hand in ("RightHand", "LeftHand") if both else ("RightHand",):
            sign = 1 if hand == "RightHand" else -1
            at = world[hand] @ grips[hand]
            # Pointing forwards and up, a little across the body, edge down and out.
            turn = (Matrix.Rotation(math.radians(sign * 12), 4, "Z") @ Matrix.Rotation(math.radians(-48), 4, "X")
                    @ Matrix.Rotation(math.radians(sign * -75), 4, "Y"))
            objects += weapon_objects(weapon, Matrix.Translation(at) @ turn)
    return kit, objects


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--gap", type=float, default=6.5)
    ap.add_argument("fighters", nargs="+")
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    col = bpy.data.collections.new("Review")
    bpy.context.scene.collection.children.link(col)
    render.setup({"Reference": col}, 30)
    objects, x, tall, deep = [], 0.0, 0, 0
    for item in args.fighters:
        name, _, weapon = item.partition(":")
        kit, made = stand(os.path.join(CORE, "Kits", name + ".luau"), weapon.replace("*2", "") or None, weapon.endswith("*2"), x)
        objects += made
        tall = max(tall, kit["size"][1] * kit["voxel"])
        x -= args.gap
    middle, span = (x + args.gap) / 2, abs(x)
    tmp, rows = tempfile.mkdtemp(), []
    wide, frame = 1600, span + 3
    high = round(wide * (tall + 3) / frame)
    for view, azimuth in (("front", 25), ("back", 200)):
        rows.append(os.path.join(tmp, view + ".png"))
        render.shot(rows[-1], azimuth, (middle, 0, tall * 0.5), frame, 8, (wide, high))

    # From 40 studs, as the player sees them: 1080 pixels high at 70 degrees, cropped to the fighters.
    cam = bpy.context.scene.camera.data
    cam.type, cam.sensor_fit, cam.angle = "PERSP", "VERTICAL", math.radians(70)
    far = os.path.join(tmp, "far.png")
    render.shot(far, 15, (middle, 0, tall * 0.5), frame, 8, (1920, 1080))
    crop(far, 1600, max(260, round(tall * 26)))
    rows.append(far)
    cam.type, cam.sensor_fit = "ORTHO", "AUTO"

    render.silhouettes(col)
    rows.append(os.path.join(tmp, "shape.png"))
    render.shot(rows[-1], 25, (middle, 0, tall * 0.5), frame, 8, (wide, high))
    render_kit.stack(rows, os.path.abspath(args.out))
    print("STANCE_OK", args.out)


def crop(path, width, height):
    import numpy as np
    img = bpy.data.images.load(path)
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    a, b = (w - width) // 2, (h - height) // 2
    cut = px.reshape(h, w, 4)[b:b + height, a:a + width]
    bpy.data.images.remove(img)
    out = bpy.data.images.new("crop", width, height)
    out.pixels.foreach_set(cut.ravel())
    out.filepath_raw, out.file_format = path, "PNG"
    out.save()
    bpy.data.images.remove(out)


if __name__ == "__main__":
    main()
