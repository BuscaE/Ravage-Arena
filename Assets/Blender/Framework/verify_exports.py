"""Re-import every export into an empty scene and compare it with the source .blend.

This proves the files are intact. It does not prove Roblox compatibility; only a Studio import can.
  blender --background --factory-startup --python-exit-code 1 --python verify_exports.py -- ../Characters/BaseHumanoid BaseHumanoid
"""
import json
import os
import sys
import bpy
import numpy as np
from mathutils.kdtree import KDTree

sys.dont_write_bytecode = True
root, name = sys.argv[sys.argv.index("--") + 1:][:2]
exports = os.path.join(root, "Exports")
path = lambda s: os.path.join(exports, f"{name}_{s}")


def snapshot(rig, mesh, frames):
    out = {"bones": {b.name: b.parent.name if b.parent else None for b in rig.data.bones},
           "materials": sorted(m.name.split(".")[0] for m in mesh.data.materials if m)}
    out["used"] = sorted({mesh.data.materials[p.material_index].name.split(".")[0] for p in mesh.data.polygons})
    groups = [g.name for g in mesh.vertex_groups]
    out["weights"] = [{groups[g.group]: g.weight for g in v.groups if g.weight > 1e-4} for v in mesh.data.vertices]
    out["rest"] = np.array([(mesh.matrix_world @ v.co)[:] for v in mesh.data.vertices])
    for f in frames:
        bpy.context.scene.frame_set(f)
        ev = mesh.evaluated_get(bpy.context.evaluated_depsgraph_get())
        me = ev.to_mesh()
        out[f] = np.array([(ev.matrix_world @ v.co)[:] for v in me.vertices])
        ev.to_mesh_clear()
    return out


def find(kind):
    return next(o for o in bpy.data.objects if o.type == kind and (kind != "MESH" or o.vertex_groups))


def activate(rig, action):
    rig.animation_data_create()
    rig.animation_data.action = action
    rig.animation_data.action_slot = action.slots[0]


bpy.ops.wm.open_mainfile(filepath=os.path.join(root, "Source", f"{name}.blend"))
rig, mesh = bpy.data.objects[f"{name}_Rig"], bpy.data.objects[f"{name}_Mesh"]
clips = {a.name: int(a.frame_end) for a in bpy.data.actions}
source = {None: snapshot(rig, mesh, [0])}
for c, end in clips.items():
    activate(rig, bpy.data.actions[c])
    source[c] = snapshot(rig, mesh, [0, end // 3, end // 2, end])
ok_all = True


def compare(label, got, want, frames):
    global ok_all
    kd = KDTree(len(want["rest"]))
    for i, c in enumerate(want["rest"]):
        kd.insert(c, i)
    kd.balance()
    match = [kd.find(c) for c in got["rest"]]
    idx = np.array([m[1] for m in match])
    rest_err = max(m[2] for m in match)
    weight_err = max(abs(got["weights"][i].get(b, 0) - want["weights"][j].get(b, 0))
                     for i, j in enumerate(idx) for b in got["weights"][i].keys() | want["weights"][j].keys())
    pose_err = max([float(np.linalg.norm(got[f] - want[f][idx], axis=1).max()) for f in frames] or [0])
    extra = sorted(got["bones"].keys() - want["bones"].keys())
    ok = (not extra and got["bones"] == want["bones"] and got["used"] == want["used"]
          and rest_err < 1e-3 and weight_err < 5e-3 and pose_err < 5e-3 and len(set(idx)) == len(want["rest"]))
    ok_all &= ok
    print("EXPORT", "PASS" if ok else "FAIL", label, f"bones={len(got['bones'])} hierarchy_match={got['bones'] == want['bones']} "
          f"materials={len(got['used'])} rest_err={rest_err:.6f} weight_err={weight_err:.5f} pose_err={pose_err:.6f} height={np.ptp(got['rest'][:, 2]):.3f}")


jobs = [("Rigged.fbx", None), ("Rigged.glb", None)] + [(f"Anim_{c}.fbx", c) for c in clips]
for suffix, clip in jobs:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if suffix.endswith("fbx"):
        # The legacy Python importer auto-connects bones, which silently drops their translation keys.
        bpy.ops.wm.fbx_import(filepath=path(suffix))
    else:
        bpy.ops.import_scene.gltf(filepath=path(suffix))
    bpy.context.scene.render.fps = 30
    frames = []
    if clip:
        acts = list(bpy.data.actions)
        start = round(acts[0].curve_frame_range[0])
        length = round(acts[0].curve_frame_range[1]) - start
        assert len(acts) == 1 and length == clips[clip], (suffix, len(acts), length)
        frames = [0, clips[clip] // 3, clips[clip] // 2, clips[clip]]
        got = snapshot(find("ARMATURE"), find("MESH"), [f + start for f in frames])
        for f in frames:
            got.setdefault("shifted", {})[f] = got[f + start]
        got.update(got.pop("shifted"))
    else:
        got = snapshot(find("ARMATURE"), find("MESH"), [])
    compare(suffix, got, source[clip], frames)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.fps = 30  # glTF keys are in seconds, so the rate must be set before import.
bpy.ops.import_scene.gltf(filepath=path("AllAnimations.glb"))
assert set(clips) <= {a.name for a in bpy.data.actions}, [a.name for a in bpy.data.actions]
for clip, end in clips.items():
    activate(find("ARMATURE"), bpy.data.actions[clip])
    frames = [0, end // 3, end // 2, end]
    compare(f"AllAnimations.glb:{clip}", snapshot(find("ARMATURE"), find("MESH"), frames), source[clip], frames)

verts, tris = [], []
for line in open(path("VoxelSource.obj"), encoding="utf-8"):
    if line.startswith("v "):
        verts.append([float(x) for x in line.split()[1:4]])
    elif line.startswith("f "):
        tris.append([int(x.split("/")[0]) - 1 for x in line.split()[1:]])
v, t = np.array(verts), np.array(tris)
meta = json.load(open(path("VoxelMeta.json"), encoding="utf-8"))
want = source[None]["rest"][:, [0, 2, 1]] * [-1, 1, 1]
edges = {}
for a, b, c in t:
    for e in ((a, b), (b, c), (c, a)):
        edges[e] = edges.get(e, 0) + 1
closed = all(n == 1 and edges.get((b, a)) == 1 for (a, b), n in edges.items())
volume = float(np.einsum("ij,ij->i", v[t][:, 0], np.cross(v[t][:, 1], v[t][:, 2])).sum() / 6)
order_err = float(np.abs(v - want).max()) if v.shape == want.shape else 9
names = [b["name"] for b in meta["bones"]]
head = next(b for b in meta["bones"] if b["name"] == "Head")
dominant_ok = len(meta["vertex_dominant_bone"]) == len(v) and all(
    names[d] in w for d, w in zip(meta["vertex_dominant_bone"], source[None]["weights"]))
face_forward = v[(v[:, 1] > head["head"][1] + .3) & (abs(v[:, 0]) < .05)][:, 2].min() < -0.4
ok = closed and volume > 0 and order_err < 1e-4 and dominant_ok and face_forward
ok_all &= ok
print("EXPORT", "PASS" if ok else "FAIL", f"VoxelSource.obj closed_and_consistently_wound={closed} volume={volume:.4f} tris={len(t)} "
      f"vertex_order_err={order_err:.6f} meta_matches={dominant_ok} faces_minus_z={bool(face_forward)} height={np.ptp(v[:, 1]):.3f}")
print("RESULT", "ALL PASS" if ok_all else "FAILURES")
if not ok_all:
    raise SystemExit(1)
