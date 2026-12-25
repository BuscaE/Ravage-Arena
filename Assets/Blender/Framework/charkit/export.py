"""Exports. Source objects are selected explicitly, so review and reference objects can never leak out."""
import json
import os
import bpy
from . import species as sp

FBX = dict(
    use_selection=True, object_types={"ARMATURE", "MESH"}, apply_scale_options="FBX_SCALE_UNITS",
    axis_forward="Z", axis_up="Y", add_leaf_bones=False, use_mesh_modifiers=False, use_armature_deform_only=False,
    mesh_smooth_type="FACE", use_custom_props=False, path_mode="COPY", embed_textures=True,
)


def clear_action(rig):
    if rig.animation_data:
        rig.animation_data.action = None


def _select(*objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]


def make_voxel_source(ctx):
    """Static, unparented, unmodified copy of the render mesh: one closed solid in the rest pose."""
    name = ctx["spec"]["name"] + "_VoxelSource"
    obj = bpy.data.objects.new(name, ctx["mesh"].data.copy())
    obj.data.name = name
    ctx["cols"]["Export"].objects.link(obj)
    obj.hide_render = True
    return obj


def export_all(ctx, voxel_obj, out_dir, activate, clip_names):
    os.makedirs(out_dir, exist_ok=True)
    name, rig, mesh = ctx["spec"]["name"], ctx["rig"], ctx["mesh"]
    path = lambda suffix: os.path.join(out_dir, f"{name}_{suffix}")
    clear_action(rig)
    _select(rig, mesh)
    bpy.ops.export_scene.fbx(filepath=path("Rigged.fbx"), bake_anim=False, **FBX)
    gltf = dict(use_selection=True, export_yup=True, export_skins=True, export_influence_nb=4,
                export_def_bones=False, export_extras=False, export_apply=False)
    bpy.ops.export_scene.gltf(filepath=path("Rigged.glb"), export_format="GLB", export_animations=False, **gltf)
    # Roblox accepts one animation track per file, so each clip gets its own FBX.
    for clip in clip_names:
        activate(rig, clip)
        bpy.ops.export_scene.fbx(
            filepath=path(f"Anim_{clip}.fbx"), bake_anim=True, bake_anim_use_all_bones=True, bake_anim_use_nla_strips=False,
            bake_anim_use_all_actions=False, bake_anim_force_startend_keying=False, bake_anim_step=1.0,
            bake_anim_simplify_factor=0.0, **FBX)
    if clip_names:
        bpy.ops.export_scene.gltf(filepath=path("AllAnimations.glb"), export_format="GLB", export_animations=True,
                                  export_animation_mode="ACTIONS", **gltf)
    clear_action(rig)
    _select(voxel_obj)
    bpy.ops.wm.obj_export(filepath=path("VoxelSource.obj"), export_selected_objects=True, export_triangulated_mesh=True,
                          export_uv=False, export_normals=True, export_materials=True, forward_axis="Z", up_axis="Y",
                          apply_modifiers=False, path_mode="STRIP")
    bpy.ops.object.select_all(action="DESELECT")
    write_voxel_meta(ctx, voxel_obj, path("VoxelMeta.json"))


def to_file_space(v):
    """Character space (Z up, faces -Y) -> exported/Roblox space (Y up, faces -Z): (x, y, z) -> (-x, z, y)."""
    return [round(-v.x, 6), round(v.z, 6), round(v.y, 6)]


def write_voxel_meta(ctx, obj, path):
    spec, bones = ctx["spec"], ctx["bones"]
    names = [g.name for g in obj.vertex_groups]
    region_of = {b: r for r, bs in spec["voxel"]["regions"].items() for b in bs}
    order = [n for n, b in bones.items() if b["deform"]]
    index = {n: i for i, n in enumerate(order)}
    dominant = []
    for v in ctx["mesh"].data.vertices:
        g = max(v.groups, key=lambda x: x.weight)
        dominant.append(index[ctx["mesh"].vertex_groups[g.group].name])
    data = {
        "species": spec["name"], "schema": spec["schema"],
        "space": "Y up, faces -Z, origin on the ground between the feet, 1 unit = 1 stud. Matches VoxelSource.obj.",
        "note": "Region labels classify function only. They are not detachable parts, hitboxes or fracture seams.",
        "overall_height": spec["overall_height"], "proportions": spec["proportions"],
        "materials": {k: {"color_linear": v["color"]} for k, v in spec["materials"].items()},
        "bones": [{"name": n, "parent": bones[n]["parent"], "head": to_file_space(bones[n]["head"]),
                   "tail": to_file_space(bones[n]["tail"]), "region": region_of.get(n)} for n in order],
        "anchors": spec["voxel"]["anchors"],
        "vertex_dominant_bone": dominant,
    }
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(data, fh, separators=(",", ":"))
