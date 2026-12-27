"""The Wasteland: a basin of scorched rock in which a fortress has died. No right angles, ash on everything, iron that has burned. Fire is
yellow-white here as everywhere: orange belongs to wounds."""
import math

from .kit import FRONT, Piece, axes, turn, v

ROCK, DARK, PALE = (100, 86, 80), (70, 60, 60), (158, 144, 128)  # rock that has been in a fire; pale where ash lies on it
ASH, CRUST = (142, 124, 110), (84, 70, 66)
STONE, SEAM, SOOT = (164, 148, 126), (112, 98, 86), (56, 48, 48)  # the fortress: bone-coloured, black from below
IRON, BURNT, BLACK = (72, 70, 76), (108, 74, 62), (28, 24, 27)  # iron, and iron that has rusted
EMBER, SLAG = (255, 232, 150), (255, 190, 110)  # slag: as far from a wound as from the yellow of danger (CIEDE2000 26 and 21). It glows only where nobody can stand: on the ground a glow would speak of danger
FLAT = dict(shadow=False)


def cliff():
    p = Piece("Cliff", "Rock 22 wide, 24 high, its face at z = 0; stands beside others at any angle.")
    p.box("Body", (22, 24, 7), (0, -1, 3.9), ROCK, "Slate", solid=True)
    for k, (w, h, d, x, y, z, r, paint) in enumerate((
            (8, 15, 5, -7, 6, 2.2, 7, DARK), (9, 11, 6, 3.4, 4, 2.6, -9, ROCK), (6, 19, 5, 9, 9, 2.4, 5, DARK),
            (11, 6, 6, -4, 22.6, 5, 8, ROCK), (9, 8, 6, 7, 23, 5.4, -11, DARK), (9, 1.4, 5.4, -4.6, 25.6, 4.8, 8, PALE))):
        p.box(f"Crag{k + 1}", (w, h, d), (x, y, z), paint, "Slate", rotation=turn("Y", r * 1.4) @ turn("Z", r))
    p.slope("ScreeA", (10, 6, 3.4), (-5, -0.6, -0.7), CRUST, "Slate")  # what has come down lies at the foot
    p.slope("ScreeB", (7, 3.6, 2.8), (6.4, -0.6, -0.5), DARK, "Slate")
    p.finish()


def fort_wall():
    p = Piece("FortWall", "What is left of a wall of the fortress: 22 wide, 17 high at one end, 10 at the other.")
    p.box("Body", (22, 10, 5), (0, 0, 2.5), STONE, "Slate", solid=True)
    p.box("High", (12, 7, 5), (-5, 10, 2.5), STONE, "Slate", solid=True)
    p.box("Merlon", (4, 3, 5), (-9, 17, 2.5), STONE, "Slate")
    p.box("Foot", (22, 2.6, 0.8), (0, 0, -0.2), SOOT, "Slate")
    p.box("Course", (22, 0.3, 0.2), (0, 6.4, 0), SEAM)
    for k, (x, w, h, r) in enumerate(((-6, 6, 5, 6), (4.6, 7, 3.6, -8))):  # how high the fire stood
        p.box(f"Soot{k + 1}", (w, h, 0.2), (x, 2.4 + h / 2, -0.02), SOOT, "Slate", rotation=turn("Z", r))
    for k, x in enumerate((-8, -2.6)):
        p.box(f"Slit{k + 1}", (0.9, 3.4, 0.2), (x, 10.6, -0.04), BLACK)
    p.box("Break", (6, 4, 4.4), (3.4, 11, 2.5), STONE, "Slate", rotation=turn("Z", 24))
    p.box("Beam", (1, 8, 1), (6, 12.2, 1.4), SOOT, "Wood", rotation=turn("Z", -28))
    p.finish()


