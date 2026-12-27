"""The Underground: a hall of raw concrete, iron doors, machines that nobody has switched off. Grey on grey with one cold green; no neon.
A module of the wall is 24 wide; the hall is five of them long and three deep, 26 high."""
from .kit import FRONT, Piece, axes, turn, v

RAW, LIGHT, DEEP = (122, 124, 126), (146, 147, 146), (92, 94, 98)  # concrete: wall, pillars and edges, foot of the wall
STEEL, EDGE, BLACK = (70, 76, 88), (112, 118, 130), (30, 31, 35)
PIPE, PAINT, RUST = (92, 112, 104), (52, 100, 88), (126, 74, 66)  # green and rust red: the only colours of the house
LAMP, DEAD = (232, 238, 236), (112, 118, 118)  # a lamp that burns, and one that has gone out
EMBER = (255, 214, 140)
COAT, WORN = (86, 108, 102), (106, 112, 112)  # an old coat of paint on the lower wall, and where it has come off
PATCH, STAIN = (122, 125, 129), (110, 113, 117)  # slabs of the floor that were laid later; oil
WHITE = (176, 178, 174)  # worn marks on the floor: white, because yellow means danger
YELLOW = (255, 236, 40)  # the colour of the signs of danger (HazardMotion.YELLOW)
FLAT = dict(shadow=False)
WIDE, HIGH, DEPTH = 24, 26, 4


def _coat(p, left, right, top=9.5, sill=0):
    """The paint between the foot of the wall and its first joint."""
    p.box("Coat", (right - left, top - 3, 0.16), ((left + right) / 2, 3 - sill, -0.04), COAT)


def _pilaster(p):
    p.box("Pilaster", (3, HIGH, 1.6), (WIDE / 2, 0, -0.4), LIGHT, "Concrete", solid=True)
    p.box("PilasterFoot", (4, 3, 2.4), (WIDE / 2, 0, -0.4), DEEP, "Concrete")


def _pipes(p, y=24.4):  # above where the camera goes for somebody with his back to the wall on a gallery: 22
    along = axes()
    p.cylinder("PipeA", WIDE, 1.3, (0, y, -1), PIPE, "Metal", along)
    p.cylinder("PipeB", WIDE, 0.8, (0, y - 1.3, -0.5), STEEL, "Metal", along)
    for k, x in enumerate((-6, 6)):
        p.box(f"Bracket{k + 1}", (0.6, 3, 1.8), (x, y - 1.9, -0.7), STEEL, "Metal")


def hall_wall():
    p = Piece("HallWall", "24 wide, 26 high, front face at z = 0; the pilaster on its right end hides the seam.")
    p.box("Body", (WIDE, HIGH, DEPTH), (0, 0, DEPTH / 2), RAW, "Concrete", solid=True)
    p.box("Foot", (WIDE, 3, 0.6), (0, 0, -0.1), DEEP, "Concrete")
    for k, y in enumerate((9.5, 16.5)):
        p.box(f"Joint{k + 1}", (WIDE, 0.24, 0.1), (0, y, 0), DEEP)
    _coat(p, -12, 12)
    p.box("Bare", (6.5, 2.6, 0.2), (5.2, 5.2, -0.06), WORN, rotation=None)
    p.box("BareLow", (3, 1.6, 0.2), (8.4, 3, -0.06), WORN)
    p.box("Panel", (5, 6, 0.5), (-5, 5, -0.1), STEEL, "Metal")
    p.box("PanelSeam", (0.2, 6, 0.56), (-5, 5, -0.12), BLACK)
    _pipes(p)
    _pilaster(p)
    p.finish()


def _window(p):
    """A wall with a wide opening behind bars, 8 above the floor, and the empty room behind it."""
    p.box("BodyLow", (WIDE, 8, DEPTH), (0, 0, DEPTH / 2), RAW, "Concrete", solid=True)
    p.box("BodyHigh", (WIDE, 5, DEPTH), (0, 21, DEPTH / 2), RAW, "Concrete", solid=True)
    p.box("Foot", (WIDE, 3, 0.6), (0, 0, -0.1), DEEP, "Concrete")
    p.box("Sill", (WIDE, 0.9, 5), (0, 7.6, 1.8), LIGHT, "Concrete")
    _coat(p, -12, 12, 7.6)
    for k, x in enumerate((-7.5, -2.5, 2.5, 7.5)):
        p.box(f"Bar{k + 1}", (0.6, 13, 0.6), (x, 8, 1), STEEL, "Metal")
    p.box("Rail", (WIDE, 0.6, 0.5), (0, 14.4, 0.9), STEEL, "Metal")
    # the room behind and what turns in it
    p.box("RoomBack", (30, 18, 1), (0, 6, 18), BLACK)
    p.box("RoomFloor", (30, 1, 14), (0, 6, 11), DEEP)
    p.box("RoomRoof", (30, 1, 14), (0, 23, 11), BLACK)
    for side in (-1, 1):
        p.box("RoomSide", (1, 18, 14), (side * 14.4, 6, 11), BLACK)


