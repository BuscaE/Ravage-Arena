"""A small software renderer for working passes (REVIEW=fast): flat faces, one sun with shadows, no graphics card.
Blender's engines wait for the card, which is slow or stands still while Studio and the tests keep the machine busy."""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

OVER = 2  # samples per pixel in each direction
LIGHTS = (((48, 0, 35), 0.80), ((60, 0, -60), 0.20), ((-55, 0, 20), 0.36))  # charkit/render.py's three suns; only the first casts shadows
AMBIENT, BACKGROUND = 0.26, (0.20, 0.215, 0.24)
# A place instead of a review sheet, see Arena/view_arena.py: { "sun": direction to it, "warm": its colour, "shade": colour
# of the light from everywhere, "haze": (colour, share per stud, studs from which on), "sky": (colour at the horizon, overhead),
# "lamps": [(point, colour, range[, half the angle of a cone that points down])], "rooms": [(low corner, high corner)] with a roof, where only a fifth of the shade
# arrives, "fine": sharp shadows, for a few figures instead of a whole arena }, all linear.
SCENE = {}


def _direction(rotation):
    x, y, z = (math.radians(a) for a in rotation)
    turn = Matrix.Rotation(z, 3, "Z") @ Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(x, 3, "X")
    return np.array(turn @ Vector((0, 0, 1)))


def _faces():
    """(corners, colour, glows, casts no shadow) of every visible polygon, in world space."""
    override = bpy.context.view_layer.material_override
    out = []
    for ob in bpy.context.scene.objects:
        if ob.type != "MESH" or ob.hide_render:
            continue
        mesh, place = ob.data, np.array(ob.matrix_basis)
        flat = np.empty(len(mesh.vertices) * 3)
        mesh.vertices.foreach_get("co", flat)
        points = flat.reshape(-1, 3) @ place[:3, :3].T + place[:3, 3]
        paint = mesh.color_attributes.get("paint")
        if paint:
            tint = np.empty(len(mesh.loops) * 4)
            paint.data.foreach_get("color", tint)
            tint = tint.reshape(-1, 4)
        for polygon in mesh.polygons:
            material = mesh.materials[polygon.material_index] if mesh.materials else None
            glows = bool(material and material.get("roblox") == "Neon") and not override
            if override:
                colour = (0.0, 0.0, 0.0)
            elif paint:
                colour = tint[polygon.loop_start][:3]
            else:
                colour = material.diffuse_color[:3] if material else (0.5, 0.5, 0.5)
            out.append((points[list(polygon.vertices)], colour, glows, ob.name.startswith("Review_Floor") or bool(ob.get("dull"))))
    return out


