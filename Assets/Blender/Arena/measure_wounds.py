"""How well a cut stands out in the arena's light: every paint of every body, weapon and set piece against the colour of open
flesh, in the sun, in the shade and beside a fire. A cut is Neon and keeps its colour; light only changes what is around it.

  python measure_wounds.py [--arena Underground] [--all] [--least 20]          (plain Python, no Blender)

Reads the paints from the kits, weapons and pieces and the light from ArenaLight.luau, so it measures what is in the game.
The distance is CIEDE2000: under 10 two colours are taken for each other, from 20 on they are plainly different. The engine's
light is reckoned in two ways, on linear colours and on the plain numbers, and the worse of the two counts; it is a model to
compare lights with, not a picture of the engine.
"""
import argparse
import glob
import math
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.normpath(os.path.join(HERE, "..", "..", "..", "src"))
CORE, LAB = os.path.join(SRC, "ReplicatedStorage", "VoxelCore"), os.path.join(SRC, "ServerStorage", "VoxelLab")
SUN = (1.0, 0.97, 0.91)
NEAR = 2.5  # studs from a flame to the nearest face that a fighter beside it shows


def read(*path):
    return open(os.path.join(*path), encoding="utf-8").read()


ROOFED = ("Underground", "Nexus")  # under a roof the engine lights the shade with Ambient, under the sky with OutdoorAmbient
ARENAS = {  # name -> its light, its kit, what its ground looks like (ArenaLook)
    "Colosseum": ("Afternoon", "colosseum", ("Paving", "Sand", "Stone")),
    "Underground": ("Underground", "underground", ("Concrete",)),
    "Nexus": ("Nexus", "nexus", ("Deck",)),
    "Wasteland": ("Wasteland", "wasteland", ("Scorched", "Ash")),
}


def paints(kit, looks):
    """{(r, g, b): [who, ...]} of everything in that arena that is no Neon, and the colour of a wound."""
    own = set(re.findall(r'(?:Piece|_torn_wall|_service|_container)\("(\w+)"', read(HERE, "kits", kit + ".py")))
    out, wounds = {}, set()

    def add(rgb, who):
        names = out.setdefault(tuple(int(v) for v in rgb), [])
        if who not in names:
            names.append(who)
    for path in sorted(glob.glob(os.path.join(CORE, "Kits", "*.luau"))):
        name, text = os.path.basename(path)[:-5], read(path)
        entries = re.findall(r'\{ (\d+), (\d+), (\d+), "(\w+)"', text[text.index("palette"):text.index("cells")])
        wounds.add(tuple(int(v) for v in entries[int(re.search(r"flesh = (\d+)", text)[1]) - 1][:3]))
        for *rgb, material in entries:
            if material != "Neon":
                add(rgb, name)
    for folder, mark in ((os.path.join(CORE, "WeaponModels"), "weapon "), (os.path.join(LAB, "ArenaPieces"), "arena ")):
        for path in sorted(glob.glob(os.path.join(folder, "*.luau"))):
            if mark == "arena " and os.path.basename(path)[:-5] not in own:
                continue
            for *rgb, material in re.findall(r'color = \{ (\d+), (\d+), (\d+) \}, material = "(\w+)"', read(path)):
                if material != "Neon":
                    add(rgb, mark + os.path.basename(path)[:-5])
    for name in looks:
        add(re.search(rf"\b{name} = \{{ color = Color3\.fromRGB\((\d+), (\d+), (\d+)\)", read(LAB, "ArenaLook.luau")).groups(), "ground " + name)
    assert len(wounds) == 1, wounds
    return out, wounds.pop()


def light(name):
    whole = read(LAB, "ArenaLight.luau")
    block = re.search(rf"^\t{name} = \{{\n(.*?)^\t\}},", whole, re.M | re.S)
    if not block:
        return None
    text = block[1]

    def number(name):
        return float(re.search(rf"\b{name} = ([\d.]+)", text)[1])

    def colour(name):
        return tuple(int(v) / 255 for v in re.search(rf"\b{name} = Color3\.fromRGB\((\d+), (\d+), (\d+)\)", text).groups())
    glow = re.search(r"glow\.Color, glow\.Brightness, glow\.Range, glow\.Shadows = Color3\.fromRGB\((\d+), (\d+), (\d+)\), ([\d.]+), ([\d.]+)", whole)
    return {
        "sun": number("Brightness") / 2.4, "shift": colour("ColorShift_Top"), "shade": colour("Ambient" if name in ROOFED else "OutdoorAmbient"),
        "contrast": float(re.search(r"Contrast = ([\d.]+)", text)[1]), "saturation": float(re.search(r"Saturation = (-?[\d.]+)", text)[1]),
        "fire": tuple(int(v) / 255 for v in glow.groups()[:3]), "bright": float(glow[4]), "range": float(glow[5]),
    }


def linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def coded(c):
    c = min(max(c, 0), 1)
    return c * 12.92 if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def graded(rgb, l):
    """ColorCorrectionEffect: contrast about the middle, saturation about the grey of the same brightness."""
    rgb = [0.5 + (c - 0.5) * (1 + l["contrast"]) for c in rgb]
    grey = 0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2]
    return tuple(min(max(grey + (c - grey) * (1 + l["saturation"]), 0), 1) for c in rgb)


