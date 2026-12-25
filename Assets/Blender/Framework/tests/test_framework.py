"""Does one framework build other proportions and other anatomies? Nothing is saved to the project.

  blender --background --factory-startup --python-exit-code 1 --python tests/test_framework.py [-- preview.png]
"""
import copy
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
sys.path.insert(0, ROOT)
import bpy  # noqa: E402
from charkit import anim_biped, build, qc, render, species  # noqa: E402

BASE = os.path.join(ROOT, "Species", "base_humanoid.json")
TEMPLATE = os.path.join(ROOT, "Species", "species_template.json")
PREVIEW = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else None


def rename(obj, table):
    text = json.dumps(obj)
    for a, b in table:
        text = text.replace(a, b)
    return json.loads(text)


def with_proportions(height, **p):
    spec = species.load(BASE, p)
    spec["overall_height"] = height
    return spec


def humanoid_with_tail():
    spec = species.load(BASE)
    spec["bones"] += [{"name": "Tail1", "parent": "LowerTorso", "at": "head", "offset": [0, .3, .1], "vector": [0, .7, -.25]},
                      {"name": "Tail2", "parent": "Tail1", "vector": [0, .8, -.1]}]
    spec["segments"].append({
        "id": "Tail", "columns": 8, "symmetric": True, "mat": "MAT_Suit", "scale": ["", ""], "chain": ["Tail1", "Tail2"],
        "start": {"type": "port", "parent": "Trunk", "cols": [5, 7], "rows": [1, 3]},
        "rings": [{"b": "Tail1", "t": t, "r": [r] * 4} for t, r in ((.4, .17), (.85, .15))]
        + [{"b": "Tail2", "t": t, "r": [r] * 4} for t, r in ((.2, .14), (.9, .1))], "cap": {"w": 2, "dome": .03}})
    spec["voxel"]["regions"]["Tail"] = ["Tail1", "Tail2"]
    return spec


def humanoid_four_arms():
    spec = species.load(BASE)
    table = [("LeftUpperArm", "LeftSecondUpperArm"), ("LeftLowerArm", "LeftSecondLowerArm"), ("LeftHand", "LeftSecondHand"),
             ("LeftClavicle", "LeftSecondClavicle"), ("LeftGrip", "LeftSecondGrip"), ('"Arm"', '"SecondArm"'), ('"Thumb"', '"SecondThumb"')]
    names = ("LeftClavicle", "LeftUpperArm", "LeftLowerArm", "LeftHand", "LeftGrip")
    bones = rename([b for b in spec["bones"] if b["name"].startswith(names)], table)
    for b in bones:
        if b["name"] == "LeftSecondClavicle":
            b["parent"], b["offset"] = "Spine", [.1, 0, .32]
            b["vector"] = [.42, .02, 0]
        if b["name"] == "LeftSecondUpperArm":
            b["vector"] = [.62, .02, -.85]
    segs = rename([s for s in spec["segments"] if s["id"] in ("Arm", "Thumb")], table)
    # The second pair needs its own two free trunk rows below the first pair.
    trunk = next(s for s in spec["segments"] if s["id"] == "Trunk")
    segs[0]["start"]["rows"] = [3, 5]
    segs[0]["start"].pop("boundary_weights")
    segs[0]["rings"][0]["w"] = {"LeftSecondUpperArm": .8, "LeftSecondClavicle": .2}
    for r, k in zip(segs[0]["rings"], (.75, .8, .85, .95)):
        r["r"] = [v * k for v in r["r"]]
    assert len(trunk["rings"]) > 8
    spec["bones"] += bones
    spec["segments"] += segs
    for side in ("Left", "Right"):
        arm = [b.replace("Left", side).replace(side, side + "Second", 1) for b in spec["voxel"]["regions"]["LeftArm"]]
        spec["voxel"]["regions"][side + "SecondArm"] = arm
    return spec


