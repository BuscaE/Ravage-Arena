"""The Nexus: decks of steel hung in a shaft whose ground nobody sees. Plates, girders, thick glass; light is white, thin and rare, and the
one thing that shines is the core. A side of the shaft is 44.74 wide: a regular octagon, 54 studs from its middle to every side."""
import math

from .kit import FRONT, Piece, axes, turn, v

PLATE, PANEL, DEEP = (108, 116, 130), (84, 92, 106), (52, 58, 70)
EDGE, BLACK = (150, 158, 170), (26, 29, 36)
GLASS, LAMP, CORE = (124, 150, 164), (226, 236, 242), (176, 214, 222)
FLAT = dict(shadow=False)
APOTHEM = 54
SIDE = 2 * APOTHEM * math.tan(math.pi / 8)
HIGH, LOW, DEPTH = 30, 50, 4  # above and below the decks


def _shaft(p, openings):
    """A side of the shaft with openings (x, width, height) from left to right, as few solid boxes."""
    at = -SIDE / 2
    for k, (x, wide, high) in enumerate(openings):
        left = x - wide / 2
        p.box(f"Wall{k + 1}", (left - at, HIGH, DEPTH), ((left + at) / 2, 0, DEPTH / 2), PANEL, "Metal", solid=True)
        p.box(f"Over{k + 1}", (wide, HIGH - high, DEPTH), (x, high, DEPTH / 2), PANEL, "Metal", solid=True)
        at = x + wide / 2
    p.box("WallLast", (SIDE / 2 - at, HIGH, DEPTH), ((SIDE / 2 + at) / 2, 0, DEPTH / 2), PANEL, "Metal", solid=True)
    p.box("Below", (SIDE, LOW, DEPTH), (0, -LOW, DEPTH / 2), DEEP, "Metal", solid=True)
    p.box("Rib", (3, HIGH + LOW, 2.4), (SIDE / 2, -LOW, 0.2), PLATE, "Metal")
    p.box("Girder", (SIDE, 2, 1.8), (0, 22.4, -0.4), PLATE, "Metal")
    p.box("Line", (SIDE - 8, 0.3, 0.3), (0, 21.9, -0.7), LAMP, "Neon")
    for k, y in enumerate((-14, -30)):
        p.box(f"Ring{k + 1}", (SIDE, 1.6, 1.6), (0, y, -0.3), PANEL, "Metal", **FLAT)


def shaft_landing():
    p = Piece("ShaftLanding", "A side of the shaft for a gate and a door on either side of it.")
    _shaft(p, ((-15.5, 6, 9), (0, 16, 19), (15.5, 6, 9)))
    p.finish()


def shaft_side():
    p = Piece("ShaftSide", "A side of the shaft with room for one gate.")
    _shaft(p, ((0, 16, 19),))
    p.finish()


def shaft_glass():
    p = Piece("ShaftGlass", "A side of the shaft with a long window of thick glass; behind it generators.")
    p.box("WallLow", (SIDE, 5, DEPTH), (0, 0, DEPTH / 2), PANEL, "Metal", solid=True)
    p.box("WallHigh", (SIDE, 13, DEPTH), (0, 17, DEPTH / 2), PANEL, "Metal", solid=True)
    p.box("Below", (SIDE, LOW, DEPTH), (0, -LOW, DEPTH / 2), DEEP, "Metal", solid=True)
    p.box("Rib", (3, HIGH + LOW, 2.4), (SIDE / 2, -LOW, 0.2), PLATE, "Metal")
    p.box("Girder", (SIDE, 2, 1.8), (0, 22.4, -0.4), PLATE, "Metal")
    p.box("Sill", (SIDE - 3, 0.9, 1.6), (0, 4.6, -0.2), EDGE, "Metal")
    for k, x in enumerate((-13.5, -4.5, 4.5, 13.5)):
        p.box(f"Mullion{k + 1}", (1, 12, 1.4), (x, 5, 0.6), PLATE, "Metal")
    p.box("RoomBack", (SIDE, 16, 1), (0, 3, 16), BLACK)
    p.box("RoomFloor", (SIDE, 1, 12), (0, 4, 10), DEEP)
    p.box("RoomRoof", (SIDE, 1, 12), (0, 17, 10), BLACK)
    for k, x in enumerate((-13, 0, 13)):
        p.post(f"Coil{k + 1}", (6.4, 8), (x, 5, 10), PLATE, "Metal")
        p.post(f"CoilBand{k + 1}", (7, 1), (x, 9.4, 10), EDGE, "Metal")
        p.post(f"CoilHead{k + 1}", (3, 3), (x, 13, 10), PANEL, "Metal")
    p.finish()


