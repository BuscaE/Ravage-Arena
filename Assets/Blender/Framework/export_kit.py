"""Voxelise a skinned character into a runtime kit module (docs/asset-contract.md).

  blender --background --factory-startup --python-exit-code 1 --python export_kit.py -- \
      --blend ../Characters/Raider/Source/Raider.blend [--out <Kits dir>] [--sizes 0.25 0.15] [--no-module]

Cells are not sampled from a deformed mesh: every cell centre of the I-pose grid is mapped back through each
bone's rigid I-pose transform into the clean rest mesh. Arms that would cross the torso after posing therefore
never produce holes, and limbs still run along the grid.

Source conventions, all optional, stored in the .blend:
  scene["kit_name"], scene["kit_budget"], scene["kit_flesh"] = [r, g, b] (a Neon paint)
  scene["kit_anatomy"]  a skeleton of charkit/anatomies.py other than the fighters'; such a kit is modelled at rest
  scene["kit_centred"]  pad the grid in depth until its middle is the point between the hips
  scene["kit_spread_arm"], scene["kit_spread_leg"]   studs the limbs are moved outwards in the I-pose
  object["kit_layer"]   higher shells win where shells overlap (bone and paint)
  object["kit_ipose"]   the part is already modelled in the I-pose (armour added to a posed body)
  object["kit_paint"]   closed shell that only recolours cells (I-pose space); object["kit_bone"] limits it
  scene["kit_hide"]     space separated bones whose skinned cells are dropped, to be replaced by parts
  material["srgb"] = [r, g, b], material["roblox"] = Enum.Material name
  material["toughness"] = 1 to 255, material["plate"] = name of the armour plate   (contract: "Toughness", "Plate")
"""
import argparse
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
KITS = os.path.join(REPO, "src", "ReplicatedStorage", "VoxelCore", "Kits")

sys.path.insert(0, HERE)
from charkit.anatomies import ANATOMIES, other_side  # noqa: E402

ANATOMY, NAMES, INDEX = None, [], {}


def use(anatomy=""):
    """Selects the skeleton that everything here works with; "" is the fighters' biped."""
    global ANATOMY, NAMES, INDEX
    ANATOMY = ANATOMIES[anatomy]
    NAMES, INDEX = ANATOMY.names, ANATOMY.index
    return ANATOMY


use()
CHILD = {p: c for c, p in ANATOMY.bones if p and ("arm" in p.lower() or "Thigh" in p or "Shin" in p)}

FRAMEWORK = {"LowerTorso": "Pelvis", "Spine": "Torso", "UpperTorso": "Torso", "LeftClavicle": "Torso",
             "RightClavicle": "Torso", "Neck": "Neck", "Head": "Head"}
for _side in ("Left", "Right"):
    for _old, _new in (("UpperArm", "UpperArm"), ("LowerArm", "Forearm"), ("Hand", "Hand"), ("HandFingers1", "Hand"),
                       ("HandFingers2", "Hand"), ("HandThumb1", "Hand"), ("UpperLeg", "Thigh"), ("LowerLeg", "Shin"),
                       ("Foot", "Foot"), ("ToeBase", "Foot")):
        FRAMEWORK[_side + _old] = _side + _new


class KitError(RuntimeError):
    pass


def runtime_bone(name):
    if name in INDEX:
        return name
    if name in FRAMEWORK:
        return FRAMEWORK[name]
    raise KitError(f"vertex group or bone '{name}' has no runtime bone")


def group(bone):
    return ANATOMY.groups[bone]


def linear_to_srgb(c):
    return round(255 * (12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055))


def paint_of(material):
    if material is None:
        raise KitError("face without a material")
    if "srgb" in material:
        rgb = tuple(int(v) for v in material["srgb"])
    else:
        bsdf = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        rgb = tuple(linear_to_srgb(v) for v in bsdf.inputs["Base Color"].default_value[:3])
    paint = (*rgb, str(material.get("roblox", "SmoothPlastic")))
    # Entries of ordinary paint stay four fields long, so nothing changes for a kit without armour.
    toughness, plate = material.get("toughness"), str(material.get("plate", ""))
    if toughness is None and not plate:
        return paint
    toughness = 100 if toughness is None else int(toughness)
    if not 1 <= toughness <= 255:
        raise KitError(f"{material.name}: toughness {toughness} is not between 1 and 255")
    if plate and not plate.isalnum():
        raise KitError(f"{material.name}: plate '{plate}' is not a plain name")
    return (*paint, toughness, plate) if plate else (*paint, toughness)