def hall_window():
    p = Piece("HallWindow", "A wall with a wide opening behind bars, 8 above the floor: the machines are there, and nobody gets to them.")
    _window(p)
    p.cylinder("Wheel", 1.6, 12, (-4.5, 14, 11), PAINT, "Metal", FRONT)["group"] = "Wheel"
    p.cylinder("Hub", 2.2, 3, (-4.5, 14, 11), EDGE, "Metal", FRONT)["group"] = "Wheel"
    for k in range(2):
        p.box(f"Spoke{k + 1}", (0.9, 11.4, 1.9), (-4.5, 14, 11), STEEL, "Metal", rotation=turn("Z", 90 * k + 20), group="Wheel")
    p.box("Engine", (8, 9, 6), (7, 7, 12), PAINT, "Metal")
    p.box("EngineHead", (6, 2.4, 4), (7, 16, 12), STEEL, "Metal")
    p.cylinder("Axle", 12, 1.2, (1, 14, 12.4), EDGE, "Metal", axes())
    _pilaster(p)
    p.finish()


def hall_furnace():
    p = Piece("HallFurnace", "A HallWindow behind which a furnace burns: the one warm light of the house.")
    _window(p)
    p.box("Furnace", (15, 13, 7), (-2, 7, 14.4), (58, 56, 60), "Metal")
    p.box("Brow", (12, 1.6, 1.4), (-2, 15.4, 10.6), STEEL, "Metal")
    for k, x in enumerate((-5.6, 1.6)):
        p.box(f"Mouth{k + 1}", (5, 4.6, 0.4), (x, 9.6, 10.8), EMBER, "Neon")
        p.box(f"Grate{k + 1}", (0.7, 5, 0.6), (x, 9.4, 10.5), BLACK, "Metal")
    p.post("Flue", (4, 5), (8.6, 17.6, 12), RUST, "Metal")
    p.box("Coal", (6, 4, 6), (9, 7, 11.6), BLACK, "Slate")
    p.points["Glow"] = (-2, 11, -2)  # before the bars, so that it falls on the floor
    _pilaster(p)
    p.finish()


def hall_dock():
    p = Piece("HallDock", "A sliding door 16 wide, 19 high: room for the Colossus. Each side is two leaves that slide behind one "
                          "another: the module is only 12 wide to each side, and beside it there may be a window.")
    for side, x in (("Left", -10), ("Right", 10)):
        p.box("Body" + side, (4, 19, DEPTH), (x, 0, DEPTH / 2), RAW, "Concrete", solid=True)
        p.box("Jamb" + side, (1.4, 20, 1.4), (x * 0.86, 0, -0.3), STEEL, "Metal")
    p.box("Lintel", (WIDE, 7, DEPTH), (0, 19, DEPTH / 2), RAW, "Concrete", solid=True)
    p.box("Rail", (WIDE, 1.6, 1.6), (0, 19.2, -0.3), STEEL, "Metal")
    p.box("Housing", (6, 3, 2.4), (0, 21, -0.4), EDGE, "Metal")
    p.box("Sill", (16, 0.2, 5), (0, -0.14, 1.8), STEEL, "Metal", **FLAT)
    for name, side in (("A", -1), ("B", 1)):
        inner, outer = "Leaf" + name, "Wing" + name  # the inner one has twice as far to go and gets there with the outer one
        p.box(inner + "Plate", (4, 19, 0.9), (side * 2, 0, 1.1), PAINT, "Metal", group=inner)
        p.box(outer + "Plate", (4.1, 19, 0.9), (side * 5.95, 0, 2.3), PAINT, "Metal", group=outer)
        for k, y in enumerate((2.4, 9, 15.6)):
            p.box(f"{inner}Rib{k + 1}", (3.8, 1.2, 1.2), (side * 2, y, 1.1), STEEL, "Metal", group=inner)
            p.box(f"{outer}Rib{k + 1}", (3.7, 1.2, 1.1), (side * 5.95, y, 2.3), STEEL, "Metal", group=outer)
        p.box(inner + "Edge", (0.7, 19, 1.3), (side * 0.36, 0, 1.1), EDGE, "Metal", group=inner)
        p.moves[inner] = {"by": (side * 7.9, 0, 0)}
        p.moves[outer] = {"by": (side * 3.95, 0, 0)}
    _pilaster(p)
    p.finish()