def shaft_ends():
    p = Piece("ShaftEnds", "What closes the shaft: far below a dark ground with one ring of light, above a roof on eight girders.")
    for k in range(4):
        around = turn("Y", 45 * k)
        p.box(f"Ground{k + 1}", (SIDE + 2, 1, 112), (0, -LOW + 0.05 * k, 0), BLACK, rotation=around, **FLAT)
        p.box(f"Girder{k + 1}", (3, 3, 112), (0, HIGH + 1, 0), PANEL, "Metal", rotation=around, **FLAT)
        p.box(f"Roof{k + 1}", (SIDE + 8, 1, 116), (0, HIGH + 3.4 + 0.05 * k, 0), DEEP, rotation=around, **FLAT)
    for k in range(8):
        around = turn("Y", 45 * k)
        p.box(f"Glow{k + 1}", (15, 0.4, 1.2), tuple(around @ v(0, -LOW + 2, 18.1)), LAMP, "Neon", rotation=around, **FLAT)
        p.box(f"Lamp{k + 1}", (12, 0.4, 1), tuple(around @ v(0, HIGH - 0.6, 30)), LAMP, "Neon", rotation=around, **FLAT)
    p.finish()


def blast_door():
    p = Piece("BlastDoor", "A gate 16 wide, 19 high in a side of the shaft: two leaves that go sideways into it.")
    for side in (-1, 1):
        p.box("Jamb" + ("Left" if side < 0 else "Right"), (1.6, 20.2, 1.8), (side * 8.6, 0, -0.4), PLATE, "Metal")
    p.box("Head", (18.8, 1.8, 2), (0, 19, -0.4), PLATE, "Metal")
    p.box("Lamp", (6, 0.4, 0.4), (0, 18.6, -1.2), LAMP, "Neon")
    p.box("Sill", (16, 0.2, 4), (0, -0.14, 2), PANEL, "Metal", **FLAT)
    for leaf, side in (("LeafA", -1), ("LeafB", 1)):
        p.box(leaf + "Plate", (8, 19, 1), (side * 4, 0, 1.4), PANEL, "Metal", group=leaf)
        p.box(leaf + "Edge", (1, 19, 1.5), (side * 0.6, 0, 1.4), EDGE, "Metal", group=leaf)
        p.box(leaf + "Brace", (1.2, 14, 1.4), (side * 4.4, 9.5, 1.4), PLATE, "Metal", rotation=turn("Z", side * 28), group=leaf)
        p.moves[leaf] = {"by": (side * 7.8, 0, 0)}
    p.finish()


def shaft_door():
    p = Piece("ShaftDoor", "A door 6 wide, 9 high whose leaf goes up.")
    for side in (-1, 1):
        p.box("Jamb" + ("Left" if side < 0 else "Right"), (1, 9.8, 1.4), (side * 3.4, 0, -0.3), PLATE, "Metal")
    p.box("Head", (7.8, 1.2, 1.5), (0, 9, -0.3), PLATE, "Metal")
    p.box("Sill", (6, 0.2, 4), (0, -0.14, 2), PANEL, "Metal", **FLAT)
    p.box("Leaf", (6, 9, 0.7), (0, 0, 1.4), PANEL, "Metal", group="Leaf")
    p.box("LeafGlass", (1, 4.6, 0.8), (0, 3, 1.4), GLASS, "Glass", group="Leaf")
    p.moves["Leaf"] = {"by": (0, 8.8, 0)}
    p.finish()