def fort_gate():
    p = Piece("FortGate", "The gate of the dead fortress, 15 wide, 19 high. Grille sinks into the ground: above the lintel nothing is left that could hold it.")
    for side in (-1, 1):
        p.box("Pier" + ("Left" if side < 0 else "Right"), (6, 25 if side < 0 else 21, 7), (side * 10.6, 0, 3), STONE, "Slate", solid=True)
        p.box("PierFoot", (7, 3, 1), (side * 10.8, 0, -0.6), SOOT, "Slate")
        p.box("PierSoot", (5, 5.4, 0.2), (side * 10.4, 5.2, -0.52), SOOT, "Slate", rotation=turn("Z", side * 7))
        p.box("PierBand", (6.3, 1, 7.3), (side * 10.6, 14, 3), BURNT, "Metal")
    p.box("Lintel", (16, 3, 6), (0, 19, 3), STONE, "Slate", solid=True)
    p.box("Crack", (5, 3, 5.4), (5, 21.6, 3), STONE, "Slate", rotation=turn("Z", 12))
    p.box("Sill", (15.4, 0.2, 6), (0, -0.14, 2.6), SEAM, **FLAT)
    for k, x in enumerate((-6, -3, 0, 3, 6)):
        p.box(f"Bar{k + 1}", (0.8, 19, 0.8), (x, 0, 1.4), IRON, "Metal", group="Grille")
    for k, y in enumerate((3, 9, 15)):
        p.box(f"Rail{k + 1}", (15, 0.9, 1), (0, y, 1.4), IRON, "Metal", group="Grille")
    p.moves["Grille"] = {"by": (0, -25, 0)}  # farther than it needs: bodies pass before the way is done (GateMotion.PASS)
    p.finish()


def cleft():
    p = Piece("Cleft", "A cleft in the rock, 6 wide, 9 high, shut with an iron plate that falls inwards out of the way.")
    for side in (-1, 1):
        p.box("Rock" + ("Left" if side < 0 else "Right"), (8, 24, 7), (side * 7, -1, 3.9), ROCK, "Slate", solid=True)
    p.box("RockTop", (6.4, 14.4, 7), (0, 9, 3.9), DARK, "Slate", solid=True)
    p.box("CragLeft", (5, 13, 4), (-5.6, 5.4, 1.4), DARK, "Slate", rotation=turn("Z", -9))
    p.box("CragRight", (5, 12, 4), (5.8, 5, 1.6), CRUST, "Slate", rotation=turn("Z", 11))
    p.box("CragTop", (9, 4, 4), (0, 12.4, 1.4), ROCK, "Slate", rotation=turn("Z", 6))
    p.box("Plate", (6, 9, 0.6), (0, 0, 1.4), IRON, "Metal", group="Leaf")
    p.box("PlateBar", (6, 0.9, 1), (0, 6, 1.4), BURNT, "Metal", group="Leaf")
    p.moves["Leaf"] = {"by": (0, -11, 0)}
    p.finish()


def ash_floor():
    p = Piece("AshFloor", "Ash in large quiet shapes on the burnt earth, and where something has burned for long.")
    for k, (w, d, x, z, r) in enumerate(((44, 26, -14, 12, 18), (38, 30, 17, -4, -31), (30, 20, -10, -26, 8), (26, 18, 22, 27, 40))):
        p.box(f"Ash{k + 1}", (w, 0.2, d), (x, -0.085 + 0.007 * k, z), ASH, "Sand", rotation=turn("Y", r), **FLAT)
    for k, (w, d, x, z, r) in enumerate(((13, 9, -36, -4, 24), (11, 14, 38, 8, -12), (15, 8, 6, -40, 15), (10, 8, -20, 36, 50))):
        p.box(f"Burn{k + 1}", (w, 0.2, d), (x, -0.057 + 0.003 * k, z), CRUST, "Slate", rotation=turn("Y", r), **FLAT)
    p.finish()


def skyline():
    p = Piece("Skyline", "What stands behind the rock: two dead towers, a bridge that ends in the air, a chimney. Nobody gets there. Looks only.")
    for name, (x, z), h, r in (("West", (-92, -40), 50, 20), ("North", (44, -96), 58, -12)):
        around = turn("Y", r)
        p.box("Tower" + name, (15, h, 15), (x, h / 2, z), SEAM, "Slate", rotation=around, **FLAT)
        for k, (dx, dz, w, t) in enumerate(((-4, 0, 7, 11), (4.6, -4, 5, 5))):
            p.box(f"Torn{name}{k + 1}", (w, t, 14 - 6 * k), tuple(v(x, h + t / 2 - 0.4, z) + around @ v(dx, 0, dz)), SEAM, "Slate", rotation=around @ turn("Z", 4 - 9 * k), **FLAT)
        p.box("Window" + name, (3, 7, 0.4), tuple(v(x, h - 9, z) + around @ v(2, 0, 7.7)), BLACK, rotation=around, **FLAT)
    # the bridge: from the north tower to the east, two piers, and the middle is gone
    for k, (x, z, long, tilt) in enumerate(((66, -84, 30, 0), (102, -50, 26, -9))):
        way = turn("Y", -44)
        p.box(f"Way{k + 1}", (long, 4, 8), (x, 44 - 2 * k, z), SEAM, "Slate", rotation=way @ turn("Z", tilt), **FLAT)
        p.box(f"Pier{k + 1}", (7, 44, 8), (x + (4 if k else -2), 21, z + (4 if k else -2)), SEAM, "Slate", rotation=way, **FLAT)
    p.box("Hanging", (9, 3, 6), (80, 38, -71), SEAM, "Slate", rotation=turn("Y", -44) @ turn("Z", -52), **FLAT)
    p.post("Chimney", (8, 56), (88, 0, 40), DARK, "Slate", **FLAT)
    p.post("ChimneyRing", (9.4, 2), (88, 48, 40), BURNT, "Metal", **FLAT)
    p.points["SmokeFar"] = (88, 56, 40)
    p.finish()


