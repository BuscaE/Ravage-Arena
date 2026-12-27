"""The Nexus: decks of steel hung in a shaft whose ground nobody sees. Plates, girders, thick glass; light is white, thin and rare, and the
one thing that shines is the core. A side of the shaft is 44.74 wide: a regular octagon, 54 studs from its middle to every side."""
import math

from .kit import FRONT, Piece, axes, turn, v

PLATE, PANEL, DEEP = (126, 126, 128), (98, 98, 103), (50, 51, 56)  # steel without any blue in it
EDGE, BLACK = (160, 160, 158), (18, 19, 22)
TILE, TILE2 = (188, 182, 168), (166, 160, 148)  # the second colour: pale tiles that stand the heat, above the heads of the bodies
WIRE = (150, 118, 72)  # the windings of the coils
TOP, SEAM = (142, 144, 144), (112, 114, 116)  # what lies on the decks; the deck itself is paler and shows as a rim (ArenaLook.Deck)
GLASS, LAMP, CORE = (132, 150, 146), (238, 240, 232), (206, 234, 212)
HOLO = (128, 176, 146)  # light in the air over the consoles, dim
GLIMMER = (0, 120, 70)  # a coil under load: full colour and little of it, because pale Neon is white in the game
LID = (70, 72, 78)  # a hatch: darker than any deck, paler than the depth
RIM = 0.8  # studs of pale deck that stay free along every drop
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
    p.box("Crown", (SIDE + 2, 6, DEPTH), (0, HIGH - 0.5, DEPTH / 2), DEEP, "Metal")  # up to the roof, so that no sky shows
    for k, y in enumerate((-14, -30)):
        p.box(f"Ring{k + 1}", (SIDE, 1.6, 1.6), (0, y, -0.3), PANEL, "Metal", **FLAT)


def _tiles(p, *fields):
    """Pale tiles on the face of a side, two rows with a joint. fields: (x, width)."""
    for k, (x, wide) in enumerate(fields):
        p.box(f"Tile{k + 1}", (wide, 5.4, 0.3), (x, 11.2, -0.1), TILE)
        p.box(f"TileHigh{k + 1}", (wide, 4.6, 0.3), (x, 17, -0.1), TILE2)


def shaft_landing():
    p = Piece("ShaftLanding", "A side of the shaft for a gate and a door on either side of it.")
    _shaft(p, ((-15.5, 6, 9), (0, 16, 19), (15.5, 6, 9)))
    _tiles(p, (-15.4, 10), (15.4, 10))
    p.finish()


def shaft_side():
    p = Piece("ShaftSide", "A side of the shaft with room for one gate.")
    _shaft(p, ((0, 16, 19),))
    _tiles(p, (-15.4, 10), (15.4, 10))
    p.finish()


def shaft_glass():
    p = Piece("ShaftGlass", "A side of the shaft with a long window of thick glass; behind it generators.")
    p.box("WallLow", (SIDE, 5, DEPTH), (0, 0, DEPTH / 2), PANEL, "Metal", solid=True)
    p.box("WallHigh", (SIDE, 13, DEPTH), (0, 17, DEPTH / 2), PANEL, "Metal", solid=True)
    p.box("Below", (SIDE, LOW, DEPTH), (0, -LOW, DEPTH / 2), DEEP, "Metal", solid=True)
    p.box("Rib", (3, HIGH + LOW, 2.4), (SIDE / 2, -LOW, 0.2), PLATE, "Metal")
    p.box("Girder", (SIDE, 2, 1.8), (0, 22.4, -0.4), PLATE, "Metal")
    p.box("Crown", (SIDE + 2, 6, DEPTH), (0, HIGH - 0.5, DEPTH / 2), DEEP, "Metal")
    p.box("Sill", (SIDE - 3, 0.9, 1.6), (0, 4.6, -0.2), EDGE, "Metal")
    p.box("Tiles", (SIDE - 5, 3.8, 0.3), (0, 18, -0.1), TILE)
    for k, x in enumerate((-13.5, -4.5, 4.5, 13.5)):
        p.box(f"Mullion{k + 1}", (1, 12, 1.4), (x, 5, 0.6), PLATE, "Metal")
    p.box("RoomBack", (SIDE, 16, 1), (0, 3, 16), BLACK)
    p.box("RoomFloor", (SIDE, 1, 12), (0, 4, 10), DEEP)
    p.box("RoomRoof", (SIDE, 1, 12), (0, 17, 10), BLACK)
    for side in (-1, 1):  # or the sky shows between two windows
        p.box("RoomSide", (1, 14, 16.4), (side * (SIDE / 2 - 0.5), 4, 8.5), BLACK)
    for k, x in enumerate((-13, 0, 13)):
        p.post(f"Coil{k + 1}", (6.4, 8), (x, 5, 10), WIRE, "Metal")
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
        if k % 2:
            p.points[f"Lamp{k + 1}"] = tuple(around @ v(0, HIGH - 1, 27))
    p.finish()