def _edge(p, wide, at, rotation=None):
    """The pale line along an edge that has no wall, and the girder under it. at: middle of the edge, y = 0; long in x."""
    x, _, z = at
    p.box("Line", (wide, 0.2, 0.7), (x, 0.06, z) if rotation else (x, -0.04, z), EDGE, "SmoothPlastic", rotation=rotation, **FLAT)


def core_deck():
    p = Piece("CoreDeck", "The Core: lines along the edge of a deck 60 across, and the girders that carry it.")
    for k in range(8):
        around = turn("Y", 45 * k)
        if k % 2:  # on the axes a bridge leaves
            p.box(f"Line{k + 1}", (24.6, 0.2, 0.7), tuple(around @ v(0, 0.02, 29.6)), EDGE, rotation=around, **FLAT)
        else:
            for side in (-1, 1):
                p.box(f"Line{k + 1}", (7, 0.2, 0.7), tuple(around @ v(side * 8.6, 0.02, 29.6)), EDGE, rotation=around, **FLAT)
        p.box(f"Skirt{k + 1}", (24.9, 3, 1), tuple(around @ v(0, -4, 29)), PANEL, "Metal", rotation=around, **FLAT)
    for k in range(4):
        p.box(f"Strut{k + 1}", (2, 2, 90), (0, -5.6, 0), DEEP, "Metal", rotation=turn("Y", 45 * k + 22.5), **FLAT)
    p.finish()


def core():
    p = Piece("Core", "What the facility is there for: a column 13 across from the depth to the roof, open at the height of the eyes.")
    p.post("Below", (13, 50), (0, -50, 0), PANEL, "Metal")
    p.post("Foot", (14.4, 1.6), (0, 0, 0), PLATE, "Metal")
    p.post("Base", (12.6, 3.4), (0, 1.6, 0), PANEL, "Metal")
    p.post("Light", (7, 9), (0, 5, 0), CORE, "Neon")
    p.post("Ceiling", (12.6, 17), (0, 14, 0), PANEL, "Metal")
    p.post("Collar", (14, 1.6), (0, 14, 0), PLATE, "Metal")
    for k in range(8):
        around = turn("Y", 45 * k + 22.5)
        p.box(f"Cage{k + 1}", (1.5, 9.4, 1.5), tuple(around @ v(0, 9.5, -5.3)), PLATE, "Metal", rotation=around)
    p.body = ((12.6, 31, 12.6), (0, 15.5, 0))
    p.finish()


def generator():
    p = Piece("Generator", "9 wide, 7 high, 5 deep.")
    p.box("Base", (9.4, 1, 5.4), (0, 0, 0), DEEP, "Metal")
    p.box("Housing", (8.6, 5, 4.6), (0, 1, 0), PANEL, "Metal")
    p.box("Top", (7.4, 1, 3.8), (0, 6, 0), PLATE, "Metal")
    for k, x in enumerate((-2.8, 0, 2.8)):
        p.box(f"Fin{k + 1}", (0.8, 4.6, 5), (x, 1.2, 0), PLATE, "Metal")
    p.box("Gauge", (3, 0.3, 0.2), (0, 5.4, -2.36), LAMP, "Neon")
    p.body = ((9, 7, 5), (0, 3.5, 0))
    p.finish()