def slag_fall():
    p = Piece("SlagFall", "Slag that runs down the rock into a pool at its foot, 3 studs deep before the wall: behind the edge where nobody gets.")
    p.box("Notch", (9, 5, 5), (0, 16, 2), SOOT, "Slate", rotation=turn("Z", 4))
    p.box("Stream", (1.7, 8, 0.6), (0.9, 13.4, -1.3), SLAG, "Neon", rotation=turn("Z", 4) @ turn("X", 3), **FLAT)
    p.box("StreamSide", (0.8, 5.6, 0.6), (-1.2, 8.4, -1.4), SLAG, "Neon", rotation=turn("Z", -7), **FLAT)
    p.box("StreamLow", (2.6, 9.6, 0.6), (0.2, 5, -1.7), SLAG, "Neon", rotation=turn("Z", -5) @ turn("X", 6), **FLAT)
    for k, (x, y, w, h, r) in enumerate(((-0.4, 11, 1.6, 2.6, 16), (1.5, 7, 1.5, 3, -12), (-0.8, 4, 1.3, 2, 30))):  # where it has set
        p.box(f"Set{k + 1}", (w, h, 1), (x, y, -1.6 - 0.1 * k), BLACK, "Slate", rotation=turn("Z", r), **FLAT)
    for side, x, h, r in ((-1, -2.8, 15, -4), (1, 3, 13, 5)):
        p.box("Bank" + ("Left" if side < 0 else "Right"), (3, h, 2.4), (x, h / 2 - 0.6, -0.9), SOOT, "Slate", rotation=turn("Z", r))
    p.box("Pool", (11, 0.5, 2.8), (0, 0, -1.4), SLAG, "Neon", **FLAT)
    for k, (x, z, w, r) in enumerate(((-3.6, -1.8, 3, 20), (2.6, -1.2, 2.4, -30), (4.6, -2, 1.8, 10))):
        p.box(f"Crust{k + 1}", (w, 0.3, w * 0.6), (x, 0.56, z), BLACK, "Slate", rotation=turn("Y", r), **FLAT)
    p.box("Curb", (12, 1.1, 0.7), (0, 0, -2.7), SOOT, "Slate")
    p.points["Glow"] = (0, 4, -4)
    p.finish()


def crater_rim():
    p = Piece("CraterRim", "The torn edge of a crater 48 across.")
    for k in range(8):
        around = turn("Y", 45 * k + 22.5 + (5 if k % 2 else -4))
        p.box(f"Rim{k + 1}", (10 + k % 3 * 2, 1.2, 2.6), tuple(around @ v(0, -0.45, 26.2)), DARK, "Slate", rotation=around @ turn("Z", 4 if k % 2 else -5))
    p.finish()


def broken_wall():
    p = Piece("BrokenWall", "A piece of the wall that crossed the basin: 13 long, 8 high.")
    p.box("Low", (13, 4.4, 3), (0, 0, 0), STONE, "Slate")
    p.box("High", (7, 3.8, 3), (-2.8, 4.4, 0), STONE, "Slate")
    p.box("Foot", (13.6, 1.2, 3.8), (0, 0, 0), SOOT, "Slate")
    p.box("Slip", (3, 2.4, 2.8), (3.2, 5, 0.1), STONE, "Slate", rotation=turn("Z", 18))
    p.box("Fallen", (2.6, 1.8, 2.2), (5, 0.8, -2.4), STONE, "Slate", rotation=turn("Y", 30))
    p.body = ((13, 7, 3.2), (0, 3.5, 0))
    p.finish()