# --- Source ------------------------------------------------------------------------------------

class Shell:
    """One closed connected piece of a source mesh."""

    def __init__(self, obj, verts, tris, paints, weights, order):
        self.name = obj.name
        self.tree = BVHTree.FromPolygons(verts, tris, epsilon=0.0)
        self.verts = np.array([v[:] for v in verts])
        self.tris = tris
        self.paints = paints
        self.weights = None if weights is None else np.array([weights[list(t)].mean(axis=0) for t in tris])
        self.dominant = None if weights is None else self.weights.argmax(axis=1)
        self.layer = (int(obj.get("kit_layer", 0)), order)
        self.posed = bool(obj.get("kit_ipose"))
        self.lo, self.hi = self.verts.min(axis=0), self.verts.max(axis=0)

    def contains(self, p):
        if any(p[i] < self.lo[i] or p[i] > self.hi[i] for i in range(3)):
            return False
        origin, hits = Vector((p[0] + 1.3e-6, p[1] + 0.7e-6, p[2])), 0
        while True:
            loc = self.tree.ray_cast(origin, Vector((0, 0, 1)))[0]
            if loc is None:
                return hits % 2 == 1
            hits += 1
            origin.z = loc.z + 1e-5


def shells_of(obj, order, skinned):
    mesh = obj.data
    mesh.calc_loop_triangles()
    matrix = obj.matrix_world
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.transform(matrix)
    bm.verts.ensure_lookup_table()
    if any(len(e.link_faces) != 2 for e in bm.edges):
        raise KitError(f"{obj.name}: mesh is not closed and manifold")
    weights = None
    if skinned:
        names = [g.name for g in obj.vertex_groups]
        weights = np.zeros((len(mesh.vertices), len(NAMES)))
        for v in mesh.vertices:
            for g in v.groups:
                if g.weight > 0:
                    weights[v.index, INDEX[runtime_bone(names[g.group])]] += g.weight
        if (weights.sum(axis=1) <= 0).any():
            raise KitError(f"{obj.name}: unweighted vertices")
    part = [-1] * len(mesh.vertices)
    count = 0
    for v in bm.verts:
        if part[v.index] >= 0:
            continue
        stack = [v]
        while stack:
            w = stack.pop()
            if part[w.index] < 0:
                part[w.index] = count
                stack += [e.other_vert(w) for e in w.link_edges]
        count += 1
    out = []
    for c in range(count):
        ids = [i for i in range(len(mesh.vertices)) if part[i] == c]
        local = {v: i for i, v in enumerate(ids)}
        verts = [bm.verts[i].co.copy() for i in ids]
        tris, paints = [], []
        for t in mesh.loop_triangles:
            if part[t.vertices[0]] == c:
                tris.append(tuple(local[v] for v in t.vertices))
                slot = mesh.polygons[t.polygon_index].material_index
                paints.append(paint_of(mesh.materials[slot] if slot < len(mesh.materials) else None))
        volume = sum(verts[a].dot(verts[b].cross(verts[d])) for a, b, d in tris) / 6
        if volume <= 0:
            raise KitError(f"{obj.name}: a shell has inward normals")
        out.append(Shell(obj, verts, tris, paints, None if weights is None else weights[ids], order * 1000 + c))
    bm.free()
    return out