def glass_screen():
    p = Piece("GlassScreen", "Reinforced glass 11 wide, 6.5 high: one sees through, no blade goes through.")
    p.box("Foot", (11.4, 1, 2.2), (0, 0, 0), PANEL, "Metal")
    for k, x in enumerate((-5.3, 0, 5.3)):
        p.box(f"Post{k + 1}", (0.7, 5.6, 1), (x, 1, 0), PLATE, "Metal")
    p.box("Glass", (10, 4.8, 0.3), (0, 1, 0), GLASS, "Glass")
    p.box("Rail", (11.4, 0.7, 1.1), (0, 5.8, 0), EDGE, "Metal")
    p.body = ((11.2, 6.5, 1.4), (0, 3.25, 0))
    p.finish()


def console():
    p = Piece("Console", "5 wide, 3.8 high: enough to duck behind and to look over.")
    p.box("Foot", (5, 2.6, 2), (0, 0, 0.2), PANEL, "Metal")
    p.box("Desk", (5.4, 0.7, 2.8), (0, 2.9, 0), PLATE, "Metal", rotation=turn("X", -16))
    p.box("Screen", (4, 0.12, 1.6), (0, 3.32, -0.1), (70, 96, 108), "Glass", rotation=turn("X", -16))
    p.body = ((5.2, 3.6, 2.6), (0, 1.8, 0))
    p.finish()


def electric_floor():
    p = Piece("ElectricFloor", "A plate 10 x 10 with rails; Arcs stand on it while it is live.")
    p.box("Plate", (10, 0.2, 10), (0, -0.14, 0), DEEP, "Metal", **FLAT)
    for k, x in enumerate((-3.75, -1.25, 1.25, 3.75)):
        p.box(f"Rail{k + 1}", (0.5, 0.2, 9), (x, -0.1, 0), EDGE, "Metal", **FLAT)
    for k, (x, z, tilt) in enumerate(((-2.5, -3, 24), (0.2, -0.6, -30), (2.6, 2.4, 20), (-2.4, 2.6, -18), (2.4, -2.8, -26), (0, 3.4, 32))):
        p.box(f"Arc{k + 1}", (2.6, 0.18, 0.18), (x, 0.7, z), (236, 244, 255), "Neon", rotation=turn("Z", tilt), group="Arcs", **FLAT)
    p.hidden = ("Arcs",)
    p.finish()


def barrier():
    p = Piece("Barrier", "Two posts 16 apart; between them a Field may stand.")
    for side in (-1, 1):
        name = "Left" if side < 0 else "Right"
        p.box("Post" + name, (1.4, 8.6, 1.8), (side * 8.7, 0, 0), PLATE, "Metal", solid=True)
        p.box("Cap" + name, (1.8, 0.8, 2.2), (side * 8.7, 8.4, 0), EDGE, "Metal")
    p.box("Track", (16, 0.2, 1), (0, -0.14, 0), DEEP, "Metal", **FLAT)
    p.box("Sheet", (16, 8, 0.2), (0, 0, 0), (236, 244, 255), "Neon", group="Field", **FLAT)
    p.hidden = ("Field",)
    p.finish()


def sweep():
    p = Piece("Sweep", "A beam at the height of the chest between two carriers on rails; a roll goes under it.")
    for side in (-1, 1):
        name = "Left" if side < 0 else "Right"
        p.box("Rail" + name, (0.8, 0.2, 25.6), (side * 10.4, -0.1, 0), EDGE, "Metal", **FLAT)
        p.box("Carrier" + name, (1.2, 4.2, 1.6), (side * 10.4, 0, 12), PLATE, "Metal", group="Carriers")
    p.box("Ray", (19.6, 0.4, 0.4), (0, 3, 12), (236, 244, 255), "Neon", group="Beam", **FLAT)
    p.hidden = ("Beam",)
    p.moves = {"Beam": {"by": (0, 0, -24)}, "Carriers": {"by": (0, 0, -24)}}
    p.finish()


PIECES = (shaft_landing, shaft_side, shaft_glass, shaft_ends, blast_door, shaft_door, core_deck, core, generator, glass_screen, console,
          electric_floor, barrier, sweep)