def dock_room():
    p = Piece("DockRoom", "Behind a HallDock: 18 wide, 21 high, 20 deep behind the wall.")
    for side in (-1, 1):
        p.box("Side", (1, 21, 20), (side * 9.5, 0, 14), BLACK, solid=True)
    p.box("Back", (20, 21, 1), (0, 0, 24.5), BLACK, solid=True)
    p.box("Roof", (20, 1, 21), (0, 21, 14.5), BLACK)
    p.box("Ground", (18, 0.2, 20), (0, -0.16, 14), BLACK, **FLAT)
    p.finish()


def _service(name, note, sill):
    """A wall with a door 6 x 9 whose sill is so high above the floor of the hall. Origin on the sill."""
    p = Piece(name, note)
    for side, x in (("Left", -7.5), ("Right", 7.5)):
        p.box("Body" + side, (9, HIGH, DEPTH), (x, -sill, DEPTH / 2), RAW, "Concrete", solid=True)
        if not sill:
            p.box("Coat" + side, (8.6, 6.5, 0.16), (x * 1.03, 3, -0.04), COAT)
        p.box("Jamb" + side, (0.9, 9.6, 1), (x * 0.45, 0, -0.1), STEEL, "Metal")
    p.box("BodyTop", (6, HIGH - sill - 9, DEPTH), (0, 9, DEPTH / 2), RAW, "Concrete", solid=True)
    if sill:
        p.box("BodyLow", (6, sill, DEPTH), (0, -sill, DEPTH / 2), RAW, "Concrete", solid=True)
    p.box("Header", (7.4, 1.6, 1.4), (0, 9, -0.1), STEEL, "Metal")
    p.box("Leaf", (6, 9, 0.7), (0, 0, 1.4), PAINT, "Metal", group="Leaf")
    p.box("LeafWindow", (2.6, 0.7, 0.8), (0, 5.8, 1.4), BLACK, group="Leaf")
    for k, y in enumerate((1.4, 7.2)):
        p.box(f"LeafRib{k + 1}", (5.6, 0.7, 1.1), (0, y, 1.4), STEEL, "Metal", group="Leaf")
    p.moves["Leaf"] = {"by": (6, 0, 0)}
    p.box("Foot", (8, 3, 0.6), (-8, -sill, -0.1), DEEP, "Concrete")
    p.box("Joint", (WIDE, 0.24, 0.1), (0, 16.5 - sill, 0), DEEP)
    _pipes(p, 24.4 - sill)
    p.box("Pilaster", (3, HIGH, 1.6), (WIDE / 2, -sill, -0.4), LIGHT, "Concrete", solid=True)
    p.box("PilasterFoot", (4, 3, 2.4), (WIDE / 2, -sill, -0.4), DEEP, "Concrete")
    p.finish()


def hall_door():
    _service("HallDoor", "A wall with a sliding door 6 wide, 9 high, for men.", 0)


def hall_upper_door():
    _service("HallUpperDoor", "The same with its sill 6 above the floor: it leads out onto a gallery. Origin on the sill.", 6)


def service_room():
    p = Piece("ServiceRoom", "Behind a HallDoor: 8 wide, 10 high, 14 deep behind the wall.")
    for side in (-1, 1):
        p.box("Side", (1, 10, 14), (side * 4.5, 0, 11), BLACK, solid=True)
    p.box("Back", (10, 10, 1), (0, 0, 18.5), BLACK, solid=True)
    p.box("Roof", (10, 1, 15), (0, 10, 11.5), BLACK)
    p.box("Ground", (8, 0.6, 18), (0, -0.56, 9), BLACK, solid=True, shadow=False)
    p.finish()


