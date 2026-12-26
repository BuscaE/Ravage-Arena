"""Weapon building blocks, written in the game's grip space (Roblox axes).

-Z runs from the hand along the weapon, +X leads the swing (the edge), +Y is the flat's normal.
Every part is one Blender object with its mesh in part-local axes and its transform on the object, so
the exporter can read it back exactly. Roblox <-> Blender: (x, y, z) -> (-x, z, y) (its own inverse).

Roblox part conventions relied on:
- Cylinder: axis along local X, circular with diameter min(size.Y, size.Z) (Enum.PartType docs).
- WedgePart: full bottom face, full back face (+Z); the slope runs from the bottom front edge
  (y=-h/2, z=-d/2) up to the top back edge (y=+h/2, z=+d/2). The engine docs do not state this; it is
  the construction used by the usual two-wedge triangle, to be confirmed once in Studio.
"""

import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

CYLINDER_SIDES = 24


def v(x, y, z):
    return Vector((x, y, z))


def to_blender(p):
    return Vector((-p[0], p[2], p[1]))


def axes(right=(1, 0, 0), up=(0, 1, 0), back=None):
    """Rotation given by where the part's local X and Y point, in grip space."""
    r = Vector(right).normalized()
    u = Vector(up).normalized()
    b = r.cross(u)
    if back is not None:
        assert (b - Vector(back).normalized()).length < 1e-5, "axes are not right handed"
    return Matrix(((r.x, u.x, b.x), (r.y, u.y, b.y), (r.z, u.z, b.z)))


def turn(axis, degrees):
    return Matrix.Rotation(math.radians(degrees), 3, axis)


class Weapon:
    def __init__(self, name):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.name = name
        self.materials = {}

    def _material(self, color, material):
        key = (tuple(color), material)
        if key not in self.materials:
            mat = bpy.data.materials.new(f"{material}_{color[0]}_{color[1]}_{color[2]}")
            linear = [((c / 255) / 12.92 if c / 255 <= 0.04045 else (((c / 255) + 0.055) / 1.055) ** 2.4) for c in color]
            mat.diffuse_color = (*linear, 1)
            mat.use_nodes = True
            bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            bsdf.inputs["Base Color"].default_value = (*linear, 1)
            metal = material == "Metal"
            bsdf.inputs["Metallic"].default_value = 0.7 if metal else 0.0
            bsdf.inputs["Roughness"].default_value = 0.38 if metal else 0.75
            self.materials[key] = mat
        return self.materials[key]

    def _add(self, name, shape, local_verts, faces, size, position, rotation, color, material):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([to_blender(p) for p in local_verts], [], faces)
        mesh.update()
        mesh.materials.append(self._material(color, material))
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        # World = C * CFrame * C with C the axis swap; C is its own inverse and a rotation.
        c = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))
        m = (c @ (rotation or Matrix.Identity(3)) @ c).to_4x4()
        m.translation = to_blender(position)
        obj.matrix_world = m
        obj["shape"] = shape
        obj["size"] = [float(s) for s in size]
        obj["color"] = [int(n) for n in color]
        obj["material"] = material
        obj["order"] = len(bpy.context.scene.collection.objects)
        return obj

    def block(self, name, size, position, color, material="Metal", rotation=None):
        x, y, z = (s / 2 for s in size)
        verts = [(sx * x, sy * y, sz * z) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
        faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        return self._add(name, "Block", verts, faces, size, position, rotation, color, material)

    def wedge(self, name, size, position, color, material="Metal", rotation=None):
        x, y, z = (s / 2 for s in size)
        verts = [(-x, -y, -z), (x, -y, -z), (-x, -y, z), (x, -y, z), (-x, y, z), (x, y, z)]
        faces = [(0, 1, 3, 2), (2, 3, 5, 4), (0, 4, 5, 1), (0, 2, 4), (1, 5, 3)]
        return self._add(name, "Wedge", verts, faces, size, position, rotation, color, material)

    def cylinder(self, name, length, diameter, position, color, material="Metal", rotation=None):
        r, h, n = diameter / 2, length / 2, CYLINDER_SIDES
        ring = [(math.cos(2 * math.pi * i / n) * r, math.sin(2 * math.pi * i / n) * r) for i in range(n)]
        verts = [(-h, a, b) for a, b in ring] + [(h, a, b) for a, b in ring]
        faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
        faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        return self._add(name, "Cylinder", verts, faces, (length, diameter, diameter), position, rotation, color, material)

    def enlarge(self, obj, factor, about):
        """Grows a part and its distance from a point, keeping the mesh exact (no object scale)."""
        for vertex in obj.data.vertices:
            vertex.co *= factor
        centre = to_blender(about)
        obj.location = centre + (obj.location - centre) * factor
        obj["size"] = [float(n) * factor for n in obj["size"]]

    def save(self):
        here = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
        out = os.path.join(here, "Source", f"{self.name}.blend")
        os.makedirs(os.path.dirname(out), exist_ok=True)
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)
        print(f"saved {out} ({len(bpy.context.scene.collection.objects)} parts)")


# Rotations used by several weapons.
AXIS_Z = axes(right=(0, 0, -1), up=(0, 1, 0))  # a cylinder lying along the handle
AXIS_Y = axes(right=(0, 1, 0), up=(-1, 0, 0))  # a cylinder whose flat faces show on the blade's flat
AXIS_X = Matrix.Identity(3)


def point_along_blade(side):
    """Rotation of a wedge that narrows towards -Z and keeps its sharp face on the given side (+1: +X)."""
    return axes(right=(0, -side, 0), up=(side, 0, 0))


def flare_along_blade(side):
    """The opposite: a wedge that grows towards -Z, its slope on the given side."""
    return axes(right=(0, side, 0), up=(side, 0, 0))
