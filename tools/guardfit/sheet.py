# Draws the output of the "sheet" mode: one row per guard line, per aim a front view (as the attacker sees it) and a
# view from the defender's right side. No libraries needed. Body cells by region, the weapon orange.
import struct, sys, zlib

FONT = {c: g for c, g in zip("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-. ", (
    "25755 65656 34443 65556 74647 74644 34553 55755 72227 11152 55655 44447 57755 65555 25552 65644 25563 65655 34216 72222 "
    "55557 55552 55775 55255 55222 71247 75557 26227 61247 61216 55711 74616 34652 71222 25252 25316 00700 00002 00000").split())}
COLOURS = {0: (235, 120, 20), 1: (224, 184, 150), 2: (90, 100, 120), 3: (110, 160, 110), 4: (80, 130, 200), 5: (120, 110, 100), 6: (140, 130, 120)}
SCALE, W, H, LABEL = 34, 170, 250, 110

def main(source, target):
    poses = []
    for row in open(source):
        if row.startswith("POSE "):
            head, body = row[5:].split("|")
            line, pitch = head.split()
            points = [(int(r), float(x), float(y), float(z)) for r, x, y, z in (p.split() for p in body.strip().split(","))]
            poses.append((line, float(pitch), points))
    lines = sorted({p[0] for p in poses})
    pitches = sorted({p[1] for p in poses})
    width, height = LABEL + W * 2 * len(pitches), H * len(lines) + 20
    image = bytearray([250] * (width * height * 3))

    def fill(x0, y0, x1, y1, colour):
        for y in range(max(0, y0), min(height, y1)):
            a, b = max(0, x0), min(width, x1)
            if b > a:
                image[(y * width + a) * 3:(y * width + b) * 3] = bytes(colour) * (b - a)

    def write(text, x, y, size=2):
        for ch in text.upper():
            for row, bits in enumerate(FONT.get(ch, "00000")):
                for col in range(3):
                    if int(bits) & (4 >> col):
                        fill(x + col * size, y + row * size, x + (col + 1) * size, y + (row + 1) * size, (20, 20, 20))
            x += 4 * size

    for row, line in enumerate(lines):
        write(line, 4, 20 + row * H + H // 2)
        fill(0, 20 + row * H, width, 21 + row * H, (160, 160, 160))
    for col, pitch in enumerate(pitches):
        write("%.1f FRONT" % pitch, LABEL + col * 2 * W + 40, 5)
        write("SIDE", LABEL + col * 2 * W + W + 60, 5)
        fill(LABEL + col * 2 * W, 0, LABEL + col * 2 * W + 2, height, (60, 60, 60))
    for line, pitch, points in poses:
        row, col = lines.index(line), pitches.index(pitch)
        for side in (False, True):
            left = LABEL + col * 2 * W + (W if side else 0)
            ground = 20 + (row + 1) * H - 14
            # front: the viewer stands in front (-Z) looking back; side: from the right (+X), the front is to the right
            seen = sorted(points, key=(lambda p: p[1]) if side else (lambda p: -p[3]))
            for region, x, y, z in seen:
                u = -z if side else -x
                px, py = left + W // 2 + int(u * SCALE), ground - int(y * SCALE)
                half = 2 if region == 0 else 4
                if left <= px < left + W and 20 + row * H <= py < 20 + (row + 1) * H:
                    colour = COLOURS.get(region, (0, 0, 0))
                    if region:
                        fill(px - half, py - half, px + half, py + half, tuple(c * 3 // 4 for c in colour))
                        fill(px - half + 1, py - half + 1, px + half - 1, py + half - 1, colour)
                    else:
                        fill(px - half, py - half, px + half, py + half, colour)

    raw = b"".join(b"\0" + bytes(image[y * width * 3:(y + 1) * width * 3]) for y in range(height))
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    open(target, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    print(target, width, height)

if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