def hall_ceiling():
    p = Piece("HallCeiling", "Over the whole hall: six beams, between them long lamps. Casts no shadow, because the light comes from above it.")
    p.box("Slab", (128, 2, 80), (0, HIGH, 0), DEEP, "Concrete", solid=True, **FLAT)  # solid: nothing gets up there but the lens of a camera
    for k in range(6):
        p.box(f"Beam{k + 1}", (3, 3, 74), (24 * k - 60, HIGH - 3, 0), RAW, "Concrete", solid=True, **FLAT)
    for k, z in enumerate((-27, 27)):  # they run through the beams and leave the lamps free
        p.box(f"Duct{k + 1}", (112, 1.9, 3), (0, HIGH - 2.1, z), STEEL, "Metal", **FLAT)
        p.box(f"DuctBand{k + 1}", (1, 2.2, 3.4), (-6 if k else 6, HIGH - 2.2, z), EDGE, "Metal", **FLAT)
    for k in range(5):
        for m, z in enumerate((-15, 15)):
            burns = (k, m) in ((0, 0), (1, 1), (2, 0), (2, 1), (3, 0), (4, 1))  # six of ten, the same from both sides
            p.box(f"Lamp{2 * k + m + 1}", (1.6, 0.6, 14), (24 * k - 48, HIGH - 1, z), LAMP if burns else DEAD, "Neon" if burns else "Metal", **FLAT)
            if burns:
                p.points[f"Lamp{2 * k + m + 1}"] = (24 * k - 48, HIGH - 1.2, z)
    p.finish()


def hall_floor():
    p = Piece("HallFloor", "Joints, two drains, a few slabs of another pour, and worn white marks before the two large doors.")
    for k, x in enumerate((-36, -12, 12, 36)):
        p.box(f"Joint{k + 1}", (0.4, 0.2, 72), (x, -0.16, 0), DEEP, **FLAT)
    p.box("JointLong", (120, 0.2, 0.4), (0, -0.155, 0), DEEP, **FLAT)
    for side in (-1, 1):
        for k, x in enumerate((-8.6, 8.6)):
            p.box("Mark", (0.8, 0.2, 14), (side * 24 + x, -0.15, side * 28), WHITE, **FLAT)
        p.box("MarkEnd", (18, 0.2, 0.8), (side * 24, -0.15, side * 20.6), WHITE, **FLAT)
        p.box("Patch", (23.6, 0.2, 35.6), (side * 24, -0.175, side * -18), PATCH, "Concrete", **FLAT)
        p.box("PatchSmall", (23.6, 0.2, 35.6), (0, -0.175, side * 18), PATCH if side > 0 else STAIN, "Concrete", **FLAT)
        p.box("Drain", (46, 0.2, 1.3), (side * 12, -0.152, side * 24.5), STEEL, "Metal", **FLAT)
        p.box("DrainSlot", (45, 0.2, 0.5), (side * 12, -0.146, side * 24.5), BLACK, **FLAT)
        p.box("Oil", (5, 0.2, 3.6), (side * 33, -0.165, side * 9), STAIN, rotation=None, **FLAT)
    p.finish()


def gallery():
    p = Piece("Gallery", "The steel edge of a gallery 13 x 28, 6 high, with its ramp 18 long towards +Z. Looks only: the ground has the slabs.")
    front = 6.6
    p.box("Beam", (0.7, 1.3, 28), (front, 4.75, 0), STEEL, "Metal")
    p.box("Kerb", (0.4, 0.5, 28), (6.4, 6, 0), EDGE, "Metal")
    for k, z in enumerate((-13.4, -4.6, 4.6, 13.4)):
        p.box(f"Post{k + 1}", (0.9, 4.8, 1), (front, 0, z), STEEL, "Metal")
    for k, z in enumerate((-9, 0, 9)):  # niches in the block it is built of
        p.box(f"Niche{k + 1}", (0.2, 3.4, 5.4), (front - 0.08, 0.5, z), BLACK)
        p.box(f"NicheBar{k + 1}", (0.4, 0.5, 5.8), (front + 0.05, 2, z), STEEL, "Metal")
    p.box("BeamEnd", (13, 1.3, 0.7), (0, 4.75, -14.1), STEEL, "Metal")
    p.box("KerbEnd", (13, 0.5, 0.4), (0, 6, -13.8), EDGE, "Metal")
    p.box("KerbRamp", (0.4, 0.5, 19), (6.4, 3.24, 23), EDGE, "Metal", rotation=turn("X", 18.435))
    p.finish()