def boulder():
    p = Piece("Boulder", "8 across, 6 high.")
    p.box("Core", (7, 5.4, 6), (0, 2.4, 0), ROCK, "Slate", rotation=turn("Y", 24) @ turn("Z", 9))
    p.box("Side", (5, 4, 5), (2, 1.6, -1), DARK, "Slate", rotation=turn("Y", -28) @ turn("X", 12))
    p.box("Cap", (4.6, 1.6, 4), (-0.8, 5, 0.6), PALE, "Slate", rotation=turn("Y", 40) @ turn("Z", 7))
    p.body = ((7.4, 5.6, 6.4), (0, 2.8, 0))
    p.finish()


def wreck():
    p = Piece("Wreck", "A burned siege engine, 12 long, 7 high.")
    p.box("Bed", (12, 1.4, 5), (0, 1.8, 0), BURNT, "Metal", rotation=turn("Z", 6))
    p.box("Boiler", (6, 4.4, 4.6), (-2, 3, 0), IRON, "Metal", rotation=turn("Z", 6))
    p.post("Stack", (1.7, 3.6), (-3.7, 8.2, 0.4), BURNT, "Metal", rotation=turn("Z", 16))
    p.post("StackRim", (2.3, 0.7), (-4.2, 9.9, 0.4), IRON, "Metal", rotation=turn("Z", 16))
    for k, (x, z) in enumerate(((-4, -2.9), (4, -2.9), (4, 2.9))):
        p.cylinder(f"Wheel{k + 1}", 0.9, 4, (x, 1.8, z), BURNT, "Metal", FRONT)
    p.box("Arm", (6, 0.9, 0.9), (2.9, 4, 0.6), IRON, "Metal", rotation=turn("Z", -22))
    p.points["Smoke"] = (-4.2, 9.6, 0.4)
    p.body = ((12, 6, 6), (0, 3, 0))
    p.finish()


