"""All-quad cage construction from a species definition.

A body is a tree of tube segments (rings x columns). Segments join through three
operations, which is what lets the same code describe other anatomies:
  port  - replace a rectangular patch of a parent tube with a new tube (arm, tail, thumb, toe box)
  split - divide a parent's open end into a mirrored pair (legs)
  cap   - close a tube end with a quad grid (either end)
Every join shares vertices, so the result is one closed surface with no internal faces.
"""
import math
from mathutils import Vector
from .species import factor, limb_axes, mirror_name, mirror_vec, SpeciesError


class Cage:
    def __init__(self):
        self.verts, self.weights, self.faces, self.mats = [], [], [], []
        self.grids = {}

    def vert(self, co, weights):
        if abs(co.x) < 1e-7:
            co.x = 0.0
        self.verts.append(co)
        self.weights.append(weights)
        return len(self.verts) - 1

    def face(self, idx, mat):
        self.faces.append(tuple(idx))
        self.mats.append(mat)

    def compact(self):
        used = sorted({i for f in self.faces for i in f})
        remap = {old: new for new, old in enumerate(used)}
        self.verts = [self.verts[i] for i in used]
        self.weights = [self.weights[i] for i in used]
        self.faces = [tuple(remap[i] for i in f) for f in self.faces]


def _mirror_weights(w, side):
    return w if side > 0 else {mirror_name(k): v for k, v in w.items()}


def _auto_weights(chain, bone, t, blend=0.22):
    i = chain.index(bone)
    w = {bone: 1.0}
    if t < blend and i > 0:
        share = 0.5 * (1 - max(t, 0) / blend)
        w = {bone: 1 - share, chain[i - 1]: share}
    elif t > 1 - blend and i + 1 < len(chain):
        share = 0.5 * (1 - (1 - min(t, 1)) / blend)
        w = {bone: 1 - share, chain[i + 1]: share}
    return w


def _ring_points(spec, seg, ring, bones):
    n = seg["columns"]
    bone = bones[ring["b"]]
    ks, kd = (factor(spec, k) for k in ring.get("scale", seg["scale"]))
    direction = Vector(ring["dir"]) if "dir" in ring else bone["tail"] - bone["head"]
    d, f, o = limb_axes(direction)
    if "at" in ring:
        x, y, z = ring["at"]
        centre = bone["head"] + Vector((x * ks, y * kd, z * kd))
    else:
        centre = bone["head"].lerp(bone["tail"], ring["t"])
    oo, of = ring.get("off", [0, 0])
    centre = centre + o * oo * ks + f * of * kd
    r_out, r_in, r_front, r_back = ring["r"]
    sq = ring.get("sq", seg.get("sq", 2.3))
    # Catmull-Clark pulls an n-gon ring inward by this factor; pre-compensate so radii are final sizes.
    comp = 1.0 / (0.75 + 0.25 * math.cos(2 * math.pi / n))
    points = []
    for i in range(n):
        a = 2 * math.pi * (i + ring.get("phase", 0)) / n
        c, s = math.cos(a), math.sin(a)
        c, s = (0.0 if abs(c) < 1e-9 else c), (0.0 if abs(s) < 1e-9 else s)
        k = comp * (abs(c) ** sq + abs(s) ** sq) ** (-1 / sq)
        bo, bf, bd = ring.get("bump", {}).get(str(min(i, n - i) if seg.get("symmetric") else i), (0, 0, 0))
        po = s * k * (r_out if s > 0 else r_in) * ks + (bo if s >= 0 else -bo) * ks
        pf = c * k * (r_front if c > 0 else r_back) * kd + bf * kd
        points.append(centre + o * po + f * pf + d * ((bd - ring.get("tilt", 0) * c - ring.get("lean", 0) * s) * kd))
    return points


def _column_weights(ring, i, n, base):
    for span, w in ring.get("cw", {}).items():
        lo, hi = (int(x) for x in span.split("-"))
        if lo <= i <= hi:
            return w
        if lo <= (n - i) % n <= hi:
            return _mirror_weights(w, -1)
    return base


def _match_loop(cage, loop, targets):
    """Rotate/reverse a boundary loop so each vertex pairs with its nearest ring column."""
    n, best = len(loop), None
    if n != len(targets):
        raise SpeciesError(f"boundary has {n} vertices but the ring has {len(targets)}")
    for order in (loop, loop[::-1]):
        for k in range(n):
            cand = order[k:] + order[:k]
            cost = sum((cage.verts[v] - t).length_squared for v, t in zip(cand, targets))
            if best is None or cost < best[0]:
                best = (cost, cand)
    return best[1]