def load_source():
    scene = bpy.context.scene
    rigs = [o for o in scene.objects if o.type == "ARMATURE"]
    if len(rigs) != 1:
        raise KitError("the source needs exactly one armature")
    rig = rigs[0]
    solids, decals = [], []
    meshes = sorted((o for o in scene.objects if o.type == "MESH"), key=lambda o: o.name)
    for order, obj in enumerate(meshes):
        if obj.get("kit_paint"):
            decals += [(s, obj.get("kit_bone", "")) for s in shells_of(obj, order, False)]
        elif any(m.type == "ARMATURE" for m in obj.modifiers):
            solids += shells_of(obj, order, True)
    if not solids:
        raise KitError("no skinned mesh in the source")
    heads, tails = {}, {}
    for bone in rig.data.bones:
        try:
            name = runtime_bone(bone.name)
        except KitError:
            continue
        # Several source bones map to one runtime bone; the one with the matching role gives the joint.
        if bone.name in (name, {"Pelvis": "LowerTorso", "Torso": "Spine"}.get(name, name)) or bone.name in (
                name.replace("Forearm", "LowerArm").replace("Thigh", "UpperLeg").replace("Shin", "LowerLeg"),):
            heads[name] = rig.matrix_world @ bone.head_local
            tails[name] = rig.matrix_world @ bone.tail_local
    missing = [n for n in NAMES if n not in heads]
    if missing:
        raise KitError(f"armature lacks bones for {missing}")
    return solids, decals, heads, tails


def i_pose(heads, tails, spread_arm, spread_leg):
    """Rigid transform per bone: rotation about its joint, and where that joint ends up."""
    if ANATOMY is not ANATOMIES[""]:  # monsters are modelled in the pose they rest in
        return {n: Matrix.Identity(3) for n in NAMES}, {n: heads[n].copy() for n in NAMES}
    down = Vector((0, 0, -1))
    rot, pos = {}, {}
    for name, parent in ANATOMY.bones:
        if name in CHILD:
            direction = heads[CHILD[name]] - heads[name]
        elif "Hand" in name:
            direction = tails[name] - heads[name]
        else:
            direction = None
        rot[name] = direction.rotation_difference(down).to_matrix() if direction else Matrix.Identity(3)
        if parent is None:
            pos[name] = heads[name].copy()
            continue
        pos[name] = pos[parent] + rot[parent] @ (heads[name] - heads[parent])
        side = 1 if name.startswith("Left") else -1
        if name.endswith("UpperArm"):
            pos[name] += Vector((side * spread_arm, 0, 0))
        elif name.endswith("Thigh"):
            pos[name] += Vector((side * spread_leg, 0, 0))
    return rot, pos


# --- Voxels ------------------------------------------------------------------------------------

def voxelize(solids, decals, heads, rot, pos, size, hidden=()):
    """{(x, y, z): [bone index, paint]} in Blender axes; x is counted from the centre column, z from the ground."""
    boxes = []
    for shell in solids:
        for b in sorted(set(shell.dominant)):
            name = NAMES[b]
            if name in hidden and not shell.posed:
                continue
            ids = sorted({v for t, d in zip(shell.tris, shell.dominant) if d == b for v in t})
            posed = shell.verts[ids]
            if not shell.posed:
                posed = (posed - np.array(heads[name])) @ np.array(rot[name]).T + np.array(pos[name])
            boxes.append((shell, int(b), posed.min(axis=0), posed.max(axis=0)))
    ground = min(lo[2] for _, _, lo, _ in boxes)
    best = {}
    for shell, b, lo, hi in boxes:
        name = NAMES[b]
        inverse, h, p = rot[name].transposed(), heads[name], pos[name]
        rank = (shell.layer[0], 0 if group(name) == "core" else 1, shell.layer[1])
        xs = range(math.floor(lo[0] / size) - 1, math.ceil(hi[0] / size) + 2)
        ys = range(math.floor(lo[1] / size) - 1, math.ceil(hi[1] / size) + 1)
        zs = range(max(0, math.floor((lo[2] - ground) / size) - 1), math.ceil((hi[2] - ground) / size) + 1)
        for x in xs:
            for y in ys:
                for z in zs:
                    key = (x, y, z)
                    if key in best and best[key][0] >= rank:
                        continue
                    c = Vector((x * size, (y + 0.5) * size, ground + (z + 0.5) * size))
                    rest = c if shell.posed else h + inverse @ (c - p)
                    if not shell.contains(rest):
                        continue
                    face = shell.tree.find_nearest(rest)[2]
                    if shell.dominant[face] != b:
                        continue
                    best[key] = (rank, b, shell.paints[face])
    cells = {k: [v[1], v[2]] for k, v in best.items()}
    for key, cell in cells.items():
        x, y, z = key
        c = Vector((x * size, (y + 0.5) * size, ground + (z + 0.5) * size))
        for shell, bone in decals:
            if (not bone or NAMES[cell[0]] == bone) and shell.contains(c):
                cell[1] = shell.paints[shell.tree.find_nearest(c)[2]]
    return cells, ground