def siege_engine():
    p = Piece("SiegeEngine", "The engine that still stands: 16 wide, 16 high, loaded, on the stump of a bastion. It throws towards -Z: Arm and Load turn about Axle, and "
              "where Load has gone up it lets go. Seen from below and afar; nobody gets to it.")
    # The arm across the bed: the weight hangs high in front, the cup lies low behind, so that the arm comes up over the frame when it throws.
    axle, slant, long, short = v(2.4, 11.4, 0), 36, 10.6, 4
    lie = turn("X", slant)

    def on(along, up=0.0, aside=0.0):
        """A place on the arm: studs from the axle towards the cup, above the beam, to the side."""
        return tuple(axle + lie @ v(aside, up, along))
    p.box("Beam", (1.3, 1.5, long + short), on((long - short) / 2), SOOT, "Wood", rotation=lie, group="Arm")
    for k, along in enumerate((3.4, 7)):
        p.box(f"Band{k + 1}", (1.6, 1.8, 0.7), on(along), IRON, "Metal", rotation=lie, group="Arm")
    p.box("Cup", (4, 0.8, 4), on(long - 1, 1), IRON, "Metal", rotation=lie, group="Arm")
    p.box("CupEnd", (4.2, 1.9, 0.7), on(long + 1.1, 1.6), IRON, "Metal", rotation=lie, group="Arm")
    p.box("Weight", (4.5, 4.4, 3.6), on(-short - 0.4), BURNT, "Metal", rotation=lie, group="Arm")
    p.box("WeightStrap", (4.8, 1, 3.9), on(-short - 0.4, 0.6), IRON, "Metal", rotation=lie, group="Arm")
    p.box("Stone", (4, 3.7, 3.8), on(long - 1, 3.2), STONE, "Slate", rotation=lie @ turn("Y", 24), group="Load")
    p.box("StoneCorner", (3.1, 4.3, 3.1), on(long - 1, 3.25), PALE, "Slate", rotation=lie @ turn("Y", 60) @ turn("Z", 14), group="Load")
    p.moves = {group: {"about": tuple(axle), "axis": (1, 0, 0), "turn": -128} for group in ("Arm", "Load")}
    # The frame that carries it, and the bed on its wheels.
    p.box("Bed", (16, 1.5, 6.4), (0, 2.2, 0), BURNT, "Metal")
    p.box("Sill", (8.6, 0.9, 10), (2.4, 3, 0), SOOT, "Wood")
    p.cylinder("Axle", 8.2, 1.2, tuple(axle), IRON, "Metal", axes())
    for k, x in enumerate((-0.8, 5.6)):
        for j, way in enumerate((-1, 1)):
            p.box(f"Leg{2 * k + j + 1}", (1, 10.2, 1.2), (x + 0.02 * way, 7.7, way * 2), SOOT, "Wood", rotation=turn("X", -way * 23))
        p.box(f"Head{k + 1}", (1.5, 2.8, 1.9), (x, 10.6, 0), IRON, "Metal")
    p.box("Brace", (0.9, 8, 0.9), (7, 6.6, 0), SOOT, "Wood", rotation=turn("Z", 24))
    for k, (x, z) in enumerate(((-6, -3.7), (0.4, -3.7), (6.2, -3.7), (-6, 3.7), (6.2, 3.7))):
        p.cylinder(f"Wheel{k + 1}", 0.9, 4.4, (x, 2.1, z), BURNT, "Metal", FRONT)
        if z < 0:
            p.cylinder(f"Hub{k + 1}", 0.5, 1.5, (x, 2.1, z - 0.5), IRON, "Metal", FRONT)
    # Under steam: the boiler, its stack, and the fire, which nobody can stand beside.
    p.post("Boiler", (5, 6.6), (-5.2, 3.6, 0), IRON, "Metal")
    p.post("Dome", (3.6, 1.2), (-5.2, 10.1, 0), BURNT, "Metal")
    p.post("Hoop", (5.4, 0.8), (-5.2, 8.2, 0), BURNT, "Metal")
    p.post("Stack", (1.7, 4.6), (-5.7, 13, 0.3), BURNT, "Metal", rotation=turn("Z", 7))
    p.post("StackRim", (2.5, 0.8), (-6, 15.3, 0.3), IRON, "Metal", rotation=turn("Z", 7))
    p.box("Mouth", (2.6, 2.2, 0.8), (-5.2, 4.6, -2.3), BLACK, "Metal")
    p.box("Fire", (1.9, 1.4, 0.3), (-5.2, 5, -2.65), EMBER, "Neon", **FLAT)
    p.box("Grate", (0.3, 1.8, 0.3), (-5, 4.8, -2.8), BLACK, "Metal")
    # What is left of a bastion under it. The walls before it hide the foot.
    p.box("Stump", (20, 21, 15), (0, -21, 0.5), STONE, "Slate")
    p.box("Course", (20.6, 1.2, 15.6), (0, -3.6, 0.5), SEAM, "Slate")
    p.box("Merlon", (3.6, 2.6, 2.6), (-8, 0, -5.4), STONE, "Slate")
    p.box("Torn", (6, 5, 6), (8.4, -4.6, -5.6), STONE, "Slate", rotation=turn("Y", 12) @ turn("Z", -34))
    p.box("Soot", (8, 7, 0.3), (-2.4, -6.6, -7.05), SOOT, "Slate", rotation=turn("Z", 7))
    p.points["Axle"] = tuple(axle)
    p.points["Load"] = on(long - 1, 3.2)
    p.points["Smoke"] = (-6.1, 15.9, 0.3)
    p.finish()


def furnace():
    p = Piece("Furnace", "A blast furnace, 14 across, 20 high; its last charge still glows in the mouth.")
    p.post("Base", (14, 3), (0, 0, 0), SEAM, "Slate")
    p.post("Belly", (12, 9), (0, 3, 0), IRON, "Metal")
    p.post("Neck", (8, 7), (0, 12, 0), BURNT, "Metal")
    for k, y in enumerate((4.6, 10.6)):
        p.post(f"Hoop{k + 1}", (12.8, 0.9), (0, y, 0), BURNT, "Metal")
    p.box("Mouth", (4.4, 4, 1.4), (0, 2.6, -6), BLACK)
    p.box("Charge", (3.4, 2.4, 0.3), (0, 2.9, -6.7), SLAG, "Neon", **FLAT)
    p.box("Grate", (0.5, 3.4, 0.4), (0.7, 2.7, -6.9), BLACK, "Metal")
    p.box("Lip", (5.6, 1, 2.6), (0, 1.8, -6.6), IRON, "Metal")
    p.cylinder("Pipe", 9, 2, (6.4, 13, 0), IRON, "Metal", axes())
    p.points["Glow"] = (0, 4, -8.4)
    p.points["Smoke"] = (0, 19.2, 0)
    p.body = ((12.4, 19, 12.4), (0, 9.5, 0))
    p.finish()