def blast_door():
    p = Piece("BlastDoor", "A gate 16 wide, 19 high in a side of the shaft: jaws. The upper half goes up into the wall and the "
                           "lower one down into it; to the sides there is no room, because the small doors are there.")
    for side in (-1, 1):
        p.box("Jamb" + ("Left" if side < 0 else "Right"), (1.6, 20.2, 1.8), (side * 8.6, 0, -0.4), PLATE, "Metal")
    p.box("Head", (18.8, 1.8, 2), (0, 19, -0.4), PLATE, "Metal")
    p.box("Lamp", (6, 0.4, 0.4), (0, 18.6, -1.2), LAMP, "Neon")
    p.box("Sill", (16, 0.2, 4), (0, -0.14, 2), PANEL, "Metal", **FLAT)
    # The upper half has a tooth that stands in a gap of the lower one.
    p.box("UpperPlate", (16, 8.5, 1), (0, 10.5, 1.4), PANEL, "Metal", group="Upper")
    p.box("UpperTooth", (5, 2.1, 1), (0, 8.5, 1.4), PANEL, "Metal", group="Upper")
    p.box("UpperEdge", (5, 0.7, 1.5), (0, 8.5, 1.4), EDGE, "Metal", group="Upper")
    p.box("LowerPlate", (16, 8.5, 1), (0, 0, 1.4), PANEL, "Metal", group="Lower")
    for name, side in (("Left", -1), ("Right", 1)):
        p.box("LowerJaw" + name, (5.5, 2.1, 1), (side * 5.25, 8.4, 1.4), PANEL, "Metal", group="Lower")
        p.box("LowerEdge" + name, (5.5, 0.7, 1.5), (side * 5.25, 9.8, 1.4), EDGE, "Metal", group="Lower")
        # The braces lie wholly inside the outline of their half: whatever sticks out of it comes out of the wall as well.
        p.box("UpperBrace" + name, (1.2, 8.2, 1.4), (side * 4.6, 14.7, 1.4), PLATE, "Metal", rotation=turn("Z", side * -30), group="Upper")
        p.box("LowerBrace" + name, (1.2, 8.2, 1.4), (side * 4.6, 4.7, 1.4), PLATE, "Metal", rotation=turn("Z", side * 30), group="Lower")
    p.moves["Upper"] = {"by": (0, 10.5, 0)}
    p.moves["Lower"] = {"by": (0, -12.6, 0)}  # farther than it needs: bodies pass before the way is done (GateMotion.PASS)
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


def _top(p, name, x, z, wide, long, open_x=False, open_z=False, lift=0.0):
    """The plate on a slab of the ground: it leaves RIM free along the edges, and where a way goes on (open_x, open_z) it reaches over the
    rim of what lies there. So a pale line runs along every drop and nowhere else."""
    size = (wide + (2.4 * RIM if open_x else -2 * RIM), 0.2, long + (2.4 * RIM if open_z else -2 * RIM))
    p.box(name, size, (x, -0.16 + lift, z), TOP, **FLAT)  # its face 0.04 above the ground, under the signs of danger


def _ways(p, north, aside, east):
    """What NexusGround.with lays: the landings, and the bridges from them and from the two other gates."""
    for side in (-1, 1):
        name = "North" if side < 0 else "South"
        p.box("Landing" + name, (44 - 2 * RIM, 0.2, 10 - RIM), (0, -0.16, side * (49 + RIM / 2)), TOP, **FLAT)
        for x in (0,) if aside == 0 else (-aside, aside):
            _top(p, "Way" + name, x, side * (north + 44) / 2, 10 if aside == 0 else 8, 44 - north, open_z=True, lift=0.01)
        _top(p, "Way" + ("West" if side < 0 else "East"), side * (east + 54) / 2, 0, 54 - east, 10, open_x=True, lift=0.01)