def neighbours(k):
    x, y, z = k
    return ((x + 1, y, z), (x - 1, y, z), (x, y + 1, z), (x, y - 1, z), (x, y, z + 1), (x, y, z - 1))


def enforce_gaps(cells, pos, ground, size):
    """Remove the cells that would join two limbs (or a limb and the trunk) anywhere but at the joint."""
    def height(z):
        return ground + (z + 0.5) * size

    # a limb may touch the trunk down to two and a quarter cells below its joint
    reach = 2.25 * ANATOMY.cell
    lowest = {g: min(pos[limb[0]].z, pos[other_side(limb[0])].z) - reach for g, limb in ANATOMY.limbs.items()}
    carved = {}
    order = sorted(cells, key=lambda k: (k[2], abs(k[0]), k[1], k[0]))
    for key in order:
        for other in neighbours(key):
            if key not in cells or other not in cells:
                continue
            a, b = NAMES[cells[key][0]], NAMES[cells[other][0]]
            ga, gb = group(a), group(b)
            if ga == gb:
                continue
            drop = None
            if "core" in (ga, gb):
                core, limb = (key, other) if ga == "core" else (other, key)
                bone, g = NAMES[cells[limb][0]], group(NAMES[cells[limb][0]])
                low = min(height(key[2]), height(other[2]))
                if g == "head":
                    ok = bone == "Neck"
                elif g == "tail":
                    ok = bone == ANATOMY.limbs[g][0]
                else:
                    ok = low >= lowest[g]
                if not ok:
                    drop = [core]
                pair = f"trunk-{g}"
            else:
                pair = "-".join(sorted((ga, gb)))
                legs = [k for k, g in ((key, ga), (other, gb)) if g.endswith("leg")]
                drop = legs if legs else [key, other]
            if drop:
                for k in drop:
                    if k in cells:
                        del cells[k]
                        carved[pair] = carved.get(pair, 0) + 1
    return carved


def components(cells):
    todo, out = set(cells), []
    while todo:
        seed = todo.pop()
        stack, part = [seed], [seed]
        while stack:
            for n in neighbours(stack.pop()):
                if n in todo:
                    todo.remove(n)
                    stack.append(n)
                    part.append(n)
        out.append(part)
    return sorted(out, key=len, reverse=True)


def contacts(cells, inner, outer):
    return sum(1 for k, v in cells.items() if NAMES[v[0]] in inner
               for n in neighbours(k) if n in cells and NAMES[cells[n][0]] in outer)


def plate_of(paint):
    return paint[5] if len(paint) > 5 else None


def check_plates(cells):
    """A plate falls off as one piece, and nothing but the plate falls: it is one patch on one bone, and the body
    underneath is whole without it. Joints are measured without plates, which hold nothing on. Only a shin plate may reach
    down over the instep, whose cells go with the foot: a bare ankle would lose the leg to one blow."""
    broken, plates = [], {}
    for key, (bone, paint) in cells.items():
        if plate_of(paint):
            name = plate_of(paint)
            instep = name.endswith("Shin") and NAMES[bone] == name[:-4] + "Foot"
            plates.setdefault(name, {})[key] = name if instep else NAMES[bone]
    for name, mine in sorted(plates.items()):
        if len(components(mine)) > 1:
            broken.append(f"plate {name} is {[len(p) for p in components(mine)]} separate patches, at "
                          + ", ".join(str(p[0]) for p in components(mine)[1:6]))
        if len(set(mine.values())) > 1:
            broken.append(f"plate {name} spans the bones {sorted(set(mine.values()))}")
        rest = components({k: v for k, v in cells.items() if k not in mine})
        if len(rest) > 1:
            broken.append(f"without plate {name} the body falls apart: " + ", ".join(
                f"{len(p)} cells ({NAMES[cells[p[0]][0]]} at {p[0]})" for p in rest[1:5]))
    flesh = {k: v for k, v in cells.items() if not plate_of(v[1])}
    for joint, n in cross_sections(flesh).items():
        if n < needed(joint):
            broken.append(f"{joint} has {n} faces of flesh under the plates (need {needed(joint)})")
    return broken, {name: len(mine) for name, mine in sorted(plates.items())}