# What Neon turns into on the screen, channel by channel, measured in Studio in the Pump Hall: of a wound (255, 92, 36) came (248, 120, 0), of
# (200, 130, 0) came (248, 224, 0), of (180, 160, 0) came (248, 248, 0). So the bright gets brighter and the dark goes out. The line through 92 -> 120 and
# 130 -> 224 also foretells what seven other colours were seen as (README of ../Framework, "Colours that glow").
GAIN = (224 - 120) / (130 - 92)
OUT = (120 - GAIN * 92) / 255
SIGN = (248 / 255, 248 / 255, 0)  # signal yellow of the traps, on the screen


def neon(rgb):
    """The colour on the screen, 0 to 1, of Neon with that colour (0 to 255) in the file."""
    return tuple(min(max(GAIN * c / 255 + OUT, 0), 1) for c in rgb)


def apart(one, two):
    """CIE 1976, on screen colours: what the measurements in Studio are given in, and the rules for trails."""
    return math.dist(lab(one), lab(two))


def shown(rgb, l, sun, fire, in_linear):
    """The colour on the screen of a paint that is lit by that share of the sun and of a fire."""
    reach = max(0, 1 - NEAR / l["range"]) ** 2 * l["bright"]
    out = []
    for c, white, shift, shade, warm in zip(rgb, SUN, l["shift"], l["shade"], l["fire"]):
        if in_linear:
            lit = linear(shade) + sun * l["sun"] * (linear(white) * 0.85 + linear(shift) + shift * 0.5) + fire * reach * linear(warm) * 0.6
            out.append(coded(linear(c / 255) * lit))
        else:
            lit = shade + sun * l["sun"] * (white * 0.6 + shift) + fire * reach * warm * 0.4
            out.append(min(c / 255 * lit, 1))
    return graded(out, l)


def lab(rgb):
    r, g, b = (linear(c) for c in rgb)
    xyz = ((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.9505, 0.2126 * r + 0.7152 * g + 0.0722 * b, (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.089)
    x, y, z = (v ** (1 / 3) if v > 0.008856 else 7.787 * v + 16 / 116 for v in xyz)
    return 116 * y - 16, 500 * (x - y), 200 * (y - z)


def ciede2000(one, two):
    (l1, a1, b1), (l2, a2, b2) = one, two
    mean = (math.hypot(a1, b1) + math.hypot(a2, b2)) / 2
    g = 0.5 * (1 - math.sqrt(mean ** 7 / (mean ** 7 + 25 ** 7)))
    a1, a2 = a1 * (1 + g), a2 * (1 + g)
    c1, c2 = math.hypot(a1, b1), math.hypot(a2, b2)
    h1, h2 = math.degrees(math.atan2(b1, a1)) % 360, math.degrees(math.atan2(b2, a2)) % 360
    dh = 0 if c1 * c2 == 0 else (h2 - h1 + 180) % 360 - 180
    dl, dc, dt = l2 - l1, c2 - c1, 2 * math.sqrt(c1 * c2) * math.sin(math.radians(dh / 2))
    lm, cm = (l1 + l2) / 2, (c1 + c2) / 2
    hm = h1 + h2 if c1 * c2 == 0 else ((h1 + h2) / 2 if abs(h1 - h2) <= 180 else ((h1 + h2 + 360) / 2) % 360)
    t = (1 - 0.17 * math.cos(math.radians(hm - 30)) + 0.24 * math.cos(math.radians(2 * hm)) + 0.32 * math.cos(math.radians(3 * hm + 6))
         - 0.2 * math.cos(math.radians(4 * hm - 63)))
    sl, sc, sh = 1 + 0.015 * (lm - 50) ** 2 / math.sqrt(20 + (lm - 50) ** 2), 1 + 0.045 * cm, 1 + 0.015 * cm * t
    turn = -math.sin(math.radians(60 * math.exp(-(((hm - 275) / 25) ** 2)))) * 2 * math.sqrt(cm ** 7 / (cm ** 7 + 25 ** 7))
    return math.sqrt((dl / sl) ** 2 + (dc / sc) ** 2 + (dt / sh) ** 2 + turn * (dc / sc) * (dt / sh))


PLACES = {  # share of the sun, share of the fire
    "sun": ((1, 0), (0.7, 0), (0.35, 0)), "shade": ((0, 0),), "sun+fire": ((1, 1), (0.7, 1), (0.35, 1)), "shade+fire": ((0, 1), (0, 0.6)),
}


def measure(l, kit, looks):
    """[(distance, place, paint, who)] with the worst face and the worse model of every paint in every place, closest first."""
    table, wound = paints(kit, looks)
    rows = []
    for rgb, who in table.items():
        for place, faces in PLACES.items():
            worst = min(ciede2000(lab(shown(rgb, l, s, f, m)), lab(graded([c / 255 for c in wound], l))) for s, f in faces for m in (True, False))
            rows.append((worst, place, rgb, who))
    return sorted(rows, key=lambda r: r[0])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--arena", choices=ARENAS)
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--least", type=float, default=20)
    args = ap.parse_args()
    for arena in [args.arena] if args.arena else ARENAS:
        name, kit, looks = ARENAS[arena]
        l = light(name)
        if not l:
            print(f"== {arena}: has no light of its own yet")
            continue
        rows = measure(l, kit, looks)
        own = [r for r in rows if any(w.startswith(("arena", "ground")) for w in r[3])]
        print(f"== {arena}: closest {rows[0][0]:.1f}; of all paints {sum(r[0] < args.least for r in rows)} of {len(rows)} under {args.least:g}; "
              f"of the arena's own {sum(r[0] < args.least for r in own)} of {len(own)}")
        for distance, place, rgb, who in rows if args.all else own[:8]:
            print(f"{distance:5.1f}  {place:10s}  {str(rgb):16s} {', '.join(who)}")


if __name__ == "__main__":
    main()