def conveyor():
    p = Piece("Conveyor", "A belt 22 long, 5 wide, 3.4 high, with what it still carries. One looks over it and has to walk round it.")
    p.box("Frame", (22, 1.1, 4.6), (0, 2, 0), STEEL, "Metal")
    p.box("Belt", (22.4, 0.5, 3.8), (0, 2.9, 0), BLACK, "Fabric")
    for k, x in enumerate((-9, 0, 9)):
        p.box(f"Leg{k + 1}", (1, 2, 4), (x, 0, 0), DEEP, "Concrete")
    for k, x in enumerate((-11.2, 11.2)):
        p.cylinder(f"Drum{k + 1}", 4.4, 1.5, (x, 2.6, 0), EDGE, "Metal", FRONT)
    p.box("CrateA", (3.4, 2.4, 3), (-5.5, 3.4, 0.1), PAINT, "Metal", rotation=None)
    p.box("CrateLid", (3.6, 0.5, 3.2), (-5.5, 5.8, 0.1), STEEL, "Metal")
    p.box("Block", (4.4, 1.6, 2.6), (4.6, 3.4, -0.2), RUST, "Metal")
    p.body = ((23, 3.4, 5), (0, 1.7, 0))
    p.finish()


def hoist():
    p = Piece("Hoist", "A hook on a chain from the ceiling, over a belt. Looks only; ends 9 above the ground.")
    p.box("Trolley", (3.4, 1.4, 2.4), (0, 24, 0), STEEL, "Metal")
    p.box("Chain", (0.4, 12, 0.4), (0, 12.2, 0), EDGE, "Metal")
    p.box("Block", (1.6, 2, 1.2), (0, 11, 0), PAINT, "Metal")
    p.box("Hook", (0.5, 1.6, 0.5), (0.5, 9.6, 0), STEEL, "Metal")
    p.box("HookTip", (1.4, 0.5, 0.5), (0, 9, 0), STEEL, "Metal")
    p.finish()


def pump():
    p = Piece("Pump", "A pump 13 across, 12 high: runs since before anybody can remember.")
    p.post("Base", (14, 1.2), (0, 0, 0), DEEP, "Concrete")
    p.post("Tank", (11.6, 7.6), (0, 1.2, 0), PAINT, "Metal")
    p.post("Flange", (12.6, 0.8), (0, 4.6, 0), STEEL, "Metal")
    p.post("Shoulder", (12.4, 0.9), (0, 8.8, 0), STEEL, "Metal")
    p.post("Head", (6, 2.2), (0, 9.7, 0), EDGE, "Metal")
    for k in range(4):
        around = turn("Y", 90 * k + 45)
        p.box(f"Fin{k + 1}", (1, 7.4, 1.8), tuple(around @ v(0, 4.9, -5.9)), STEEL, "Metal", rotation=around)
    p.box("Gauge", (2.6, 2.6, 0.8), (0, 5.6, -5.9), EDGE, "Metal")
    p.body = ((11.6, 12, 11.6), (0, 6, 0))
    p.finish()


def pipe_run():
    p = Piece("PipeRun", "Two pipes on low feet, 14 long, 3.6 high.")
    p.cylinder("PipeLow", 14, 1.9, (0, 1.4, 0.3), PIPE, "Metal", axes())
    p.cylinder("PipeHigh", 14, 1.4, (0, 2.9, -0.3), STEEL, "Metal", axes())
    for k, x in enumerate((-5.4, 0, 5.4)):
        p.box(f"Foot{k + 1}", (1, 3.5, 2.6), (x, 0, 0), DEEP, "Concrete")
    p.cylinder("Valve", 0.4, 2, (2.8, 3.2, -1.5), RUST, "Metal", FRONT)
    p.body = ((14, 3.7, 2.4), (0, 1.85, 0))
    p.finish()


def _container(name, color, seam):
    p = Piece(name, "A container 18 x 8 x 8.")
    p.box("Body", (17.4, 7.4, 7.4), (0, 0.3, 0), color, "Metal")
    for y in (0, 7.4):
        for z in (-3.75, 3.75):
            p.box("Rail", (18, 0.6, 0.5), (0, y, z), seam, "Metal")
    for x in (-8.75, 8.75):
        for z in (-3.75, 3.75):
            p.box("Corner", (0.5, 8, 0.5), (x, 0, z), seam, "Metal")
    for z in (-3.75, 3.75):
        for k, x in enumerate((-5.4, -1.8, 1.8, 5.4)):
            p.box("Rib", (0.9, 6.8, 0.2), (x, 0.6, z * 1.0), seam, "Metal")
    p.box("Bolt", (0.3, 6.4, 0.6), (8.8, 0.8, -0.8), EDGE, "Metal")
    p.body = ((18, 8, 8), (0, 4, 0))
    p.finish()