def core_deck():
    p = Piece("CoreDeck", "The Core: the plates on a deck 60 across, its seams, and the girders that carry it.")
    for k in range(4):  # four plates across each other make the octagon
        p.box(f"Top{k + 1}", (2 * (30 - RIM) * math.tan(math.pi / 8), 0.2, 2 * (30 - RIM)), (0, -0.068 + 0.003 * k, 0), TOP, rotation=turn("Y", 45 * k + 0.0001), **FLAT)
        p.box(f"Seam{k + 1}", (0.4, 0.2, 2 * (30 - RIM)), (0, -0.055, 0), SEAM, rotation=turn("Y", 45 * k + 22.5), **FLAT)
        p.box(f"Strut{k + 1}", (2, 2, 90), (0, -5.6, 0), DEEP, "Metal", rotation=turn("Y", 45 * k + 22.5), **FLAT)
    for k in range(8):
        around = turn("Y", 45 * k)
        p.box(f"Skirt{k + 1}", (24.9, 3, 1), tuple(around @ v(0, -4.6, 29)), PANEL, "Metal", rotation=around, **FLAT)
    _ways(p, 30, 0, 30)
    p.finish()


def twin_deck():
    p = Piece("TwinDeck", "Twin Decks: the plates on the two decks and the three bridges, their seams, the girders below.")
    for side in (-1, 1):
        name = "West" if side < 0 else "East"
        _top(p, "Top" + name, side * 25, 0, 34, 56)
        for k, z in enumerate((-13.5, 13.5)):
            p.box(f"Seam{name}{k + 1}", (34 - 2 * RIM, 0.2, 0.4), (side * 25, -0.15, z), SEAM, **FLAT)
        p.box("SeamLong" + name, (0.4, 0.2, 27), (side * 25, -0.15, 0), SEAM, **FLAT)
        p.box("Hatch" + name, (6, 0.2, 6), (side * 34, -0.151, side * -6), PLATE, "Metal", **FLAT)
        for k, z in enumerate((-20, 20)):
            p.box(f"Girder{name}{k + 1}", (54, 2.6, 2.4), (side * 27, -5.6, z), DEEP, "Metal", **FLAT)
    _top(p, "Bridge", 0, 0, 16, 10, open_x=True, lift=0.01)
    for k, z in enumerate((-21.5, 21.5)):
        _top(p, f"Narrow{k + 1}", 0, z, 16, 5, open_x=True, lift=0.01)
    _ways(p, 28, 18, 42)
    p.finish()


def grid_deck():
    p = Piece("GridDeck", "The Grid: the plates on its nine decks and the bridges between them, and the girders below.")
    pitch, plate = 23, 17
    for i in range(-1, 2):
        for k in range(-1, 2):
            _top(p, f"Top{3 * i + k + 5}", i * pitch, k * pitch, plate, plate)
            if k < 1:
                _top(p, "BridgeLong", i * pitch, (k + 0.5) * pitch, 8, pitch - plate, open_z=True, lift=0.01)
                _top(p, "BridgeWide", (k + 0.5) * pitch, i * pitch, pitch - plate, 8, open_x=True, lift=0.01)
        p.box(f"Girder{i + 2}", (108, 2.4, 2.4), (0, -6, i * pitch), DEEP, "Metal", **FLAT)
    _ways(p, 31.5, 0, 31.5)
    p.finish()


def grid_lid():
    p = Piece("GridLid", "A hatch over one of the four holes in the Grid, a cross 15 by 15 with arms 6 wide: two leaves of dark steel, ribbed, in a frame.")
    for k, (wide, long) in enumerate(((6, 15), (15, 6))):  # the frame is what shows of the lower plate; a hair lower, so that the two do not flicker
        p.box(f"Frame{k + 1}", (wide, 0.2, long), (0, -0.17 - 0.01 * k, 0), PLATE, "Metal", **FLAT)
        p.box(f"Leaf{k + 1}", (wide - 1.2, 0.2, long - 1.2), (0, -0.13 - 0.01 * k, 0), LID, "Metal", **FLAT)
    for k in range(4):
        around = turn("Y", 90 * k)
        for i, z in enumerate((-3.4, -5.4)):
            p.box(f"Rib{2 * k + i + 1}", (4.8, 0.2, 0.7), tuple(around @ v(0, 0.03, z)), PANEL, "Metal", rotation=around, **FLAT)
    p.box("Seam", (0.3, 0.2, 5.8), (0, -0.11, 0), BLACK, **FLAT)
    p.box("Lock", (2.2, 0.2, 2.2), (0, 0.02, 0), PLATE, "Metal", rotation=turn("Y", 45), **FLAT)
    p.finish()