def quadruped():
    spec = species.load(TEMPLATE)
    table = [("LeftFront", "LeftHind"), ("FrontLimb", "HindLimb")]
    bones = rename([b for b in spec["bones"] if b["name"].startswith("LeftFront")], table)
    bones[0]["offset"][1] = -0.40
    seg = rename([s for s in spec["segments"] if s["id"] == "FrontLimb"], table)[0]
    seg["start"]["rows"] = [1, 3]
    spec["bones"] += bones
    spec["segments"].append(seg)
    for s in ("Left", "Right"):
        spec["voxel"]["regions"][s + "HindLimb"] = [s + "HindUpper", s + "HindLower"]
    return spec


CASES = {
    "base": lambda: species.load(BASE),
    "giant_heavy": lambda: with_proportions(12, head_scale=.7, torso_width=1.35, torso_depth=1.35, shoulder_width=1.3, arm_length=1.15, limb_thickness=1.4, hand_size=1.35, foot_size=1.25, neck_thickness=1.4, hip_width=1.25),
    "small_bighead": lambda: with_proportions(3, head_scale=1.35, torso_length=.8, arm_length=.85, leg_length=.65, hand_size=1.1, foot_size=1.1),
    "tall_thin": lambda: with_proportions(8, head_scale=.85, torso_width=.8, shoulder_width=.85, limb_thickness=.75, arm_length=1.25, leg_length=1.2, neck_length=1.3, neck_thickness=.8, hip_width=.85),
    "tail": humanoid_with_tail,
    "four_arms": humanoid_four_arms,
    "template": lambda: species.load(TEMPLATE),
    "quadruped": quadruped,
}

failures, shots = [], []
for label, make in CASES.items():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    spec = copy.deepcopy(make())
    species.validate(spec)
    ctx = build.build(spec)
    m, s = qc.mesh_integrity(ctx["mesh"]), qc.skin_check(ctx["mesh"], ctx["rig"])
    h = spec["overall_height"]
    checks = {
        "closed": m["non_manifold_edges"] == m["boundary_edges"] == m["loose_vertices"] == 0 and m["connected_components"] == 1,
        "genus0": m["euler_characteristic"] == 2, "all_quads": m["quads"] == m["faces"], "outward": m["signed_volume"] > 0,
        "no_self_intersection": m["self_intersecting_triangle_pairs"] == 0, "under_20k_tris": m["triangles"] <= 20000,
        "height": abs(max(v.co.z for v in ctx["mesh"].data.vertices) - h) < 1e-3,
        "skin": s["max_influences"] <= 4 and not (s["unweighted_vertices"] or s["unnormalized_vertices"] or s["weights_on_non_deform_bones"]),
    }
    size = h / 40
    occ = qc.voxelize(ctx["mesh"], size)
    checks["voxel_single_solid"] = len(qc._label(occ[0])) == 1 and occ[2] == 0
    info = f"tris={m['triangles']} bones={len(ctx['bones'])} selfint={m['self_intersecting_triangle_pairs']} voxels@h/40={int(occ[0].sum())}"
    if spec["animation_set"] == "biped":
        clips = anim_biped.create(ctx["rig"], ctx["bones"])
        low = 0.0
        for clip in ("Walk", "Attack_Slash"):
            anim_biped.activate(ctx["rig"], clip)
            for f in range(0, bpy.context.scene.frame_end + 1, 3):
                bpy.context.scene.frame_set(f)
                low = min(low, float(qc.posed_vertices(ctx["mesh"])[:, 2].min()))
        reach = max(c["ik_overreach"] for c in clips.values())
        checks["clips_regenerate"] = reach < 0.01 * h and low > -0.01 * h
        info += f" ik_overreach={reach} sole_low={low:.3f}"
    bad = [k for k, ok in checks.items() if not ok]
    failures += [f"{label}: {b}" for b in bad]
    print("CASE", f"{label:14}", "PASS" if not bad else f"FAIL {bad}", info)
    if PREVIEW:
        render.setup(ctx["cols"], h)
        ctx["mesh"].hide_render = False
        shots.append(f"{PREVIEW}.{label}.png")
        render.shot(shots[-1], 38, (0, 0, h / 2), h * 1.5, 10, (480, 480))
if PREVIEW:
    render.sheet(shots, PREVIEW, 4)
print("RESULT", "ALL PASS" if not failures else failures)
if failures:
    raise SystemExit(1)