def tower_lying():
    p = Piece("TowerLying", "A stretch of the fallen tower, 18 long, 9.5 high: nobody looks over it.")
    along = axes()
    p.cylinder("Shell", 17, 9.6, (0, 4, 0), STONE, "Slate", along)
    for k, x in enumerate((-6.5, 0.5, 6.5)):
        p.cylinder(f"Ring{k + 1}", 1, 10.1, (x, 4, 0), SEAM, "Slate", along)
    p.cylinder("Hollow", 0.3, 7.4, (8.5, 4, 0), BLACK, "SmoothPlastic", along)
    p.box("ChunkA", (3, 2.2, 2.6), (7.6, 0.8, -4.6), STONE, "Slate", rotation=turn("Y", 30))
    p.box("ChunkB", (2.4, 1.6, 2), (-7.8, 0.6, 4.4), STONE, "Slate", rotation=turn("Y", -20))
    p.body = ((17.6, 8.8, 8.6), (0, 4.4, 0))
    p.finish()


def tower_foot():
    p = Piece("TowerFoot", "Where the tower stood: a stump 15 across, 9 high, torn open.")
    p.post("Shell", (15, 7), (0, 0, 0), STONE, "Slate")
    p.post("Foot", (16.4, 1.6), (0, 0, 0), SOOT, "Slate")
    p.post("Hollow", (11.6, 0.3), (0, 6.9, 0), BLACK)
    for k, (deg, h, r) in enumerate(((20, 5, 8), (95, 2.6, -6), (170, 4, 5), (250, 6.4, -9))):
        around = turn("Y", deg)
        p.box(f"Tooth{k + 1}", (5, h, 1.8), tuple(around @ v(0, 7 + h / 2 - 0.4, 6.4)), STONE, "Slate", rotation=around @ turn("Z", r))
    p.body = ((14, 9, 14), (0, 4.5, 0))
    p.finish()


def fire_vent():
    p = Piece("FireVent", "A grate 6 x 6 over a vent; Flames come out of it.")
    p.box("Frame", (6, 0.2, 6), (0, -0.14, 0), IRON, "Metal", **FLAT)
    p.box("Hole", (4.6, 0.2, 4.6), (0, -0.125, 0), BLACK, **FLAT)
    for k, x in enumerate((-1.5, 0, 1.5)):
        p.box(f"Bar{k + 1}", (0.5, 0.2, 4.8), (x, -0.105, 0), IRON, "Metal", **FLAT)
    for k, (w, h, r) in enumerate(((3.6, 4.4, 0), (2.6, 6, 45), (1.4, 6.9, 20))):
        p.box(f"Flame{k + 1}", (w, h, w), (0, h / 2, 0), EMBER if k < 2 else (255, 250, 225), "Neon", rotation=turn("Y", r), group="Flames", **FLAT)
    p.hidden = ("Flames",)
    p.points["Mouth"] = (0, 0.1, 0)
    p.finish()


def crumbling_ground():
    p = Piece("CrumblingGround", "A crust 10 x 8, 1.3 above the ground: one step up. Under weight the Slab sinks to it and what is left is Broken.")
    for k, (w, d, x, z, r) in enumerate(((5.6, 4.2, -2.1, -1.8, 0), (4.4, 4.4, 2.7, -1.7, 0), (5, 3.6, -2.4, 2.1, 0), (5, 3.4, 2.4, 2.2, 0))):
        p.box(f"Plate{k + 1}", (w - 0.2, 1.3, d - 0.2), (x, -1.3, z), CRUST, "Slate", group="Slab")
        p.box(f"Shard{k + 1}", (w * 0.8, 0.5, d * 0.8), (x, -1.2, z), DARK, "Slate", rotation=turn("Y", 14 - 9 * k) @ turn("Z", 4 - 3 * k), group="Broken", **FLAT)
    p.hidden = ("Broken",)
    p.moves["Slab"] = {"by": (0, -1.3, 0)}
    p.finish()


