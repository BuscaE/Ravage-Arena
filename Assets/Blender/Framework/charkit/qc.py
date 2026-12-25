"""Measured checks on the baked mesh, the skin, joint deformation and offline voxel occupancy.

The occupancy test only validates the source asset. It is not the game's voxelizer.
"""
import math
import bpy
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
from .posing import Pose, reset


def _self_intersections(verts, tris):
    tree = BVHTree.FromPolygons(verts, tris, epsilon=0.0)
    sets = [set(t) for t in tris]
    return sum(1 for a, b in tree.overlap(tree) if a < b and not sets[a] & sets[b])


def triangles(mesh):
    mesh.calc_loop_triangles()
    return [tuple(t.vertices) for t in mesh.loop_triangles]


def mesh_integrity(obj):
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    seen, components = set(), 0
    for v in bm.verts:
        if v.index in seen:
            continue
        components += 1
        stack = [v]
        while stack:
            w = stack.pop()
            if w.index not in seen:
                seen.add(w.index)
                stack += [e.other_vert(w) for e in w.link_edges]
    centre = [v.co.copy() for v in bm.verts]
    lookup = {(round(c.x, 4), round(c.y, 4), round(c.z, 4)) for c in centre}
    kd = KDTree(len(centre))
    for i, c in enumerate(centre):
        kd.insert(c, i)
    kd.balance()
    mirror_error = max(kd.find((-c.x, c.y, c.z))[2] for c in centre)
    edges = [e.calc_length() for e in bm.edges]
    result = {
        "vertices": len(bm.verts), "edges": len(bm.edges), "faces": len(bm.faces),
        "triangles": sum(len(f.verts) - 2 for f in bm.faces),
        "quads": sum(len(f.verts) == 4 for f in bm.faces), "ngons": sum(len(f.verts) > 4 for f in bm.faces),
        "non_manifold_edges": sum(not e.is_manifold for e in bm.edges),
        "boundary_edges": sum(e.is_boundary for e in bm.edges),
        "inconsistent_normal_edges": sum(not e.is_contiguous for e in bm.edges),
        "non_manifold_vertices": sum(not v.is_manifold for v in bm.verts),
        "loose_vertices": sum(not v.link_edges for v in bm.verts),
        "connected_components": components,
        "euler_characteristic": len(bm.verts) - len(bm.edges) + len(bm.faces),
        "signed_volume": round(bm.calc_volume(signed=True), 4),
        "zero_area_faces": sum(f.calc_area() < 1e-6 for f in bm.faces),
        "duplicate_vertices": len(centre) - len(lookup),
        "max_mirror_error": round(mirror_error, 7),
        "edge_length_min_max": [round(min(edges), 4), round(max(edges), 4)],
        "self_intersecting_triangle_pairs": _self_intersections(centre, triangles(mesh)),
    }
    bm.free()
    return result


def skin_check(obj, rig):
    names = [g.name for g in obj.vertex_groups]
    deform = {b.name for b in rig.data.bones if b.use_deform}
    counts, bad_sum, unweighted, stray = [], 0, 0, set()
    for v in obj.data.vertices:
        g = [(names[x.group], x.weight) for x in v.groups if x.weight > 0]
        counts.append(len(g))
        unweighted += not g
        bad_sum += bool(g) and abs(sum(w for _, w in g) - 1) > 1e-3
        stray |= {n for n, _ in g if n not in deform}
    return {"max_influences": max(counts), "unweighted_vertices": unweighted, "unnormalized_vertices": bad_sum,
            "weights_on_non_deform_bones": sorted(stray),
            "deform_bones_without_weights": sorted(deform - {n for n in names})}


def posed_vertices(obj):
    deps = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(deps)
    me = ev.to_mesh()
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get("co", co)
    ev.to_mesh_clear()
    return co.reshape(-1, 3)


def _volume(co, tris):
    t = co[np.array(tris)]
    return float(np.einsum("ij,ij->i", t[:, 0], np.cross(t[:, 1], t[:, 2])).sum() / 6)