def container():
    _container("Container", PAINT, (52, 70, 70))


def container_worn():
    _container("ContainerWorn", RUST, (76, 64, 60))


def concrete_pillar():
    p = Piece("ConcretePillar", "Carries the ceiling: 5 x 5, 26 high.")
    p.box("Shaft", (5, HIGH, 5), (0, 0, 0), LIGHT, "Concrete", solid=True)
    p.box("Foot", (5.8, 2, 5.8), (0, 0, 0), DEEP, "Concrete")
    p.box("Collar", (5.3, 0.6, 5.3), (0, 9, 0), STEEL, "Metal")
    p.box("Box", (1.8, 2.8, 0.7), (0.6, 4.4, -2.6), STEEL, "Metal")
    p.finish()


def barrier_block():
    p = Piece("BarrierBlock", "A concrete barrier 9 long, 3.6 high.")
    p.box("Low", (9, 1.4, 2.8), (0, 0, 0), DEEP, "Concrete")
    p.box("High", (9, 2.2, 1.5), (0, 1.4, 0), LIGHT, "Concrete")
    for k, x in enumerate((-2.7, 2.7)):
        p.box(f"Ring{k + 1}", (0.9, 0.4, 0.9), (x, 3.5, 0), STEEL, "Metal")
    p.body = ((9, 3.7, 2.4), (0, 1.85, 0))
    p.finish()


def press():
    p = Piece("Press", "Four posts carry a press over 9 x 9. Head comes down to the floor.")
    for k, (x, z) in enumerate(((-5.2, -5.2), (5.2, -5.2), (-5.2, 5.2), (5.2, 5.2))):
        p.box(f"Post{k + 1}", (1.2, 17, 1.2), (x, 0, z), STEEL, "Metal", solid=True)
    p.box("Anvil", (9, 0.2, 9), (0, -0.14, 0), (84, 88, 94), "Metal", **FLAT)
    p.box("Crown", (12, 3, 12), (0, 17, 0), STEEL, "Metal")
    p.box("CrownBand", (12.4, 0.8, 12.4), (0, 18, 0), EDGE, "Metal")
    p.box("Plate", (8.8, 1.8, 8.8), (0, 9, 0), EDGE, "Metal", group="Head")
    p.box("Block", (6.4, 2.4, 6.4), (0, 10.8, 0), PAINT, "Metal", group="Head")
    p.post("Piston", (2.6, 13), (0, 13.2, 0), LIGHT, "Metal", group="Head")
    p.moves["Head"] = {"by": (0, -9, 0)}
    p.finish()


def high_press():
    p = Piece("HighPress", "Four posts carry a press over 9 x 9 under the ceiling: a giant stands under it. Head comes down to the floor.")
    for k, (x, z) in enumerate(((-5.2, -5.2), (5.2, -5.2), (-5.2, 5.2), (5.2, 5.2))):
        p.box(f"Post{k + 1}", (1.2, 21.8, 1.2), (x, 0, z), STEEL, "Metal", solid=True)
    p.box("Anvil", (9, 0.2, 9), (0, -0.14, 0), (84, 88, 94), "Metal", **FLAT)
    p.box("Crown", (12, 2, 12), (0, 21.8, 0), STEEL, "Metal")
    p.box("CrownBand", (12.4, 0.6, 12.4), (0, 22.5, 0), EDGE, "Metal")
    p.box("Plate", (8.8, 1.8, 8.8), (0, 18.5, 0), EDGE, "Metal", group="Head")
    p.box("Block", (6.4, 1.4, 6.4), (0, 20.3, 0), PAINT, "Metal", group="Head")
    p.post("Piston", (2.6, 18.8), (0, 21.7, 0), LIGHT, "Metal", group="Head")  # while the head hangs it is above the roof, where nobody looks
    # Whoever stands before it does not see the head: its shoes hang down the posts into their picture, tremble and fall with it.
    for k, (x, z) in enumerate(((-5.2, -5.2), (5.2, -5.2), (-5.2, 5.2), (5.2, 5.2))):
        p.box(f"Shoe{k + 1}", (1.5, 9.4, 1.5), (x, 9.2, z), EDGE, "Metal", group="Head")
        p.box(f"Tip{k + 1}", (1.7, 1, 1.7), (x, 8.6, z), YELLOW, "Metal", group="Head")
    p.moves["Head"] = {"by": (0, -18.5, 0)}
    p.finish()