def drum():
    p = Piece("Drum", "A drum of pitch, 2.6 across, 3.6 high. Goes up; Scorch is what stays.")
    p.post("Barrel", (2.6, 3.6), (0, 0, 0), IRON, "Metal", group="Drum")
    for k, y in enumerate((0.7, 2.5)):
        p.post(f"Hoop{k + 1}", (2.8, 0.4), (0, y, 0), (255, 236, 40), "SmoothPlastic", group="Drum")
    p.post("Lid", (2.1, 0.2), (0, 3.5, 0), BLACK, group="Drum")
    p.post("Burn", (9, 0.2), (0, -0.12, 0), BLACK, group="Scorch", **FLAT)
    p.hidden = ("Scorch",)
    p.points["Leak"] = (0, 3.7, 0)
    p.body = ((2.8, 3.7, 2.8), (0, 1.85, 0))
    p.finish()


def ruin():
    p = Piece("Ruin", "A corner of the fortress, 10 wide, 16 high, that sheds its stones towards -Z.")
    p.box("Wall", (10, 9, 3.4), (0, 0, 3), STONE, "Slate")
    p.box("Side", (3.4, 13, 6), (-3.4, 0, 0.6), STONE, "Slate")
    p.box("Foot", (11, 1.4, 7.4), (0, 0, 1), SOOT, "Slate")
    p.box("Lean", (6, 4, 3), (2, 10, 2.6), STONE, "Slate", rotation=turn("X", -14))
    for k, (x, z, s) in enumerate(((-2.6, -9, 3.4), (1.8, -12, 4), (0.4, -6.6, 2.8), (3, -8, 2.4))):
        p.box(f"Stone{k + 1}", (s, s * 0.8, s), (x, 30 + s * 0.4, z), STONE, "Slate", rotation=turn("Y", 30 * k) @ turn("X", 20), group="Stones")
    for k, (x, z, s) in enumerate(((-2.6, -9, 3), (2, -12, 3.6), (0.6, -6.4, 2.4), (3.2, -8.4, 2))):
        p.box(f"Shard{k + 1}", (s, 0.8, s * 0.8), (x, 0.4, z), STONE, "Slate", rotation=turn("Y", 40 * k), group="Shards", **FLAT)
    p.hidden = ("Stones", "Shards")
    p.moves["Stones"] = {"by": (0, -30, 0)}
    p.body = ((10, 11, 7), (0, 5.5, 0.9))
    p.finish()


def hurled_stone():
    p = Piece("HurledStone", "A block of the fortress that an engine beyond the rim has thrown: out of the front, over a quarter of a circle, down on its place from above. Shards lie there afterwards.")
    kw = dict(group="Stone")
    far, mid = 45, 2.4  # the circle: its middle so far before the place, and as high as the middle of the block when it lies
    p.box("Block", (4.6, 4, 4.2), (0, far + mid, -far), STONE, "Slate", rotation=turn("Y", 20) @ turn("X", 24), **kw)
    p.box("Face", (4.7, 1, 4.3), (0, far + mid + 1.2, -far), PALE, "Slate", rotation=turn("Y", 20) @ turn("X", 24), **kw)
    p.box("Corner", (3.2, 3.4, 4.8), (0.3, far + mid - 0.1, -far + 0.2), SOOT, "Slate", rotation=turn("Y", -28) @ turn("Z", 31), **kw)
    p.box("Crater", (5.2, 0.2, 4.4), (0.1, -0.03, 0.1), SOOT, rotation=turn("Y", 18), group="Shards", **FLAT)
    for k, (x, z, w, h, a) in enumerate(((-1.7, -1.3, 2.4, 1.3, 15), (1.5, -1.6, 1.9, 1, 62), (1.8, 1.4, 2.5, 1.3, -25), (-1.5, 1.8, 1.8, 0.9, 40), (0, 0.1, 2.2, 1.2, 80))):
        p.slope(f"Shard{k + 1}", (w, h, w * 1.2), (x, h / 2 - 0.1, z), (STONE, SEAM, PALE)[k % 3], "Slate", rotation=turn("Y", a), group="Shards")
    p.hidden = ("Stone", "Shards")
    p.moves["Stone"] = {"about": (0, mid, -far), "axis": (1, 0, 0), "turn": 90}
    p.finish()


PIECES = (cliff, fort_wall, fort_gate, cleft, ash_floor, skyline, slag_fall, crater_rim, broken_wall, boulder, wreck, siege_engine, furnace, tower_lying, tower_foot, fire_vent,
          crumbling_ground, drum, ruin, hurled_stone)