def deformation(obj, rest, tris, edges, joint=None):
    """Compare the currently posed mesh with rest. `joint` = (rest position, posed position)."""
    co = posed_vertices(obj)
    r = np.linalg.norm(rest[edges[:, 0]] - rest[edges[:, 1]], axis=1)
    p = np.linalg.norm(co[edges[:, 0]] - co[edges[:, 1]], axis=1)
    out = {"volume_ratio": round(_volume(co, tris) / _volume(rest, tris), 3),
           "max_edge_stretch": round(float((p / r).max()), 2),
           "self_intersecting_triangle_pairs": _self_intersections([Vector(c) for c in co], tris),
           "lowest_point": round(float(co[:, 2].min()), 4)}
    if joint:
        d = np.linalg.norm(rest - np.array(joint[0]), axis=1)
        near = np.argsort(d)[:16]
        posed = np.linalg.norm(co[near] - np.array(joint[1]), axis=1)
        out["joint_section_ratio"] = round(float(posed.mean() / d[near].mean()), 3)
    return out


def joint_tests(obj, rig, bones, tests, on_pose=None):
    reset(rig)
    bpy.context.view_layer.update()
    rest = posed_vertices(obj)
    tris = triangles(obj.data)
    edges = np.array([e.vertices[:] for e in obj.data.edges])
    report = {}
    for label, angles, joint in tests:
        pose = Pose(bones)
        for name, a in angles.items():
            pose.rotate(name, *a)
        pose.apply(rig)
        bpy.context.view_layer.update()
        report[label] = deformation(obj, rest, tris, edges, (bones[joint]["head"], pose.world(joint)[1]))
        if on_pose:
            on_pose(label)
        reset(rig)
    bpy.context.view_layer.update()
    return report


# --- Offline voxel occupancy -------------------------------------------------------------------

def _parity(tree, origin, dims, size, axis):
    """Solid occupancy by crossing parity of one ray per grid column along `axis`."""
    occ = np.zeros(dims, dtype=bool)
    u, v = [a for a in range(3) if a != axis]
    direction = Vector([1.0 if a == axis else 0.0 for a in range(3)])
    centres = origin[axis] + (np.arange(dims[axis]) + 0.5) * size
    odd = 0
    for i in range(dims[u]):
        for j in range(dims[v]):
            p = Vector((0, 0, 0))
            p[u] = origin[u] + (i + 0.5) * size + 1.3e-6
            p[v] = origin[v] + (j + 0.5) * size + 0.7e-6
            p[axis] = origin[axis] - 1.0
            hits = []
            while True:
                loc, _, _, _ = tree.ray_cast(p, direction)
                if loc is None:
                    break
                hits.append(loc[axis])
                p[axis] = loc[axis] + 1e-5
            odd += len(hits) % 2
            for a, b in zip(hits[::2], hits[1::2]):
                sel = [0, 0, 0]
                sel[u], sel[v], sel[axis] = i, j, (centres >= a) & (centres < b)
                occ[tuple(sel)] = True
    return occ, odd


def _label(mask):
    """6-neighbour components via flood fill; returns component sizes, largest first."""
    todo, sizes = mask.copy(), []
    while todo.any():
        seed = tuple(np.argwhere(todo)[0])
        todo[seed] = False
        stack, n = [seed], 0
        while stack:
            c = stack.pop()
            n += 1
            for a in range(3):
                for s in (-1, 1):
                    q = list(c)
                    q[a] += s
                    if 0 <= q[a] < mask.shape[a] and todo[tuple(q)]:
                        todo[tuple(q)] = False
                        stack.append(tuple(q))
        sizes.append(n)
    return sorted(sizes, reverse=True)


