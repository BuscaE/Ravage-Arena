"""Review sheet of a saved weapon: flat, edge, angled, hilt and head close-ups, and held by a 6-stud figure at 40 studs.

blender --background --factory-startup --python-exit-code 1 --python review.py -- <Name> [<Name> ...]
"""

import math
import os
import sys
import tempfile

import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
WIDTH = 1500


def aim(camera, eye, target, roll_up=(0, 0, 1)):
    forward = (Vector(target) - Vector(eye)).normalized()
    right = forward.cross(Vector(roll_up)).normalized()
    up = right.cross(forward)
    m = Matrix((right, up, -forward)).transposed().to_4x4()
    m.translation = Vector(eye)
    camera.matrix_world = m


def bounds(objects):
    points = [o.matrix_world @ v.co for o in objects for v in o.data.vertices]
    low = Vector([min(p[i] for p in points) for i in range(3)])
    high = Vector([max(p[i] for p in points) for i in range(3)])
    return low, high


def shot(scene, size, path):
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(path)
    pixels = np.array(image.pixels[:], dtype=np.float32).reshape(size[1], size[0], 4)
    bpy.data.images.remove(image)
    return pixels


def figure():
    """A plain 6.2-stud fighter with 0.6 forearms, fist at the origin, only for judging size."""
    mat = bpy.data.materials.new("Figure")
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (0.02, 0.045, 0.10, 1)
    made = []
    # Blender axes, relative to the fist: the body stands behind (+Y) and beside (-X) the weapon.
    foot = -3.0
    for size, at in (
        ((0.8, 0.8, 2.6), (-0.35, 1.3, foot + 1.3)), ((0.8, 0.8, 2.6), (-1.35, 1.3, foot + 1.3)),
        ((1.9, 1.0, 2.2), (-0.85, 1.3, foot + 3.7)), ((1.1, 1.1, 1.2), (-0.85, 1.3, foot + 5.5)),
        ((0.6, 1.4, 0.6), (0.0, 0.7, 0.0)), ((0.6, 0.6, 1.3), (0.0, 1.3, 0.6)),
        ((0.6, 0.6, 2.4), (-2.1, 1.3, foot + 3.5)),
    ):
        bpy.ops.mesh.primitive_cube_add(size=1, location=at)
        o = bpy.context.object
        o.scale = size
        o.data.materials.append(mat)
        made.append(o)
    return made


def review(name):
    bpy.ops.wm.open_mainfile(filepath=os.path.join(HERE, name, "Source", f"{name}.blend"))
    scene = bpy.context.scene
    parts = [o for o in scene.collection.all_objects if o.type == "MESH"]
    low, high = bounds(parts)
    centre, length = (low + high) / 2, high.y - low.y

    scene.render.engine = "BLENDER_EEVEE"
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("Sky")
    scene.world = world
    world.use_nodes = True
    background = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    background.inputs["Color"].default_value = (0.16, 0.19, 0.25, 1)
    background.inputs["Strength"].default_value = 1.0
    for energy, rotation in ((3.0, (35, -25, 0)), (1.6, (60, 70, 0)), (1.0, (-50, 20, 0))):
        light = bpy.data.lights.new("Sun", "SUN")
        light.energy = energy
        o = bpy.data.objects.new("Sun", light)
        o.rotation_euler = [math.radians(a) for a in rotation]
        scene.collection.objects.link(o)
    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    data = camera.data
    tmp = os.path.join(tempfile.gettempdir(), f"weapon_review_{os.getpid()}.png")

    rows = []
    data.type = "ORTHO"
    data.ortho_scale = max(length * 1.08, (high.x - low.x) * 1.1 * WIDTH / 440)
    aim(camera, (centre.x, centre.y, 20), (centre.x, centre.y, 0), (1, 0, 0))  # the flat, tip to the right
    rows.append(shot(scene, (WIDTH, 440), tmp))
    aim(camera, (-20, centre.y, 0), (0, centre.y, 0))  # from the edge side
    rows.append(shot(scene, (WIDTH, 240), tmp))

    data.type = "PERSP"
    data.lens = 65
    reach = max(length, (high.x - low.x) * 3)
    aim(camera, (-reach * 0.9, centre.y - reach * 0.75, reach * 0.85), (centre.x, centre.y, 0))
    wide = shot(scene, (WIDTH // 2, 520), tmp)
    data.lens = 80
    hilt = Vector((0, 0.15, 0))
    head = Vector((0, low.y + 0.55, 0))
    aim(camera, hilt + Vector((-2.6, -2.2, 3.4)), hilt)
    a = shot(scene, (WIDTH // 4, 520), tmp)
    bulk = max(1.0, (high.x - low.x) / 1.2)
    aim(camera, head + Vector((-2.8, -2.0, 3.0)) * bulk, head)
    b = shot(scene, (WIDTH // 4, 520), tmp)
    rows.append(np.concatenate((wide, a, b), axis=1))

    # Held point forward and up, seen from the front-side at 40 studs with Roblox's 70 degree vertical view.
    tilt = Matrix.Rotation(math.radians(-55), 4, "X")
    for o in parts:
        o.matrix_world = tilt @ o.matrix_world
    figure()
    data.sensor_fit = "VERTICAL"
    data.angle_y = math.radians(70)
    target = Vector((-0.8, 0, 0.3))
    aim(camera, target + Vector((0.75, -0.62, 0.22)).normalized() * 40, target)
    far = shot(scene, (WIDTH, 800), tmp)[260:540, 500:1000]
    aim(camera, target + Vector((0.75, -0.62, 0.22)).normalized() * 11, target)
    near = shot(scene, (1000, 560), tmp)[:, 100:900]
    strip = np.empty((560, WIDTH, 4), dtype=np.float32)
    strip[:] = near[0, 0]  # the sky around the two views
    strip[:280, :500] = far
    strip[:, 600:1400] = near
    rows.append(strip)
    os.remove(tmp)

    # Blender images start at the bottom row, so the first row of the sheet is stacked last.
    gap = np.zeros((6, WIDTH, 4), dtype=np.float32)
    gap[..., 3] = 1
    stacked = []
    for row in reversed(rows):
        stacked += [row, gap]
    sheet = np.concatenate(stacked[:-1], axis=0)
    out = os.path.join(HERE, name, "Documentation", f"{name}_Review.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    image = bpy.data.images.new("Sheet", WIDTH, sheet.shape[0], alpha=True)
    image.pixels.foreach_set(sheet.ravel())
    image.filepath_raw = out
    image.file_format = "PNG"
    image.save()
    print(f"sheet {out}")


for weapon in sys.argv[sys.argv.index("--") + 1:]:
    review(weapon)
