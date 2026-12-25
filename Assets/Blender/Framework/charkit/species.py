"""Species definitions: load, validate, and resolve a species JSON into a rest skeleton.

Character space (Blender): +Z up, character faces -Y, character left is +X, 1 unit = 1 stud.
Nothing here knows how many limbs a species has; that is entirely in the JSON.
"""
import json
from mathutils import Matrix, Vector

PROPORTIONS = (
    "head_scale", "neck_thickness", "neck_length",
    "torso_length", "torso_width", "torso_depth", "shoulder_width", "hip_width",
    "arm_length", "leg_length", "limb_thickness", "hand_size", "foot_size",
)
FRONT = Vector((0.0, -1.0, 0.0))


class SpeciesError(ValueError):
    pass


def mirror_name(name):
    if name.startswith("Left"):
        return "Right" + name[4:]
    if name.startswith("Right"):
        return "Left" + name[5:]
    return name


def mirror_vec(v):
    return Vector((-v.x, v.y, v.z))


def load(path, overrides=None):
    with open(path, encoding="utf-8") as fh:
        spec = json.load(fh)
    spec["proportions"] = {**{k: 1.0 for k in PROPORTIONS}, **spec.get("proportions", {}), **(overrides or {})}
    validate(spec)
    return spec


def validate(spec):
    unknown = set(spec["proportions"]) - set(PROPORTIONS)
    if unknown:
        raise SpeciesError(f"unknown proportions: {sorted(unknown)}")
    if spec["overall_height"] <= 0 or min(spec["proportions"].values()) <= 0:
        raise SpeciesError("height and proportions must be positive")
    names = set()
    for b in spec["bones"]:
        if b["parent"] and b["parent"] not in names:
            raise SpeciesError(f"bone {b['name']}: parent {b['parent']} must be listed first")
        names.add(b["name"])
        if b.get("mirror"):
            names.add(mirror_name(b["name"]))
    segs = set()
    for s in spec["segments"]:
        parent = s["start"].get("parent")
        if parent and parent not in segs:
            raise SpeciesError(f"segment {s['id']}: parent segment {parent} must be listed first")
        segs.add(s["id"])
        for r in s["rings"]:
            if r["b"] not in names:
                raise SpeciesError(f"segment {s['id']}: unknown bone {r['b']}")
            if r.get("m", s["mat"]) not in spec["materials"]:
                raise SpeciesError(f"segment {s['id']}: unknown material")
    for region, bones in spec["voxel"]["regions"].items():
        missing = set(bones) - names
        if missing:
            raise SpeciesError(f"region {region}: unknown bones {sorted(missing)}")


def factor(spec, key):
    """Product of proportion multipliers: 'arm_length' or 'hand_size*limb_thickness'."""
    value = 1.0
    for part in (key or "").split("*"):
        if part:
            value *= spec["proportions"][part]
    return value


def resolve_skeleton(spec):
    """Rest joints in build space (first body bone at the origin; grounded later).

    Each bone keeps its offset and vector as data, so changing a proportion moves every
    dependent joint. The mesh rings and weights are placed from these joints.
    """
    bones = {}
    for b in spec["bones"]:
        parent = bones.get(b["parent"])
        base = Vector((0, 0, 0))
        if parent:
            base = parent["tail"] if b.get("at", "tail") == "tail" else parent["head"]
        keys = b.get("offset_scale", ["", "", ""])
        off = Vector([c * factor(spec, k) for c, k in zip(b.get("offset", [0, 0, 0]), keys)])
        vec = Vector(b["vector"]) * factor(spec, b.get("length_scale"))
        entry = {"name": b["name"], "parent": b["parent"], "deform": b.get("deform", True),
                 "head": base + off, "tail": base + off + vec, "side": 1}
        bones[b["name"]] = entry
        if b.get("mirror"):
            m = mirror_name(b["name"])
            bones[m] = {**entry, "name": m, "parent": mirror_name(b["parent"]), "side": -1,
                        "head": mirror_vec(entry["head"]), "tail": mirror_vec(entry["tail"])}
    return bones


def ground_and_scale(spec, bones, zmin, zmax):
    """Uniform transform that puts the soles on z=0 and the crown at overall_height."""
    s = spec["overall_height"] / (zmax - zmin)
    for b in bones.values():
        if b["parent"] is None:
            length = b["tail"].z - b["head"].z
            b["head"], b["tail"] = Vector((0, 0, 0)), Vector((0, 0, length * s))
        else:
            b["head"] = (b["head"] - Vector((0, 0, zmin))) * s
            b["tail"] = (b["tail"] - Vector((0, 0, zmin))) * s
    return s


def limb_axes(d, side=1):
    """(direction, front, outward) frame; pose angles are defined against these axes."""
    d = d.normalized()
    # Bones running mostly forward/back (feet, horizontal bodies) use world up as their front.
    ref = FRONT if abs(FRONT.dot(d)) < 0.75 else Vector((0, 0, 1))
    f = (ref - d * ref.dot(d)).normalized()
    o = f.cross(d)
    # Outward is lateral; for bones that already run sideways (clavicles, wings) it is up instead.
    if (o.x * side if abs(o.x) > 0.3 else o.z) < 0:
        o = -o
    return d, f, o


def scale_matrix(s):
    return Matrix.Scale(s, 4)
