"""Review renders. Cameras, lights and floor live in the Reference collection and are never exported.
REVIEW=fast in the environment takes the software renderer (soft.py) instead of EEVEE."""
import math
import os
import bpy
from mathutils import Vector
from . import soft

VIEWS = {"front": 0, "side": 90, "back": 180, "three_quarter": 38}


def setup(cols, height):
    scene = bpy.context.scene
    col = cols["Reference"]
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "Standard"
    scene.eevee.taa_render_samples = 16  # the graphics card is shared with Studio
    world = bpy.data.worlds.get("ReviewWorld") or bpy.data.worlds.new("ReviewWorld")
    if not world.node_tree:
        world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.42, 0.45, 0.50, 1)
    bg.inputs[1].default_value = 0.45
    scene.world = world
    for name, rot, energy in (("Key", (48, 0, 35), 2.3), ("Fill", (60, 0, -60), 0.6), ("Rim", (-55, 0, 20), 1.2)):
        light = bpy.data.lights.new(f"Review_{name}", "SUN")
        light.energy, light.angle = energy, 0.15
        ob = bpy.data.objects.new(f"Review_{name}", light)
        ob.rotation_euler = [math.radians(a) for a in rot]
        col.objects.link(ob)
    cam_data = bpy.data.cameras.new("Review_Camera")
    cam_data.type = "ORTHO"
    cam = bpy.data.objects.new("Review_Camera", cam_data)
    col.objects.link(cam)
    scene.camera = cam
    s = height * 3
    mesh = bpy.data.meshes.new("Review_Floor")
    mesh.from_pydata([(-s, -s, -0.004), (s, -s, -0.004), (s, s, -0.004), (-s, s, -0.004)], [], [(0, 1, 2, 3)])
    mat = bpy.data.materials.new("REF_Floor")
    mat.diffuse_color = (0.16, 0.17, 0.19, 1)
    if not mat.node_tree:
        mat.use_nodes = True
    next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0.16, 0.17, 0.19, 1)
    mesh.materials.append(mat)
    col.objects.link(bpy.data.objects.new("Review_Floor", mesh))


def silhouettes(floor_and_lights):
    """From here on everything is a black shape on the background."""
    black = bpy.data.materials.new("Black")
    if not black.node_tree:
        black.use_nodes = True
    next(n for n in black.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (0, 0, 0, 1)
    bpy.context.view_layer.material_override = black
    for ob in floor_and_lights.objects:
        ob.hide_render = ob.type != "CAMERA"


def shot(path, azimuth, target, size, elevation=6, res=(700, 900)):
    scene, cam = bpy.context.scene, bpy.context.scene.camera
    a, e = math.radians(azimuth), math.radians(elevation)
    direction = Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))
    cam.location = Vector(target) + direction * 40
    cam.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
    cam.data.ortho_scale = size
    cam.data.clip_end = 200
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.filepath = path
    if os.environ.get("REVIEW") == "fast":
        soft.render(path, *res)
    else:
        bpy.ops.render.render(write_still=True)


def sheet(paths, out, columns):
    """Tile equal-size PNGs into one image using Blender's own image API."""
    import numpy as np
    tiles = []
    for p in paths:
        img = bpy.data.images.load(p)
        w, h = img.size
        px = np.empty(w * h * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        tiles.append(px.reshape(h, w, 4))
        bpy.data.images.remove(img)
    h, w = tiles[0].shape[:2]
    rows = math.ceil(len(tiles) / columns)
    canvas = np.ones((rows * h, columns * w, 4), dtype=np.float32)
    for i, t in enumerate(tiles):
        r, c = rows - 1 - i // columns, i % columns
        canvas[r * h:(r + 1) * h, c * w:(c + 1) * w] = t
    img = bpy.data.images.new("sheet", columns * w, rows * h)
    img.pixels.foreach_set(canvas.ravel())
    img.filepath_raw = out
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
    for p in paths:
        os.remove(p)
