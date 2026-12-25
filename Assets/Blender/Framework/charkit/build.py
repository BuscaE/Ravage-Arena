"""Turn a species definition into organised, baked Blender objects."""
import json
import bpy
import bmesh
from mathutils import Vector
from . import species as sp
from .topology import build_cage

SUBCOLLECTIONS = ("Geometry", "Armature", "Materials", "Animation", "Export", "Reference")
SOLE_SNAP = 0.045
MAX_INFLUENCES = 4


def collection(name, parent):
    col = bpy.data.collections.get(name) or bpy.data.collections.new(name)
    if col.name not in parent.children:
        parent.children.link(col)
    return col


def make_collections(spec):
    root = collection(f"Character_{spec['name']}", bpy.context.scene.collection)
    return {s: collection(f"{spec['name']}_{s}", root) for s in SUBCOLLECTIONS}


def make_materials(spec):
    mats = {}
    for name, cfg in spec["materials"].items():
        mat = bpy.data.materials.new(name)
        mat.use_fake_user = True
        rgba = (*cfg["color"], 1.0)
        mat.diffuse_color = rgba
        if not mat.node_tree:
            mat.use_nodes = True
        bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = cfg["roughness"]
        bsdf.inputs["Metallic"].default_value = 0.0
        mats[name] = mat
    return mats


def _mesh_object(name, cage, mats, col):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([v[:] for v in cage.verts], [], cage.faces)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    order = list(mats)
    for m in order:
        mesh.materials.append(mats[m])
    for poly, m in zip(mesh.polygons, cage.mats):
        poly.material_index = order.index(m)
        poly.use_smooth = True
    for i, weights in enumerate(cage.weights):
        for bone, w in weights.items():
            if w > 0:
                group = obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)
                group.add([i], w, "REPLACE")
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    return obj


def _bake_subdivision(cage_obj, name, col):
    """Evaluate one Catmull-Clark level into plain geometry; no modifier survives into the source mesh."""
    mod = cage_obj.modifiers.new("Subdivision", "SUBSURF")
    mod.levels = mod.render_levels = 1
    mod.use_limit_surface = False
    deps = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(cage_obj.evaluated_get(deps), preserve_all_data_layers=True, depsgraph=deps)
    cage_obj.modifiers.remove(mod)
    mesh.name = name
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    for g in cage_obj.vertex_groups:
        if g.name not in obj.vertex_groups:
            obj.vertex_groups.new(name=g.name)
    return obj


def _clean_weights(obj):
    for v in obj.data.vertices:
        ranked = sorted(((g.weight, g.group) for g in v.groups), reverse=True)
        keep = [(w, g) for w, g in ranked[:MAX_INFLUENCES] if w >= 0.02]
        total = sum(w for w, _ in keep)
        kept = {g for _, g in keep}
        for _, g in ranked:
            if g not in kept:
                obj.vertex_groups[g].remove([v.index])
        for w, g in keep:
            obj.vertex_groups[g].add([v.index], w / total, "REPLACE")


def _paint(spec, obj, bones, scale):
    names = [m.name for m in obj.data.materials]
    for rule in spec.get("paint", []):
        head = bones[rule["bone"]]["head"]
        k = scale * spec["proportions"]["head_scale"] if rule["bone"] == "Head" else scale
        lo, hi = Vector(rule["min"]) * k, Vector(rule["max"]) * k
        for poly in obj.data.polygons:
            p = poly.center - head
            x = abs(p.x) if rule.get("mirror") else p.x
            if lo.x <= x <= hi.x and lo.y <= p.y <= hi.y and lo.z <= p.z <= hi.z:
                poly.material_index = names.index(rule["material"])


def make_armature(spec, bones, col):
    data = bpy.data.armatures.new(f"{spec['name']}_Armature")
    obj = bpy.data.objects.new(f"{spec['name']}_Rig", data)
    col.objects.link(obj)
    obj.show_in_front = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    for name, b in bones.items():
        eb = data.edit_bones.new(name)
        eb.head, eb.tail = b["head"], b["tail"]
        d, f, _ = sp.limb_axes(b["tail"] - b["head"])
        eb.align_roll(f)
        eb.use_deform = b["deform"]
        if b["parent"]:
            eb.parent = data.edit_bones[b["parent"]]
    bpy.ops.object.mode_set(mode="OBJECT")
    groups = {"Deform": [n for n, b in bones.items() if b["deform"]],
              "Control": [n for n, b in bones.items() if not b["deform"]]}
    for gname, members in groups.items():
        bc = data.collections.new(gname)
        for n in members:
            bc.assign(data.bones[n])
    for pb in obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return obj


def build(spec):
    cols = make_collections(spec)
    mats = make_materials(spec)
    bones = sp.resolve_skeleton(spec)
    cage = build_cage(spec, bones)
    name = spec["name"]

    cage_obj = _mesh_object(f"{name}_Cage", cage, mats, cols["Reference"])
    mesh_obj = _bake_subdivision(cage_obj, f"{name}_Mesh", cols["Geometry"])

    zs = [v.co.z for v in mesh_obj.data.vertices]
    zmin, zmax = min(zs), max(zs)
    scale = sp.ground_and_scale(spec, bones, zmin, zmax)
    for obj in (cage_obj, mesh_obj):
        for v in obj.data.vertices:
            v.co = (v.co - Vector((0, 0, zmin))) * scale
    for v in mesh_obj.data.vertices:
        if v.co.z < SOLE_SNAP * scale:
            v.co.z = 0.0
    _clean_weights(mesh_obj)
    _paint(spec, mesh_obj, bones, scale)
    mesh_obj.data.update()

    rig = make_armature(spec, bones, cols["Armature"])
    mesh_obj.parent = rig
    mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    mod.use_deform_preserve_volume = False  # Roblox skins linearly; preview the same way.
    cage_obj.hide_render = True
    cage_obj.hide_viewport = True

    rig["charkit_species"] = name
    rig["charkit_schema"] = spec["schema"]
    rig["charkit_build_scale"] = scale
    rig["charkit_proportions"] = json.dumps(spec["proportions"])
    return {"spec": spec, "cols": cols, "bones": bones, "mesh": mesh_obj, "cage": cage_obj, "rig": rig, "scale": scale}