def _silhouette_iou(tree, occ, origin, size, axis, lo, hi, step=0.02):
    u, v = [a for a in range(3) if a != axis]
    direction = Vector([1.0 if a == axis else 0.0 for a in range(3)])
    proj = occ.any(axis=axis)
    inter = union = 0
    for a in np.arange(lo[u] - size, hi[u] + size, step) + step / 2:
        for b in np.arange(max(0, lo[v]), hi[v] + size, step) + step / 2:
            p = Vector((0, 0, 0))
            p[u], p[v], p[axis] = a, b, lo[axis] - 1
            mesh_hit = tree.ray_cast(p, direction)[0] is not None
            i, j = int((a - origin[u]) // size), int((b - origin[v]) // size)
            vox = 0 <= i < proj.shape[0] and 0 <= j < proj.shape[1] and proj[i, j]
            inter += mesh_hit and vox
            union += mesh_hit or vox
    return inter / union


def voxelize(obj, size):
    """Cell (i,j,k) is centred at origin + (i+.5, j+.5, k+.5)*size; x=0 is a cell boundary, z=0 is the ground."""
    co = np.array([v.co[:] for v in obj.data.vertices])
    lo, hi = co.min(axis=0), co.max(axis=0)
    nx = math.ceil(max(-lo[0], hi[0]) / size)
    y0 = math.floor(lo[1] / size)
    dims = (2 * nx, math.ceil(hi[1] / size) - y0, math.ceil(hi[2] / size - 1e-6))
    origin = (-nx * size, y0 * size, 0.0)
    tree = BVHTree.FromPolygons([Vector(c) for c in co], triangles(obj.data), epsilon=0.0)
    grids = [_parity(tree, origin, dims, size, a) for a in range(3)]
    return grids[2][0], [g[0] for g in grids], sum(g[1] for g in grids), origin, tree, lo, hi


def vertex_weights(obj, bone_names):
    index = {n: i for i, n in enumerate(bone_names)}
    names = [g.name for g in obj.vertex_groups]
    w = np.zeros((len(obj.data.vertices), len(bone_names)))
    for v in obj.data.vertices:
        for g in v.groups:
            w[v.index, index[names[g.group]]] = g.weight
    return w


def cell_attributes(obj, tree, tris, cells, origin, size, bone_names):
    """Per-cell skin weights and material taken from the nearest surface point."""
    vw = vertex_weights(obj, bone_names)
    tri_mat = [obj.data.polygons[t.polygon_index].material_index for t in obj.data.loop_triangles]
    centres = np.array(origin) + (cells + 0.5) * size
    weights, mats = np.zeros((len(cells), len(bone_names))), np.zeros(len(cells), dtype=int)
    for i, c in enumerate(centres):
        _, _, face, _ = tree.find_nearest(Vector(c))
        weights[i] = vw[list(tris[face])].mean(axis=0)
        mats[i] = tri_mat[face]
    return centres, weights, mats


def voxel_report(obj, spec, bones, size):
    occ, grids, odd, origin, tree, lo, hi = voxelize(obj, size)
    tris = triangles(obj.data)
    cells = np.argwhere(occ)
    names = [n for n, b in bones.items() if b["deform"]]
    centres, weights, mats = cell_attributes(obj, tree, tris, cells, origin, size, names)
    dominant = weights.argmax(axis=1)
    padded = np.pad(occ, 1)
    exposed = np.zeros_like(occ)
    for a in range(3):
        for s in (-1, 1):
            exposed |= occ & ~np.roll(padded, s, axis=a)[1:-1, 1:-1, 1:-1]
    outside = _label(np.pad(~occ, 1, constant_values=True))
    region_of = {b: r for r, bs in spec["voxel"]["regions"].items() for b in bs}
    regions = {r: 0 for r in spec["voxel"]["regions"]}
    sections = {}
    for i, n in enumerate(names):
        sel = centres[dominant == i]
        if n in region_of:
            regions[region_of[n]] += len(sel)
        axis = np.array(bones[n]["tail"] - bones[n]["head"])
        length = np.linalg.norm(axis)
        sections[n] = round(float(len(sel) * size / length), 1)
    vol = _volume(np.array([v.co[:] for v in obj.data.vertices]), tris)
    return {
        "voxel_size": round(size, 6), "grid": list(occ.shape), "occupied": int(occ.sum()),
        "interior": int((occ & ~exposed).sum()), "exposed": int(exposed.sum()),
        "volume_error_pct": round(100 * (occ.sum() * size ** 3 / vol - 1), 2),
        "columns_with_odd_crossings": odd,
        "axis_disagreement_cells": int((np.any(grids, axis=0) & ~np.all(grids, axis=0)).sum()),
        "components_6_connected": len(_label(occ)), "enclosed_voids": len(outside) - 1,
        "silhouette_iou_front": round(_silhouette_iou(tree, occ, origin, size, 1, lo, hi), 3),
        "silhouette_iou_side": round(_silhouette_iou(tree, occ, origin, size, 0, lo, hi), 3),
        "mean_cross_section_cells": {k: sections[k] for k in sections if not k.startswith("Right")},
        "region_cells": regions,
    }, (occ, origin, cells, centres, weights, mats, names)


def pose_transfer(data, size, pose, bones):
    """How face-adjacent cells separate when cells follow one bone rigidly vs. blended skinning."""
    occ, _, cells, centres, weights, _, names = data
    index = -np.ones(occ.shape, dtype=int)
    index[tuple(cells.T)] = np.arange(len(cells))
    moved = np.zeros((len(names), len(cells), 3))
    for i, n in enumerate(names):
        g, p = pose.world(n)
        moved[i] = (centres - np.array(bones[n]["head"])) @ np.array(g).T + np.array(p)
    w = weights / weights.sum(axis=1, keepdims=True)
    blended = np.einsum("ij,jik->ik", w, moved)
    rigid = moved[weights.argmax(axis=1), np.arange(len(cells))]
    pairs = []
    for a in range(3):
        n = cells.copy()
        n[:, a] += 1
        ok = n[:, a] < occ.shape[a]
        j = np.full(len(cells), -1)
        j[ok] = index[tuple(n[ok].T)]
        pairs.append(np.stack([np.arange(len(cells))[j >= 0], j[j >= 0]], axis=1))
    pairs = np.concatenate(pairs)
    out = {}
    for label, pos in (("rigid_dominant_bone", rigid), ("linear_blend", blended)):
        d = np.linalg.norm(pos[pairs[:, 0]] - pos[pairs[:, 1]], axis=1) / size
        out[label] = {"pairs": len(pairs), "opened_over_1.5_cells_pct": round(100 * float((d > 1.5).mean()), 2),
                      "compressed_under_0.5_cells_pct": round(100 * float((d < 0.5).mean()), 2),
                      "max_separation_cells": round(float(d.max()), 2)}
    return out


def voxel_preview(data, size, obj, name, collection):
    """Mesh of the exposed cell faces, for review images only."""
    occ, origin, cells, _, _, mats, _ = data
    verts, faces, fm = [], [], []
    o = np.array(origin)
    for c, m in zip(cells, mats):
        for a in range(3):
            for s in (0, 1):
                n = c.copy()
                n[a] += 1 if s else -1
                if 0 <= n[a] < occ.shape[a] and occ[tuple(n)]:
                    continue
                u, v = (a + 1) % 3, (a + 2) % 3
                quad = []
                for du, dv in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    p = c.astype(float)
                    p[a] += s
                    p[u] += du
                    p[v] += dv
                    quad.append(o + p * size)
                faces.append([len(verts) + i for i in (range(4) if s else reversed(range(4)))])
                verts += quad
                fm.append(m)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    for mat in obj.data.materials:
        mesh.materials.append(mat)
    mesh.polygons.foreach_set("material_index", [int(m) for m in fm])
    ob = bpy.data.objects.new(name, mesh)
    collection.objects.link(ob)
    return ob