def core():
    p = Piece("Core", "What the facility is there for: a column 13 across from the depth to the roof, open at the height of the eyes.")
    p.post("Below", (13, 50), (0, -50, 0), PANEL, "Metal")
    p.post("Foot", (14.4, 1.6), (0, 0, 0), PLATE, "Metal")
    p.post("Base", (12.6, 3.4), (0, 1.6, 0), PANEL, "Metal")
    p.post("Light", (7, 9), (0, 5, 0), CORE, "Neon")
    p.post("Ceiling", (12.6, 17), (0, 14, 0), PANEL, "Metal")
    p.post("Collar", (14, 1.6), (0, 14, 0), PLATE, "Metal")
    p.post("Winding", (13.2, 1.8), (0, 17, 0), WIRE, "Metal")
    p.points["Shine"] = (0, 9.5, 0)
    for k in range(8):
        around = turn("Y", 45 * k + 22.5)
        p.box(f"Cage{k + 1}", (1.5, 9.4, 1.5), tuple(around @ v(0, 9.5, -5.3)), PLATE, "Metal", rotation=around)
    p.body = ((12.6, 31, 12.6), (0, 15.5, 0))
    p.finish()


def generator():
    p = Piece("Generator", "9 wide, 7 high, 5 deep.")
    p.box("Base", (9.4, 1, 5.4), (0, 0, 0), DEEP, "Metal")
    p.box("Housing", (8.6, 5, 4.6), (0, 1, 0), TILE2)
    p.box("Top", (7.4, 1, 3.8), (0, 6, 0), PLATE, "Metal")
    p.box("Winding", (8.8, 1.2, 4.8), (0, 2.6, 0), WIRE, "Metal")
    for k, x in enumerate((-2.8, 0, 2.8)):
        p.box(f"Fin{k + 1}", (0.8, 4.6, 5), (x, 1.2, 0), PLATE, "Metal")
    p.box("Gauge", (3, 0.3, 0.2), (0, 5.4, -2.36), LAMP, "Neon")
    p.body = ((9, 7, 5), (0, 3.5, 0))
    p.finish()


def pylon():
    p = Piece("Pylon", "A coil on its own foot, 5.6 wide and deep, 11.2 high: breaks a line of sight in the middle of a deck, and one goes round it.")
    p.box("Base", (5.6, 1.1, 5.6), (0, 0, 0), DEEP, "Metal")
    p.post("Winding", (4.7, 7.4), (0, 1.1, 0), WIRE, "Metal")
    p.post("Insulator", (5.1, 1.5), (0, 4, 0), TILE2)
    for k, way in enumerate((45, -45)):  # they reach into the corners of the body, so that nobody runs into air there
        p.box(f"Fin{k + 1}", (6.7, 7.4 - 0.02 * k, 0.8), (0, 4.8, 0), PLATE, "Metal", rotation=turn("Y", way))
    p.box("Shoulder", (5.2, 0.8, 5.2), (0, 8.5, 0), PLATE, "Metal")
    p.post("Coil", (2.7, 1.1), (0, 9.3, 0), GLIMMER, "Neon", group="Coil", **FLAT)
    p.box("Cap", (3.6, 0.8, 3.6), (0, 10.4, 0), DEEP, "Metal")
    p.body = ((4.9, 11.2, 4.9), (0, 5.6, 0))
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
    p = Piece("Console", "5 wide, 3.8 high: enough to duck behind and to look over. A small model of three decks floats over it.")
    p.box("Foot", (5, 2.6, 2), (0, 0, 0.2), PANEL, "Metal")
    p.box("Desk", (5.4, 0.7, 2.8), (0, 2.9, 0), PLATE, "Metal", rotation=turn("X", -16))
    p.box("Screen", (4, 0.12, 1.6), (0, 3.32, -0.1), (70, 96, 108), "Glass", rotation=turn("X", -16))
    for k, (y, w, r) in enumerate(((4.4, 1.9, 0), (4.95, 1.5, 22), (5.5, 1, 45))):
        p.box(f"Holo{k + 1}", (w, 0.08, w), (0, y, 0), HOLO, "Neon", rotation=turn("Y", r + 0.0001), **FLAT)
    p.box("HoloAxis", (0.08, 1.9, 0.08), (0, 4, 0), HOLO, "Neon", **FLAT)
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


PIECES = (shaft_landing, shaft_side, shaft_glass, shaft_ends, blast_door, shaft_door, core_deck, twin_deck, grid_deck, grid_lid, core, generator, pylon, glass_screen, console,
          electric_floor, barrier, sweep)