def crusher():
    p = Piece("Crusher", "A ram 8 wide, 6 high in a housing on the wall; comes 9 out of it. The wall is at z = 7.")
    for side in (-1, 1):
        p.box("Cheek" + ("Left" if side < 0 else "Right"), (1.2, 8.2, 2.6), (side * 4.7, 0, 5.8), STEEL, "Metal", solid=True)
    p.box("Brow", (10.6, 1.8, 2.6), (0, 6.4, 5.8), STEEL, "Metal", solid=True)
    p.box("Track", (8, 0.2, 9), (0, -0.14, 0), (84, 88, 94), "Metal", **FLAT)
    p.box("Face", (7.8, 5.8, 1.6), (0, 0.15, 5.3), EDGE, "Metal", group="Ram")
    for k, y in enumerate((1.2, 3.9)):
        p.box(f"Tooth{k + 1}", (7.8, 0.9, 0.6), (0, y, 4.8), STEEL, "Metal", group="Ram")
    p.box("Body", (6.4, 4.6, 9.4), (0, 0.7, 10.8), PAINT, "Metal", group="Ram")
    p.moves["Ram"] = {"by": (0, 0, -9)}
    p.finish()


def bulkhead():
    p = Piece("Bulkhead", "A portal 14 wide, 18 high, so that a giant walks through; its door, 8 high, hangs under the beam in two leaves and comes down.")
    for side in (-1, 1):
        p.box("Post" + ("Left" if side < 0 else "Right"), (1.8, 22, 2.6), (side * 7.9, 0, 0), LIGHT, "Concrete", solid=True)
        # Whoever stands before it does not see the door: its runners hang down the posts into their picture, rattle and fall with it.
        p.box("Runner" + ("Left" if side < 0 else "Right"), (0.7, 9.4, 3), (side * 7.6, 8.6, 0), EDGE, "Metal", group="Lower")
    p.box("Beam", (17.6, 1.4, 2.6), (0, 22, 0), LIGHT, "Concrete")
    p.box("Slot", (14, 0.2, 2), (0, -0.14, 0), (84, 88, 94), "Metal", **FLAT)
    for leaf, side in (("Lower", -1), ("Upper", 1)):
        p.box("Plate" + leaf, (14, 4, 0.7), (0, 18, side * 0.36), PAINT, "Metal", group=leaf)
        p.box("Rib" + leaf, (13.8, 0.8, 0.3), (0, 20.4, side * 0.8), STEEL, "Metal", group=leaf)
    p.box("Edge", (13.8, 0.7, 1.7), (0, 17.9, 0), YELLOW, "Metal", group="Lower")  # what wounds
    p.moves["Lower"] = {"by": (0, -18, 0)}
    p.moves["Upper"] = {"by": (0, -14, 0)}
    p.finish()


def steam():
    p = Piece("Steam", "A valve in a wall or on a pipe that blows 14 far, towards -Z.")
    p.box("Plate", (3.4, 3.4, 0.8), (0, 1.2, 7.3), STEEL, "Metal")
    p.cylinder("Mouth", 1.2, 2, (0, 2.9, 6.9), EDGE, "Metal", FRONT)
    p.cylinder("Hole", 0.2, 1.4, (0, 2.9, 6.3), BLACK, "SmoothPlastic", FRONT)
    p.box("Grate", (6, 0.2, 14), (0, -0.14, 0), (84, 88, 94), "Metal", **FLAT)
    for k, z in enumerate((-4.6, 0, 4.6)):
        p.box(f"Slat{k + 1}", (5.6, 0.2, 0.7), (0, -0.12, z), BLACK, **FLAT)
    p.points["Nozzle"] = (0, 2.9, 7)
    p.finish()


PIECES = (hall_wall, hall_window, hall_furnace, hall_dock, dock_room, hall_door, hall_upper_door, service_room, hall_ceiling, hall_floor, gallery, conveyor, hoist, pump,
          pipe_run, container, container_worn, concrete_pillar, barrier_block, press, high_press, crusher, bulkhead, steam)