def _raster(polygons, width, height):
    """polygons: per face (n, 3) of pixel x, pixel y and nearness (linear on the screen). Returns face index and nearness."""
    index, near = np.full((height, width), -1, np.int32), np.full((height, width), -np.inf, np.float64)
    for i, p in enumerate(polygons):
        x0, y0 = max(0, math.floor(p[:, 0].min())), max(0, math.floor(p[:, 1].min()))
        x1, y1 = min(width, math.ceil(p[:, 0].max()) + 1), min(height, math.ceil(p[:, 1].max()) + 1)
        if x0 >= x1 or y0 >= y1:
            continue
        a, rest = p[0], p[1:]
        area = 0.0
        for b, c in zip(rest, rest[1:]):
            area += (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(area) < 1e-9:
            continue
        gx, gy = np.arange(x0, x1) + 0.5, (np.arange(y0, y1) + 0.5)[:, None]
        inside = np.ones((y1 - y0, x1 - x0), bool)
        for b, c in zip(p, np.roll(p, -1, 0)):
            inside &= ((c[0] - b[0]) * (gy - b[1]) - (c[1] - b[1]) * (gx - b[0])) * area >= -1e-6
        # the plane of nearness through the first corner and the two that span the widest triangle with it
        b, c = max(((b, c) for b, c in zip(rest, rest[1:])),
                   key=lambda t: abs((t[0][0] - a[0]) * (t[1][1] - a[1]) - (t[1][0] - a[0]) * (t[0][1] - a[1])))
        det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        dx = ((b[2] - a[2]) * (c[1] - a[1]) - (c[2] - a[2]) * (b[1] - a[1])) / det
        dy = ((c[2] - a[2]) * (b[0] - a[0]) - (b[2] - a[2]) * (c[0] - a[0])) / det
        value = a[2] + dx * (gx - a[0]) + dy * (gy - a[1])
        window = near[y0:y1, x0:x1]
        hit = inside & (value > window)
        window[hit] = value[hit]
        index[y0:y1, x0:x1][hit] = i
    return index, near


def render(path, width, height, window=None):
    """window: (width, height, left, bottom) in pixels: a larger picture, of which only width x height from there is drawn."""
    scene, cam = bpy.context.scene, bpy.context.scene.camera
    w, h = width * OVER, height * OVER
    whole, tall, left, bottom = (v * OVER for v in window or (width, height, 0, 0))
    cx, cy = whole / 2 - left, tall / 2 - bottom
    faces = _faces()
    turn = np.array(cam.rotation_euler.to_matrix())
    eye = np.array(cam.location)
    perspective = cam.data.type == "PERSP"
    scale = tall / 2 / math.tan(cam.data.angle / 2) if perspective else max(whole, tall) / cam.data.ortho_scale
    screen, kept = [], []
    for face in faces:
        q = (face[0] - eye) @ turn  # camera space, looking along -z
        depth = -q[:, 2]
        if perspective:
            if depth.min() < 0.1:
                q, depth = _clip(q)
                if q is None:
                    continue
            screen.append(np.column_stack((cx + q[:, 0] * scale / depth, cy + q[:, 1] * scale / depth, 1 / depth)))
        else:
            screen.append(np.column_stack((cx + q[:, 0] * scale, cy + q[:, 1] * scale, -depth)))
        kept.append(face)
    index, near = _raster(screen, w, h)

    # Light every face once, then the first sun's shadow pixel by pixel.
    suns = [(_direction(r), e) for r, e in LIGHTS]
    if SCENE:
        suns = [(np.array(SCENE["sun"]) / np.linalg.norm(SCENE["sun"]), 1.0)]
    colour = np.array([f[1] for f in kept], dtype=np.float64)
    glow = np.array([f[2] for f in kept])
    normal = np.zeros((len(kept), 3))
    for i, (p, *_rest) in enumerate(kept):
        n = np.zeros(3)
        for b, c in zip(p[1:], p[2:]):
            n += np.cross(b - p[0], c - p[0])
        n /= np.linalg.norm(n) or 1
        towards = eye - p[0] if perspective else turn[:, 2]
        normal[i] = n if n @ towards >= 0 else -n
    key = np.clip(normal @ suns[0][0], 0, None) * suns[0][1]
    soft = AMBIENT + sum(np.clip(normal @ d, 0, None) * e for d, e in suns[1:]) + 0.06 * normal[:, 2]

    seen, wide = index >= 0, bool(SCENE) and not SCENE.get("fine")
    ys, xs = np.nonzero(seen)
    which, value = index[seen], near[seen]
    depth = 1 / value if perspective else -value
    reach = depth / scale if perspective else 1 / scale
    q = np.column_stack(((xs + 0.5 - cx) * reach, (ys + 0.5 - cy) * reach, -depth))
    lit = _sunlit([f[0] for f in kept if not f[3]], q @ turn.T + eye + normal[which] * (0.12 if wide else 0.03), suns[0][0], *((3000, 0.2) if wide else ()))
    pixels = np.empty((h, w, 3))
    pixels[:] = BACKGROUND
    if SCENE:
        pixels = _place(pixels, q, turn, eye, which, colour, glow, normal, key[which] * lit, seen, scale, cx, cy)
    else:
        light = np.where(glow[which], 1.25, soft[which] + key[which] * lit)
        pixels[seen] = colour[which] * light[:, None]
    pixels = np.clip(pixels, 0, 1).reshape(height, OVER, width, OVER, 3).mean((1, 3))
    pixels = np.where(pixels <= 0.0031308, pixels * 12.92, 1.055 * pixels ** (1 / 2.4) - 0.055)

    image = bpy.data.images.new("soft", width, height)
    image.pixels.foreach_set(np.dstack((pixels, np.ones((height, width)))).astype(np.float32).ravel())
    image.filepath_raw, image.file_format = path, "PNG"
    image.save()
    bpy.data.images.remove(image)


def _place(pixels, q, turn, eye, which, colour, glow, normal, sunlight, seen, scale, cx, cy):
    """The colours of a place: coloured sun and shade, lamps, haze and a sky."""
    h, w = seen.shape
    rows, columns = np.mgrid[0:h, 0:w]
    ray = np.dstack(((columns + 0.5 - cx) / scale, (rows + 0.5 - cy) / scale, -np.ones((h, w)))) @ turn.T
    up = np.clip(ray[..., 2] / np.linalg.norm(ray, axis=2), 0, 1)[..., None] ** 0.6
    low, high = (np.array(c) for c in SCENE["sky"])
    pixels[:] = low + (high - low) * up
    n, at = normal[which], q @ turn.T + eye
    inside = np.zeros(len(at), bool)
    for low_corner, high_corner in SCENE.get("rooms", ()):
        inside |= ((at > low_corner) & (at < high_corner)).all(1)
    light = np.array(SCENE["shade"]) * (0.8 + 0.2 * n[:, 2:3]) * np.where(inside, 0.2, 1)[:, None] + np.array(SCENE["warm"]) * sunlight[:, None]
    for point, tint, reach, *cone in SCENE["lamps"]:
        way = np.array(point) - at
        far = np.linalg.norm(way, axis=1)
        faces = np.clip((way * n).sum(1) / np.maximum(far, 1e-3), 0, None)
        if cone and cone[0]:
            faces = faces * np.clip((way[:, 2] / np.maximum(far, 1e-3) - math.cos(cone[0])) / 0.12, 0, 1)
        light += np.array(tint) * (faces * np.clip(1 - far / reach, 0, 1) ** 2)[:, None]
    lit = np.where(glow[which][:, None], colour[which] * 1.4, colour[which] * light)
    tint, share, begins = SCENE["haze"]
    through = np.exp(-share * np.clip(np.linalg.norm(q, axis=1) - begins, 0, None))[:, None]
    pixels[seen] = lit * through + np.array(tint) * (1 - through)
    return pixels


def _clip(q):
    """Cuts a camera-space polygon at the near plane (only the floor ever needs it)."""
    out = []
    for a, b in zip(q, np.roll(q, -1, 0)):
        if a[2] < -0.1:
            out.append(a)
        if (a[2] < -0.1) != (b[2] < -0.1):
            out.append(a + (b - a) * ((-0.1 - a[2]) / (b[2] - a[2])))
    if len(out) < 3:
        return None, None
    out = np.array(out)
    return out, -out[:, 2]


def _sunlit(casters, points, sun, size=1400, slack=0.05):
    if not casters:
        return np.ones(len(points))
    side = np.cross((0, 0, 1), sun)
    side /= np.linalg.norm(side)
    frame = np.column_stack((side, np.cross(sun, side), sun))
    turned = [p @ frame for p in casters]
    everything = np.concatenate(turned)
    low, high = everything[:, :2].min(0), everything[:, :2].max(0)
    scale = (size - 2) / (high - low).max()

    def place(p):
        return np.column_stack(((p[:, :2] - low) * scale + 1, p[:, 2]))

    _, near = _raster([place(p) for p in turned], size, size)
    at = place(points @ frame)
    x, y = at[:, 0].astype(int), at[:, 1].astype(int)
    inside = (x >= 0) & (y >= 0) & (x < size) & (y < size)
    lit = np.ones(len(points))
    lit[inside] = near[y[inside], x[inside]] <= at[inside, 2] + slack
    return lit
