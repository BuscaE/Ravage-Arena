"""Draws what UnitTest/PoseSheet printed: every pose from the side and from the front, as one PNG. Standard library only.
usage: python tools/poses/sheet.py out.txt sheet.png [studs across=16] [pixels per stud=12] [columns=6]"""
import struct, sys, zlib

EDGES = [(0, 1), (0, 2), (0, 4), (1, 3), (1, 5), (2, 3), (2, 6), (3, 7), (4, 5), (4, 6), (5, 7), (6, 7)]
source, target = sys.argv[1:3]
across = float(sys.argv[3]) if len(sys.argv) > 3 else 16
scale = float(sys.argv[4]) if len(sys.argv) > 4 else 12
columns = int(sys.argv[5]) if len(sys.argv) > 5 else 6

frames = []
for line in open(source, encoding="utf8", errors="replace"):
    part = line.split()
    if not part:
        continue
    if part[0] == "F":
        frames.append((" ".join(part[1:]), [], []))
    elif part[0] == "V" and len(part) == 8:
        frames[-1][1].append([float(v) for v in part[1:5]] + [int(v) for v in part[5:]])
    elif part[0] == "B" and len(part) == 4:
        frames[-1][2].append([float(v) for v in part[1:]])

size = int(across * scale)
below = int(1.2 * scale)  # room under the ground line
rows = (len(frames) + columns - 1) // columns
width, height = columns * size, rows * 2 * size
image = bytearray([236, 238, 242] * (width * height))

def dot(x, y, color):
    i = (y * width + x) * 3
    image[i:i + 3] = bytes(color)

for n, (label, cells, boxes) in enumerate(frames):
    print(n + 1, label)
    ox, oy = n % columns * size, n // columns * 2 * size
    for view in range(2):  # 0: from its right side, forward is left; 1: from the front
        top = oy + view * size
        depth = {}
        ground = top + size - below
        for x in range(size):
            dot(ox + x, ground, (120, 124, 132))
        for cx, cy, cz, voxel, r, g, b in cells:
            across_, deep = (cz, cx) if view == 0 else (-cx, -cz)
            half = voxel * 0.62 * scale
            mx, my = size / 2 + across_ * scale, ground - top - cy * scale
            light = 0.62 + 0.38 * min(1, max(0, (deep + across / 3) / (across / 1.5)))
            color = (int(r * light), int(g * light), int(b * light))
            for y in range(max(0, int(my - half)), min(size, int(my + half) + 1)):
                for x in range(max(0, int(mx - half)), min(size, int(mx + half) + 1)):
                    if depth.get((x, y), -1e9) < deep:
                        depth[x, y] = deep
                        edge = y <= my - half + 1 or x <= mx - half + 1
                        dot(ox + x, top + y, tuple(int(c * 0.86) for c in color) if edge else color)
        for k in range(0, len(boxes), 8):
            flat = [((p[2] if view == 0 else -p[0]) * scale + size / 2, ground - top - p[1] * scale) for p in boxes[k:k + 8]]
            for i, j in EDGES:
                (x0, y0), (x1, y1) = flat[i], flat[j]
                steps = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
                for s in range(steps + 1):
                    x, y = int(x0 + (x1 - x0) * s / steps), int(y0 + (y1 - y0) * s / steps)
                    if 0 <= x < size and 0 <= y < size:
                        dot(ox + x, top + y, (230, 30, 30))
        for y in range(size):
            dot(ox, top + y, (200, 202, 208))

raw = b"".join(b"\0" + bytes(image[y * width * 3:(y + 1) * width * 3]) for y in range(height))
def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
with open(target, "wb") as f:
    f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))
