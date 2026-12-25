"""Build one species end to end: source .blend, exports, review images and a measured QC report.

  blender --background --factory-startup --python-exit-code 1 --python build_character.py -- \
      --species Species/base_humanoid.json --out ../Characters/BaseHumanoid
"""
import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)

import bpy  # noqa: E402
from charkit import anim_biped, build, export, qc, render, species  # noqa: E402

ANIMATION_SETS = {"biped": anim_biped}


def review_props(ctx):
    """Material swatches and a stand-in blade; both are excluded from every export."""
    rig, h = ctx["rig"], ctx["spec"]["overall_height"]
    for i, mat in enumerate(ctx["mesh"].data.materials):
        s, x = 0.03 * h, 0.6 * h + i * 0.09 * h
        me = bpy.data.meshes.new(f"Swatch_{mat.name}")
        me.from_pydata([(x + a * s, 0, s + b * s) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))], [], [(0, 1, 2, 3)])
        me.materials.append(mat)
        ob = bpy.data.objects.new(me.name, me)
        ob.hide_render = True
        ctx["cols"]["Materials"].objects.link(ob)
    if "RightGrip" not in ctx["bones"]:
        return None
    me = bpy.data.meshes.new("REF_BladeProxy")
    k = h / 6
    pts = [(x * .06 * k, y * k, z * .02 * k) for y in (-.3, 2.6) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    me.from_pydata(pts, [], [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])
    blade = bpy.data.objects.new("REF_BladeProxy", me)
    ctx["cols"]["Animation"].objects.link(blade)
    blade.parent, blade.parent_type, blade.parent_bone = rig, "BONE", "RightGrip"
    blade.location = (0, -rig.data.bones["RightGrip"].length, 0)
    return blade


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--species", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    out = os.path.abspath(args.out)
    dirs = {d: os.path.join(out, d) for d in ("Source", "Exports", "Documentation", "References")}
    images = os.path.join(dirs["Documentation"], "Images")
    for d in (*dirs.values(), images):
        os.makedirs(d, exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    scene = bpy.context.scene
    scene.unit_settings.system = "NONE"
    spec = species.load(args.species)
    anims = ANIMATION_SETS[spec["animation_set"]] if spec["animation_set"] != "none" else None
    ctx = build.build(spec)
    mesh, rig, bones, h = ctx["mesh"], ctx["rig"], ctx["bones"], spec["overall_height"]
    report = {"species": spec["name"], "blender": bpy.app.version_string, "dimensions_xyz": [round(d, 3) for d in mesh.dimensions],
              "cage_faces": len(ctx["cage"].data.polygons),
              "joints": {n: [round(c, 3) for c in b["head"]] for n, b in bones.items() if b["side"] > 0},
              "mesh": qc.mesh_integrity(mesh), "skin": qc.skin_check(mesh, rig)}
    report["clips"] = anims.create(rig, bones) if anims else {}
    blade = review_props(ctx)
    render.setup(ctx["cols"], h)
    if blade:
        blade.hide_render = True
    centre, tmp = (0, 0, h * .5), lambda n: os.path.join(images, f"_tmp_{n}.png")

    shots = [tmp(v) for v in render.VIEWS]
    for (v, az), p in zip(render.VIEWS.items(), shots):
        render.shot(p, az, centre, h * 1.12)
    render.sheet(shots, os.path.join(dirs["References"], f"{spec['name']}_Turnaround.png"), 4)

    cells = []

    def joint_shot(label):
        cells.append(tmp(label))
        render.shot(cells[-1], 38, (0, 0, h * .56), h * 1.55, 8, (420, 460))
    if anims:
        report["joint_tests"] = qc.joint_tests(mesh, rig, bones, anims.JOINT_TESTS, joint_shot)
        render.sheet(cells, os.path.join(images, "JointTests.png"), 5)

    if blade:
        blade.hide_render = False
    rest = qc.posed_vertices(mesh)
    tris, edges = qc.triangles(mesh.data), qc.np.array([e.vertices[:] for e in mesh.data.edges])
    for clip, info in report["clips"].items():
        anims.activate(rig, clip)
        last, step = info["frames"][1], max(1, info["frames"][1] // 8)
        worst, cells = {}, []
        for f in range(last + 1):
            scene.frame_set(f)
            d = qc.deformation(mesh, rest, tris, edges)
            for k, pick in (("volume_ratio", min), ("max_edge_stretch", max), ("lowest_point", min), ("self_intersecting_triangle_pairs", max)):
                worst[k] = pick(worst.get(k, d[k]), d[k])
            if f % step == 0 and len(cells) < 8:
                cells.append(tmp(f"{clip}{f}"))
                render.shot(cells[-1], 90 if info["loop"] and clip != "Idle" else 30, (0, 0, h * .56), h * 1.45, 8, (400, 460))
        info["deformation_worst_frame"] = worst
        render.sheet(cells, os.path.join(images, f"Clip_{clip}.png"), len(cells))
    export.clear_action(rig)
    if blade:
        blade.hide_render = True

    from charkit.posing import reset
    reset(rig)
    scene.frame_set(0)
    report["voxel_occupancy"], cells = [], []
    mesh.hide_render = True
    for size in spec["voxel"]["test_voxel_sizes"]:
        size = size * h / 6
        res, data = qc.voxel_report(mesh, spec, bones, size)
        res["pose_transfer"] = {} if not anims else {c: qc.pose_transfer(data, size, anims.solve(bones, anims.CLIPS[c]["sample"](t))[0], bones)
                                for c, t in (("Idle", 0), ("Attack_Slash", 13 / 24), ("Run", 0.15))}
        report["voxel_occupancy"].append(res)
        prev = qc.voxel_preview(data, size, mesh, "REVIEW_Voxels", ctx["cols"]["Reference"])
        cells.append(tmp(f"vox{size}"))
        render.shot(cells[-1], 32, centre, h * 1.12, 8)
        me = prev.data
        bpy.data.objects.remove(prev)
        bpy.data.meshes.remove(me)
    mesh.hide_render = False
    render.sheet(cells, os.path.join(images, "VoxelResolutions.png"), len(cells))

    vox = export.make_voxel_source(ctx)
    export.export_all(ctx, vox, dirs["Exports"], anims.activate if anims else None, list(report["clips"]))
    vox.hide_viewport = True

    scene.frame_set(0)
    reset(rig)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(dirs["Source"], f"{spec['name']}.blend"), compress=True)
    with open(os.path.join(dirs["Documentation"], "QC_Report.json"), "w", encoding="utf-8") as fh:
        json.dump(report, fh, indent=1)
    print("BUILD_OK", out)


main()