def cross_sections(cells):
    core = {n for n in NAMES if group(n) == "core"}
    label = {"larm": "LeftShoulder", "lleg": "LeftHip", "rarm": "RightShoulder", "rleg": "RightHip", "head": "Neck"}
    out = {label.get(g, g): contacts(cells, set(bones), core) for g, bones in sorted(ANATOMY.limbs.items(), key=lambda i: (
        list(label).index(i[0]) if i[0] in label else 9))}
    out["HeadOnNeck"] = contacts(cells, {"Head"}, {"Neck"})
    return out


def needed(joint):
    return ANATOMY.neck if joint in ("Neck", "HeadOnNeck") else ANATOMY.faces


def check(cells, pos, ground, size):
    carved = enforce_gaps(cells, pos, ground, size)
    parts = components(cells)
    specks = sum(len(p) for p in parts[1:])
    broken = []
    if specks > max(4, len(cells) // 200):
        broken.append("body is not one 6-connected piece: " + ", ".join(
            f"{len(p)} cells ({NAMES[cells[p[0]][0]]} at {p[0]})" for p in parts[1:6]))
    else:
        for part in parts[1:]:
            for k in part:
                del cells[k]
    sections = cross_sections(cells)
    for joint, n in sections.items():
        if n < needed(joint):
            broken.append(f"{joint} cross-section is {n} faces (need {needed(joint)})")
    counts = [0] * len(NAMES)
    for bone, _ in cells.values():
        counts[bone] += 1
    empty = [NAMES[i] for i, n in enumerate(counts) if n == 0]
    if empty:
        broken.append(f"bones without cells: {empty}")
    exposed = sum(any(n not in cells for n in neighbours(k)) for k in cells)
    return {"voxel": size, "occupied": len(cells), "exposed": exposed, "carved_for_gaps": carved,
            "specks_removed": specks if not broken else 0, "components": len(components(cells)),
            "cross_sections": sections, "cells_per_bone": dict(zip(NAMES, counts)), "broken": broken}


# --- Module ------------------------------------------------------------------------------------

def plug_joints(cells, pos, ground, size):
    """Give the inner cells just below a hinge or ball joint to the upper bone.

    Cells follow one bone rigidly, so a bent joint opens a wedge on its outer side. This core stays with the upper
    bone and fills it from inside; at rest nothing changes, and no surface cell moves. Only cells right below the upper
    bone's count, and none of a plate: it stays on its own bone.
    """
    moved = {}
    for child in ANATOMY.hinges:
        parent = ANATOMY.parent[child]
        top = math.floor((pos[child].z - ground) / size + 0.5)
        mine = {k for k, v in cells.items() if NAMES[v[0]] == child and not plate_of(v[1])}
        # A hip core may only go as deep as a limb may touch the trunk (enforce_gaps).
        for z in (top - 1,) if "Thigh" in child else (top - 1, top - 2):
            core = []
            for x, y, _ in (k for k in mine if k[2] == z):
                above = cells.get((x, y, z + 1))
                if above and NAMES[above[0]] == parent and all(
                        (x + dx, y + dy, z) in mine for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    core.append((x, y, z))
            for k in core:
                cells[k][0] = INDEX[parent]
            moved[child] = moved.get(child, 0) + len(core)
    return moved


def assemble(cells, pos, ground, size, flesh, centred=False):
    """Blender cells to the contract's Roblox grid: roblox = (-x, z, y). The game turns a body about the middle of its
    grid, so a long tail or beak must not move that middle: `centred` pads the shorter side with empty cells."""
    half = max(abs(k[0]) for k in cells)
    y0, y1 = min(k[1] for k in cells), max(k[1] for k in cells) + 1
    if centred:
        # in half cells; an animal stands with its middle between its feet
        feet = [ANATOMY.middle] if ANATOMY.middle else [n for n in NAMES if n.endswith("Paw")]
        middle = round(2 * sum(pos[n].y for n in feet) / len(feet) / size)
        reach = max(middle - 2 * y0, 2 * y1 - middle)
        y0, y1 = (middle - reach) // 2, (middle + reach + 1) // 2
    dims = (2 * half + 1, max(k[2] for k in cells) + 1, y1 - y0)
    palette = []

    def entry(paint):
        if paint not in palette:
            palette.append(paint)
        return palette.index(paint) + 1

    usage = {}
    for _, paint in cells.values():
        usage[paint] = usage.get(paint, 0) + 1
    for paint in sorted(usage, key=lambda p: (-usage[p], p)):
        entry(paint)
    flesh_index = entry(flesh)
    grid = {(half - k[0], k[2], k[1] - y0): (v[0] + 1, entry(v[1])) for k, v in cells.items()}

    def point(p):
        return (round(half + 0.5 - p[0] / size, 2), round((p[2] - ground) / size, 2), round(p[1] / size - y0, 2))

    bones = [(n, parent or "", point(pos[n])) for n, parent in ANATOMY.bones]
    grips = {}
    for hand in ANATOMY.fists:
        mine = [k for k, v in grid.items() if NAMES[v[0] - 1] == hand]
        # The fist is the lower part of the hand bone; bracers above it must not pull the grip up.
        floor = min(k[1] for k in mine)
        fist = [k for k in mine if k[1] < floor + max(2, round(0.7 / size))]
        grips[hand] = tuple(round(sum(k[i] for k in fist) / len(fist) + 0.5, 2) for i in range(3))
    for paw in ANATOMY.paws:  # the claws: the front edge of the sole
        mine = [k for k, v in grid.items() if NAMES[v[0] - 1] == paw]
        grips[paw] = (round(sum(k[0] for k in mine) / len(mine) + 0.5, 2), 0.5, min(k[2] for k in mine))
    for jaw in ANATOMY.jaws:  # between the front teeth; fangs at the sides must not lift it
        mine = [k for k, v in grid.items() if NAMES[v[0] - 1] == jaw and k[0] == half]
        grips[jaw] = (round(sum(k[0] for k in mine) / len(mine) + 0.5, 2), max(k[1] for k in mine) + 1, min(k[2] for k in mine) + 0.5)
    runs = []
    previous, count = None, 0
    for z in range(dims[2]):
        for y in range(dims[1]):
            for x in range(dims[0]):
                value = grid.get((x, y, z), (0, 0))
                if value == previous:
                    count += 1
                    continue
                if previous:
                    runs.append(f"{count} {previous[0]} {previous[1]}")
                previous, count = value, 1
    runs.append(f"{count} {previous[0]} {previous[1]}")
    return {"size": dims, "bones": bones, "grips": grips, "palette": palette, "flesh": flesh_index,
            "cells": " ".join(runs), "grid": grid}


def count_parts(grid):
    """Boxes the game covers the undamaged body with: the merging of VoxelView.cover (x, then y, then z)."""
    todo, count = dict(grid), 0
    for x, y, z in sorted(grid, key=lambda k: (k[2], k[1], k[0])):
        look = todo.get((x, y, z))
        if look is None:
            continue
        sx = sy = sz = 1
        while todo.get((x + sx, y, z)) == look:
            sx += 1
        while all(todo.get((x + i, y + sy, z)) == look for i in range(sx)):
            sy += 1
        while all(todo.get((x + i, y + j, z + sz)) == look for i in range(sx) for j in range(sy)):
            sz += 1
        for i in range(sx):
            for j in range(sy):
                for k in range(sz):
                    todo[(x + i, y + j, z + k)] = None
        count += 1
    return count


def field(v):
    return f'"{v}"' if isinstance(v, str) else str(v)


def number(v):
    return str(int(v)) if v == int(v) else str(v)


def triple(v):
    return ", ".join(number(c) for c in v)


def write_module(path, name, size, data, anatomy=""):
    lines = ["-- Generated by Assets/Blender/Framework/export_kit.py. Do not edit by hand.", "return {",
             f'\tname = "{name}", ' + (f'anatomy = "{anatomy}", ' if anatomy else "") + f"voxel = {size},", f"\tsize = {{ {triple(data['size'])} }},", "\tbones = {"]
    lines += [f'\t\t{{ "{n}", "{p}", {triple(c)} }},' for n, p, c in data["bones"]]
    lines += ["\t},", "\tgrips = {"]
    lines += [f"\t\t{hand} = {{ {triple(c)} }}," for hand, c in data["grips"].items()]
    lines += ["\t},", "\tpalette = {"]
    lines += [f"\t\t{{ {', '.join(field(v) for v in paint)} }}," for paint in data["palette"]]
    lines += ["\t},", f"\tflesh = {data['flesh']},", f'\tcells = "{data["cells"]}",', "}", ""]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(lines))


def export(out=KITS, sizes=None, module=True, report_path=None, size=None, cores=True):
    """Export the currently open .blend."""
    scene = bpy.context.scene
    anatomy = str(scene.get("kit_anatomy", ""))
    size = size or use(anatomy).cell
    if sizes is None:  # a fighter's rules have to hold on coarser and finer grids as well
        sizes = () if anatomy else (0.25, 0.15)
    name, budget = scene["kit_name"], int(scene.get("kit_budget", 1600))
    flesh = (*[int(v) for v in scene.get("kit_flesh", [255, 92, 36])], "Neon")
    solids, decals, heads, tails = load_source()
    rot, pos = i_pose(heads, tails, scene.get("kit_spread_arm", 0.0), scene.get("kit_spread_leg", 0.0))

    hidden = tuple(str(scene.get("kit_hide", "")).split())

    def build(cell):
        cells, ground = voxelize(solids, decals, heads, rot, pos, cell, hidden)
        result = check(cells, pos, ground, cell)
        result["joint_cores"] = plug_joints(cells, pos, ground, cell) if cores else {}
        broken, result["plates"] = check_plates(cells)
        result["broken"] += broken
        late = enforce_gaps(dict(cells), pos, ground, cell)
        if late:
            result["broken"].append(f"joint cores join limbs where they may not: {late}")
        result["cross_sections"] = cross_sections(cells)
        counts = [0] * len(NAMES)
        for bone, _ in cells.values():
            counts[bone] += 1
        result["cells_per_bone"] = dict(zip(NAMES, counts))
        return cells, ground, result

    cells, ground, result = build(size)
    if result["occupied"] > budget:
        result["broken"].append(f"{result['occupied']} cells exceed the budget of {budget}")
    report = {"name": name, "budget": budget, "result": result, "other_sizes": []}
    data = assemble(cells, pos, ground, size, flesh, bool(scene.get("kit_centred")))
    result["grid"] = list(data["size"])
    result["palette"] = len(data["palette"])
    result["parts"] = count_parts(data["grid"])
    result["height_studs"] = round(data["size"][1] * size, 2)
    if len(data["palette"]) > 100:
        result["broken"].append("palette has more than 100 entries")
    for other in sizes:
        report["other_sizes"].append(build(other)[2])
    if report_path:
        os.makedirs(os.path.dirname(report_path), exist_ok=True)
        with open(report_path, "w", encoding="utf-8") as fh:
            json.dump(report, fh, indent=1)
    summary = {k: result[k] for k in ("voxel", "occupied", "exposed", "grid", "palette", "parts", "height_studs", "carved_for_gaps",
                                      "specks_removed", "cross_sections", "plates", "broken")}
    print("KIT", name, json.dumps(summary))
    for o in report["other_sizes"]:
        print("KIT_SIZE", o["voxel"], o["occupied"], o["carved_for_gaps"], o["broken"] or "rules hold")
    if result["broken"]:
        raise KitError("; ".join(result["broken"]))
    if module:
        write_module(os.path.join(out, f"{name}.luau"), name, size, data, anatomy)
        print("KIT_OK", os.path.join(out, f"{name}.luau"))
    return report, data


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--blend", required=True)
    ap.add_argument("--out", default=KITS)
    ap.add_argument("--sizes", type=float, nargs="*", default=[0.25, 0.15])
    ap.add_argument("--no-module", action="store_true")
    ap.add_argument("--no-joint-cores", action="store_true", help="for comparing posed joints")
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    blend = os.path.abspath(args.blend)
    bpy.ops.wm.open_mainfile(filepath=blend)
    report = os.path.join(os.path.dirname(os.path.dirname(blend)), "Documentation", "Kit_Report.json")
    if args.no_joint_cores:
        report = None
    export(os.path.abspath(args.out), tuple(args.sizes), not args.no_module, report, cores=not args.no_joint_cores)


if __name__ == "__main__":
    sys.dont_write_bytecode = True
    main()