def _open_port(cage, seg, side, removed):
    start = seg["start"]
    pkey = (start["parent"], side) if (start["parent"], side) in cage.grids else (start["parent"], 0)
    grid = cage.grids[pkey]
    n = len(grid[0])
    flip = -1 if (side < 0 and pkey[1] == 0) else 1
    c0, c1 = start["cols"]
    r0, r1 = start["rows"]
    if r0 < 0:
        r0, r1 = len(grid) + r0, len(grid) + r1
    at = lambda r, c: grid[r][(flip * c) % n]
    for r in range(r0, r1):
        for c in range(c0, c1):
            a, b = (flip * c) % n, (flip * (c + 1)) % n
            removed.add((pkey, r, b if (a - b) % n == 1 else a))
    return ([at(r0, c) for c in range(c0, c1)] + [at(r, c1) for r in range(r0, r1)]
            + [at(r1, c) for c in range(c1, c0, -1)] + [at(r, c0) for r in range(r1, r0, -1)])


def _open_split(cage, seg, side):
    start = seg["start"]
    grid = cage.grids[(start["parent"], 0)]
    row, n = grid[0], len(grid[0])
    half = n // 2
    bridge = cage.grids.setdefault(("bridge", start["parent"]), [])
    if not bridge:
        mid = (cage.verts[row[0]] + cage.verts[row[half]]) / 2
        bridge.append(cage.vert(mid + Vector((0, 0, start["bridge_dz"])), start["bridge_weights"]))
    return [row[(side * c) % n] for c in range(half + 1)] + list(bridge)


def _cap(cage, loop, cap, direction, mat):
    n, w = len(loop), cap.get("w", 2)
    h = n // 2 - w
    s = -(w // 2)
    ring = [loop[(s + i) % n] for i in range(n)]
    g = [[None] * (w + 1) for _ in range(h + 1)]
    for i in range(w + 1):
        g[0][i] = ring[i]
        g[h][w - i] = ring[w + h + i]
    for j in range(1, h):
        g[j][w] = ring[w + j]
        g[h - j][0] = ring[(2 * w + h + j) % n]
    v = lambda r, c: cage.verts[g[r][c]]
    inner = {}
    for r in range(1, h):
        for c in range(1, w):
            a, b = r / h, c / w
            p = (v(0, c) * (1 - a) + v(h, c) * a + v(r, 0) * (1 - b) + v(r, w) * b
                 - (v(0, 0) * (1 - a) * (1 - b) + v(0, w) * (1 - a) * b + v(h, 0) * a * (1 - b) + v(h, w) * a * b))
            inner[(r, c)] = cage.vert(p + direction * cap.get("dome", 0), dict(cage.weights[ring[0]]))
    for (r, c), i in inner.items():
        g[r][c] = i
    for r in range(h):
        for c in range(w):
            cage.face((g[r][c], g[r][c + 1], g[r + 1][c + 1], g[r + 1][c]), mat)


def build_cage(spec, bones):
    cage, removed, pending = Cage(), set(), []
    for seg in spec["segments"]:
        n = seg["columns"]
        for side in ((1, -1) if seg.get("mirror") else (0,)):
            pts = [_ring_points(spec, seg, r, bones) for r in seg["rings"]]
            if side < 0:
                pts = [[mirror_vec(p) for p in ring] for ring in pts]
            kind = seg["start"]["type"]
            prefix = None
            if kind == "port":
                prefix = _open_port(cage, seg, side, removed)
            elif kind == "split":
                prefix = _open_split(cage, seg, side)
            if prefix:
                prefix = _match_loop(cage, prefix, pts[0])
                for i, w in enumerate(seg["start"].get("boundary_weights", [])):
                    if w:
                        cage.weights[prefix[i]] = _mirror_weights(w, side)
            grid = []
            for ring, points in zip(seg["rings"], pts):
                base = ring.get("w") or _auto_weights(seg["chain"], ring["b"], ring.get("t", 0.5))
                grid.append([cage.vert(p, _mirror_weights(_column_weights(ring, i, n, base), side))
                             for i, p in enumerate(points)])
            cage.grids[(seg["id"], side)] = grid
            if prefix:
                for i in range(n):
                    j = (i + 1) % n
                    cage.face((prefix[i], prefix[j], grid[0][j], grid[0][i]), seg["start"].get("m", seg["mat"]))
            pending.append((seg, side, grid))
            for cap, ring, loop, sign in ((seg.get("cap"), seg["rings"][-1], grid[-1], 1),
                                          (seg["start"] if kind == "cap" else None, seg["rings"][0], grid[0], -1)):
                if cap:
                    d = Vector(ring["dir"]) if "dir" in ring else bones[ring["b"]]["tail"] - bones[ring["b"]]["head"]
                    d = d.normalized() * sign
                    _cap(cage, loop, cap, mirror_vec(d) if side < 0 else d, ring.get("m", seg["mat"]))
    for seg, side, grid in pending:
        n = seg["columns"]
        for r in range(len(grid) - 1):
            ring = seg["rings"][r]
            mat = ring.get("m", seg["mat"])
            for i in range(n):
                if ((seg["id"], side), r, i) in removed:
                    continue
                j = (i + 1) % n
                m = mat
                for span, alt in ring.get("cm", {}).items():
                    lo, hi = (int(x) for x in span.split("-"))
                    if lo <= i < hi or lo <= (n - 1 - i) < hi:
                        m = alt
                cage.face((grid[r][i], grid[r][j], grid[r + 1][j], grid[r + 1][i]), m)
    cage.compact()
    return cage
