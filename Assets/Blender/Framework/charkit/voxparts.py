"""Characters modelled as closed, rigidly weighted parts laid out on the voxel grid.

Coordinates are in cells of 0.2 studs, Blender axes (+X is the character's left, -Y its front). x = 0 is the
middle of the centre column, so column k spans k-0.5 .. k+0.5; y and z are cell boundaries.
"""
import math
import bmesh
import bpy
from mathutils import Vector

CELL = 0.2
SIDES = ("Left", "Right")


def srgb_to_linear(v):
    v /= 255
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def material(name, rgb, roblox="SmoothPlastic", toughness=None, plate=None):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat["srgb"], mat["roblox"] = list(rgb), roblox
    if toughness is not None:
        mat["toughness"] = toughness
    if plate:
        mat["plate"] = plate
    rgba = (*[srgb_to_linear(c) for c in rgb], 1.0)
    mat.diffuse_color = rgba
    if not mat.node_tree:
        mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = 0.45 if roblox == "Metal" else 0.8
    bsdf.inputs["Metallic"].default_value = 0.35 if roblox == "Metal" else 0.0
    if roblox == "Neon":
        bsdf.inputs["Emission Color"].default_value = rgba
        bsdf.inputs["Emission Strength"].default_value = 1.6
    return mat


def cols(a, b=None):
    """x extent covering whole columns a..b."""
    b = a if b is None else b
    return (a - 0.5, b + 0.5)


class Builder:
    def __init__(self, name, budget, flesh, joints, centred=True):
        """joints: bone -> head for centre and left bones; 'LeftHandTip' and 'LeftToe' give the end directions.
        centred: pad the grid in depth until its middle is the point between the hips, about which the game turns it."""
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.context.preferences.filepaths.save_version = 0
        scene = bpy.context.scene
        scene.unit_settings.system = "NONE"
        scene["kit_name"], scene["kit_budget"] = name, budget
        scene["kit_flesh"], scene["kit_centred"] = list(flesh), int(centred)
        self.name, self.count = name, 0
        self.mats = {}
        self.rig = self._armature(joints)
        self.posed = False

    @classmethod
    def on(cls, name, rig):
        """Add parts, modelled in the I-pose, to an existing skinned character."""
        self = cls.__new__(cls)
        self.name, self.count, self.mats, self.rig, self.posed = name, 0, {}, rig, True
        return self

    def paint(self, name, rgb, roblox="SmoothPlastic", toughness=None, plate=None):
        """toughness: 1 to 255, 100 (or None) = flesh. plate: the armour plate these cells belong to; left and right
        plates are two paints, and several paints (iron and its trim) may share one plate."""
        self.mats[name] = material(f"MAT_{self.name}_{name}", rgb, roblox, toughness, plate)

    def _armature(self, joints):
        from export_kit import BONES
        points = {k: Vector(v) * CELL for k, v in joints.items()}
        for k in list(points):
            if k.startswith("Left"):
                p = points[k]
                points["Right" + k[4:]] = Vector((-p.x, p.y, p.z))
        data = bpy.data.armatures.new(f"{self.name}_Armature")
        rig = bpy.data.objects.new(f"{self.name}_Rig", data)
        bpy.context.scene.collection.objects.link(rig)
        bpy.context.view_layer.objects.active = rig
        bpy.ops.object.mode_set(mode="EDIT")
        for bone, parent in BONES:
            side = "Right" if bone.startswith("Right") else "Left"
            tail = {"Pelvis": "Torso", "Torso": "Neck", "Neck": "Head", "Head": "Crown",
                    side + "UpperArm": side + "Forearm", side + "Forearm": side + "Hand",
                    side + "Hand": side + "HandTip", side + "Thigh": side + "Shin",
                    side + "Shin": side + "Foot", side + "Foot": side + "Toe"}[bone]
            eb = data.edit_bones.new(bone)
            eb.head, eb.tail = points[bone], points[tail]
            if parent:
                eb.parent = data.edit_bones[parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        return rig

    def hull(self, points, bone, mat, layer=0, mirror=False, paint=False):
        """A closed convex part. mirror adds the other side, swapping Left and Right in the bone name."""
        for sign in (1, -1) if mirror else (1,):
            name = bone
            if sign < 0 and bone:
                name = "Right" + bone[4:] if bone.startswith("Left") else bone.replace("Right", "Left")
            self.count += 1
            label = f"{'PAINT' if paint else 'P'}_{self.count:03d}_{name or 'any'}"
            bm = bmesh.new()
            for x, y, z in points:
                bm.verts.new((sign * x * CELL, y * CELL, z * CELL))
            result = bmesh.ops.convex_hull(bm, input=bm.verts)
            bmesh.ops.delete(bm, geom=[v for v in result["geom_interior"] if isinstance(v, bmesh.types.BMVert)],
                             context="VERTS")
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            mesh = bpy.data.meshes.new(label)
            bm.to_mesh(mesh)
            bm.free()
            mesh.materials.append(self.mats[mat])
            obj = bpy.data.objects.new(label, mesh)
            bpy.context.scene.collection.objects.link(obj)
            obj["kit_layer"], obj["kit_ipose"] = layer, int(self.posed)
            if paint:
                obj["kit_paint"], obj["kit_bone"] = 1, name or ""
                obj.display_type = "WIRE"
                obj.hide_render = True
            else:
                obj.vertex_groups.new(name=name).add(range(len(mesh.vertices)), 1.0, "REPLACE")
                obj.parent = self.rig
                obj.modifiers.new("Armature", "ARMATURE").object = self.rig

    def box(self, x, y, z, bone, mat, **kw):
        self.hull([(a, b, c) for a in x for b in y for c in z], bone, mat, **kw)

    def taper(self, z, bottom, top, bone, mat, **kw):
        """bottom/top = (x0, x1, y0, y1) rectangles at the two heights."""
        self.hull([(x, y, zz) for zz, r in zip(z, (bottom, top)) for x in r[:2] for y in r[2:]], bone, mat, **kw)

    def round(self, x, y, z, cut, bone, mat, **kw):
        """A box with its vertical edges chamfered by `cut` cells."""
        pts = []
        for c in z:
            for a, sx in zip(x, (1, -1)):
                for b, sy in zip(y, (1, -1)):
                    pts += [(a + sx * cut, b, c), (a, b + sy * cut, c)]
        self.hull(pts, bone, mat, **kw)

    def decal(self, x, y, z, mat, bone="", mirror=False):
        self.box(x, y, z, bone, mat, paint=True, mirror=mirror)

    def save(self, path, spread_arm=0.0, spread_leg=0.0):
        scene = bpy.context.scene
        scene["kit_spread_arm"], scene["kit_spread_leg"] = spread_arm, spread_leg
        bpy.ops.wm.save_as_mainfile(filepath=path, compress=True)
