"""The Colosseum: warm stone held together by cold iron."""
import math

from .kit import FRONT, SPIKE, Piece, axes, turn, v

STONE, PALE, DARK, SHADE = (190, 162, 124), (212, 186, 146), (142, 118, 92), (52, 44, 46)
FACE = (170, 143, 110)  # the lower wall, behind the bodies: quieter than what lies above it
BASALT, ASH, SOOT = (108, 101, 101), (148, 138, 130), (76, 70, 73)  # the pillars: darker than sand and wall, to be found at a glance
IRON, EDGE = (66, 72, 88), (116, 124, 142)
WOOD, SPLIT, ROPE = (104, 70, 46), (142, 102, 66), (158, 142, 112)
DRUM, PLATE, NIGHT = (134, 126, 120), (86, 82, 86), (34, 29, 32)  # every second drum of a column; iron let into the ground; rooms behind doors
CLOTH, FOLD, IVORY = (132, 30, 36), (96, 22, 30), (228, 214, 182)
COAL, EMBER, FLAME = (40, 34, 36), (255, 190, 84), (255, 222, 138)  # golden: orange is the colour of wounds, and only theirs


def _upper(p):
    # Behind the ledge two arches in the shade, and a cornice. Two segments of a ring part behind their front faces, so what
    # is seen up there reaches over the seam: the right pier stands on it.
    p.box("Shade", (23, 9, 1), (0, 15.2, 5.5), SHADE)
    p.box("PierMiddle", (3, 9, 3), (0, 15.2, 3.6), STONE)
    p.box("PierLeft", (2, 9, 3), (-9, 15.2, 3.6), STONE)
    p.box("PierRight", (4, 9, 3.4), (10, 15.2, 3.6), STONE)
    for name, x, side in (("ArchA", -6.8, 1), ("ArchB", -2.7, -1), ("ArchC", 2.7, 1), ("ArchD", 6.8, -1)):
        # A wedge fills the corner below the cornice: full faces to the cornice and to its pier, slope to the opening.
        p.slope(name, (2.6, 2.4, 2.4), (x, 23, 3.6), STONE, rotation=axes(right=(0, 0, -side), up=(0, -1, 0)))
    p.box("Cornice", (22.4, 1.8, 4.6), (0, 24.2, 3.4), PALE)
    # The buttress on the seam to the next segment.
    p.box("Buttress", (3.4, 14.4, 2.4), (10, 0, 0), PALE, solid=True)
    p.box("ButtressFoot", (4.4, 2.8, 3.2), (10, 0, 0), DARK, solid=True)
    p.slope("ButtressTop", (3.4, 2.2, 2.4), (10, 14.4, 0), PALE)
    p.box("Clamp", (3.8, 1, 2.8), (10, 11.6, 0), IRON, "Metal")


def wall():
    p = Piece("Wall", "20 wide, 26 high. Its front face is z = 0; the buttress stands on its right end and hides the seam.")
    p.box("Body", (20, 14, 6), (0, 0, 3), FACE, solid=True)
    p.box("Plinth", (20, 2.6, 1), (0, 0, -0.3), DARK, solid=True)
    p.box("Ledge", (20, 1.2, 7), (0, 14, 2.6), PALE, solid=True)
    p.box("Band", (20, 0.7, 0.4), (0, 11.8, -0.1), IRON, "Metal")
    # A few stones stand out of the face; enough to give it a scale, too few to flicker.
    for k, (x, y, w, c) in enumerate(((-5.4, 8.6, 3.4, PALE), (3.6, 9.4, 2.6, DARK), (-1.2, 4.6, 3, DARK), (6.6, 5.4, 3.2, PALE))):
        p.box(f"Stone{k + 1}", (w, 1.5, 0.3), (x, y, -0.05), c)
    _upper(p)
    p.finish()


def _torn_wall(name, note, whole, tone):
    """The solid boxes of Wall, to the stud; what stands above the ledge is broken. whole: the left arch still stands. tone: darker by soot."""
    def paint(c, by=tone):
        return tuple(round(v * by) for v in c)

    p = Piece(name, note)
    p.box("Body", (20, 14, 6), (0, 0, 3), paint(FACE), solid=True)
    p.box("Plinth", (20, 2.6, 1), (0, 0, -0.3), paint(DARK), solid=True)
    p.box("Ledge", (20, 1.2, 7), (0, 14, 2.6), paint(PALE), solid=True)
    p.box("Band", (12, 0.7, 0.4), (-4, 11.8, -0.1), IRON, "Metal")
    p.box("BandLoose", (7.4, 0.7, 0.4), (5.2, 11.1, -0.3), IRON, "Metal", rotation=turn("Z", -14))
    p.box("Buttress", (3.4, 14.4, 2.4), (10, 0, 0), paint(PALE), solid=True)
    p.box("ButtressFoot", (4.4, 2.8, 3.2), (10, 0, 0), paint(DARK), solid=True)
    p.box("Clamp", (3.8, 1, 2.8), (10, 11.6, 0), IRON, "Metal")
    for k, (x, y, w, h, tilt) in enumerate(((-3.2, 13.1, 5, 3.4, 9), (4.4, 12.6, 4, 4, -16), (0.8, 7.6, 3, 2, 24))):  # where the face has come off
        p.box(f"Scar{k + 1}", (w, h, 0.3), (x, y - 1, -0.06), paint(DARK, tone * 0.8), rotation=turn("Z", tilt))
    if whole:
        p.box("Shade", (11.4, 9, 1), (-5.8, 15.2, 5.5), SHADE)
        p.box("PierLeft", (2, 9, 3), (-9, 15.2, 3.6), paint(STONE))
        p.box("PierMiddle", (3, 7.6, 3), (0, 15.2, 3.6), paint(STONE))
        p.slope("ArchA", (2.6, 2.4, 2.4), (-6.8, 23, 3.6), paint(STONE), rotation=axes(right=(0, 0, -1), up=(0, -1, 0)))
        p.box("Cornice", (9.4, 1.8, 4.6), (-6.4, 24.2, 3.4), paint(PALE))
        p.box("Slab", (5.6, 1.8, 4), (1, 22.6, 3.4), paint(PALE), rotation=turn("Z", -23))
    else:
        p.box("StubLeft", (2, 3.4, 3), (-9, 15.2, 3.6), paint(STONE))
        p.box("StubMiddle", (3, 5.4, 3), (0, 15.2, 3.6), paint(STONE))
        p.box("Slab", (6, 1.8, 3.6), (-4.8, 16.6, 3.4), paint(PALE), rotation=turn("Z", 21))
    p.box("StubRight", (3.6, 2.6, 3.2), (9.6, 15.2, 3.6), paint(STONE))
    p.box("BlockA", (2.6, 1.8, 2.4), (4.6, 16.1, 2.6), paint(STONE), rotation=turn("Y", 28) @ turn("Z", 8))
    p.box("BlockB", (1.8, 1.4, 1.8), (6.6, 15.9, 0.8), paint(PALE), rotation=turn("Y", -20))
    p.finish()


def wall_broken():
    _torn_wall("WallBroken", "A Wall whose right arch has come down: sky behind it. The solid boxes are those of Wall.", True, 1)


def wall_gap():
    _torn_wall("WallGap", "A Wall with nothing left above the ledge, and dark with soot. The solid boxes are those of Wall.", False, 0.74)


def gate():
    p = Piece("Gate", "20 wide between the seams, opening 15 x 19: room for the Colossus. The group Grille slides up.")
    for side, x in (("Left", -10), ("Right", 10)):
        p.box("Pylon" + side, (5, 24, 9), (x, 0, 2.5), STONE, solid=True)
        p.box("Foot" + side, (6, 3, 10), (x, 0, 2.5), DARK, solid=True)
        p.box("BandLow" + side, (5.4, 0.9, 9.4), (x, 9, 2.5), IRON, "Metal")
        p.box("BandHigh" + side, (5.4, 0.9, 9.4), (x, 17, 2.5), IRON, "Metal")
        p.box("Crown" + side, (5, 3.4, 9), (x, 26.4, 2.5), STONE)
    p.box("Lintel", (15, 5, 7), (0, 19, 3), STONE, solid=True)
    p.box("Cornice", (26, 2.4, 10.4), (0, 24, 2.5), PALE)
    p.box("Keystone", (4, 6, 8), (0, 18.4, 3), PALE)
    # The arena's mark: an iron disc that one blow has split.
    p.cylinder("Disc", 0.6, 4.2, (0, 21.4, -1.2), IRON, "Metal", axes(right=(0, 0, 1), up=(0, 1, 0)))
    p.box("Cut", (0.7, 5.2, 0.8), (0, 21.4, -1.3), PALE, rotation=turn("Z", -32))
    for k, x in enumerate((-6, -3, 0, 3, 6)):
        p.box(f"Bar{k + 1}", (0.8, 18.4, 0.8), (x, 0.6, 1.5), IRON, "Metal", solid=True, group="Grille")
    for k, y in enumerate((3.6, 9, 14.4)):
        p.box(f"Rail{k + 1}", (15, 0.8, 0.6), (0, y, 1.2), EDGE, "Metal", solid=True, group="Grille")
    p.finish()


def pillar():
    p = Piece("Pillar", "A pier 7 x 7, 12 high, flat on all sides: the Stalker climbs it and stands on it. No higher, so that the gates and the "
                        "ring behind it stay in sight.")
    p.box("Shaft", (7, 12, 7), (0, 0, 0), BASALT, solid=True)  # the one body that anything meets
    p.box("Foot", (7.6, 1.6, 7.6), (0, 0, 0), SOOT)
    p.box("Head", (7.5, 1.5, 7.5), (0, 10.6, 0), ASH)
    for k, y in enumerate((3, 8.9)):
        p.box(f"Band{k + 1}", (7.36, 0.7, 7.36), (0, y, 0), IRON, "Metal")
    # Where claws went up before.
    for k, (x, y, h) in enumerate(((-1.5, 4.5, 3.2), (-0.6, 4.9, 3.5), (0.3, 4.3, 3))):
        p.box(f"Claw{k + 1}", (0.28, h, 0.2), (x, y + h / 2, -3.48), SHADE, rotation=turn("Z", -9))
    for k, (z, y, h) in enumerate(((0.6, 4.7, 2.9), (1.5, 4.2, 3.4))):
        p.box(f"Claw{k + 4}", (0.2, h, 0.28), (3.48, y + h / 2, z), SHADE, rotation=turn("X", 10))
    p.box("StoneA", (0.3, 1.6, 3), (-3.45, 5.6, 1), ASH)
    p.box("StoneB", (2.8, 1.6, 0.3), (1, 5.2, 3.45), SOOT)
    p.finish()


def barricade():
    p = Piece("Barricade", "10 wide, 5 high. Every part is a piece of its own that can fly when it breaks (group Breaks).")
    kw = dict(group="Breaks")
    for k, (x, h) in enumerate(((-4, 5.4), (0.2, 4.8), (4.1, 5.7))):
        p.post(f"Post{k + 1}", (0.9, h), (x, 0, 0.4), WOOD, "Wood", **kw)
    for k, (y, w, tilt, c) in enumerate(((0.9, 10, 1.5, WOOD), (2.2, 9.4, -2, SPLIT), (3.5, 9.8, 2.5, WOOD), (4.6, 7.4, -3, SPLIT))):
        p.box(f"Plank{k + 1}", (w, 1.05, 0.4), ((-0.4, 0.3, 0, -0.8)[k], y, -0.2), c, "Wood", rotation=turn("Z", tilt), **kw)
    for k, x in enumerate((-3, 3.2)):
        p.box(f"Brace{k + 1}", (0.7, 4.4, 0.6), (x, 1.93, 1.8), WOOD, "Wood", rotation=turn("X", -38), **kw)
    # Stakes that point at whoever comes running.
    for k, x in enumerate((-2.6, 1.7, 3.0)):
        lean = turn("X", -52)
        p.box(f"Stake{k + 1}", (0.55, 3.4, 0.55), (x, 1.75, -1.5), SPLIT, "Wood", rotation=lean, **kw)
        p.slope(f"Point{k + 1}", (0.55, 1.1, 0.55), (x, 3.13, -3.27), IVORY, "Wood", rotation=lean, **kw)
    for k, x in enumerate((-4, 4.1)):
        p.box(f"Strap{k + 1}", (1.1, 3.6, 0.2), (x, 1, -0.5), IRON, "Metal", **kw)
    # Its back is what the players see from where they begin: lashed posts, two boards across, and the shield of somebody
    # who stood here before.
    for k, (x, y) in enumerate(((-4, 4), (0.2, 3.5), (4.1, 4.3))):
        p.post(f"Rope{k + 1}", (1.12, 0.55), (x, y, 0.4), ROPE, "Fabric", **kw)
    for k, (x, tilt) in enumerate(((-1.9, 34), (2.2, -34))):
        p.box(f"Cross{k + 1}", (0.6, 4.6, 0.24), (x, 2.5, 0.98 + 0.02 * k), SPLIT, "Wood", rotation=turn("Z", tilt), **kw)
    lean = turn("X", -16)
    facing = lean @ axes(right=(0, 0, 1), up=(0, 1, 0))
    p.cylinder("Shield", 0.3, 2.9, (0.1, 1.6, 1.75), CLOTH, "Wood", facing)["group"] = "Breaks"
    p.cylinder("ShieldRim", 0.2, 3.2, tuple(v(0.1, 1.6, 1.75) + lean @ v(0, 0, -0.1)), IRON, "Metal", facing)["group"] = "Breaks"
    p.cylinder("ShieldBoss", 0.5, 0.9, tuple(v(0.1, 1.6, 1.75) + lean @ v(0, 0, 0.12)), EDGE, "Metal", facing)["group"] = "Breaks"
    p.body = ((9.6, 5, 1.6), (0, 2.5, 0.1))
    p.finish()


def brazier():
    p = Piece("Brazier", "5 high. The point Flame is where fire and light belong; ArenaLight says how.")
    p.post("Foot", (2.8, 0.4), (0, 0, 0), IRON, "Metal")
    p.post("Stem", (0.8, 3), (0, 0.4, 0), IRON, "Metal")
    for k in range(3):
        around = turn("Y", 120 * k)
        x, _, z = around @ v(0, 0, -0.85)
        p.box(f"Leg{k + 1}", (0.35, 2.4, 0.5), (x, 1.35, z), EDGE, "Metal", rotation=around @ turn("X", 32))
    p.post("Neck", (1.3, 0.4), (0, 3.2, 0), EDGE, "Metal")
    p.post("Bowl", (2.6, 0.7), (0, 3.5, 0), IRON, "Metal")
    p.post("Rim", (3.4, 0.6), (0, 4.1, 0), EDGE, "Metal")
    p.post("Coal", (2.8, 0.3), (0, 4.55, 0), COAL, "Slate")
    for k, (x, z, s, a) in enumerate(((-0.5, -0.3, 1, 20), (0.6, 0.1, 0.8, 50), (0, 0.6, 0.7, 5))):
        p.box(f"Ember{k + 1}", (s, 0.5, s), (x, 4.95, z), FLAME if k == 0 else EMBER, "Neon", rotation=turn("Y", a))
    p.points["Flame"] = (0, 5.2, 0)
    p.body = ((2.4, 4.8, 2.4), (0, 2.4, 0))
    p.finish()


def banner():
    p = Piece("Banner", "6 wide, 13 long. Origin at the wall behind the rod, which is 0 high: hang it by that point.")
    p.cylinder("Rod", 6.4, 0.4, (0, 0, -0.8), IRON, "Metal")
    p.box("Cloth", (5, 9.4, 0.16), (0, -9.5, -0.8), CLOTH, "Fabric")
    p.box("Hem", (5, 0.8, 0.24), (0, -1.1, -0.8), IVORY, "Fabric")
    for side, x in (("Left", -2.2), ("Right", 2.2)):
        p.box("Fold" + side, (0.6, 9.4, 0.22), (x, -9.5, -0.8), FOLD, "Fabric")
    # Three torn tails of unequal length.
    for k, (x, w, h) in enumerate(((-1.7, 1.6, 2.8), (0, 1.8, 1.4), (1.7, 1.6, 3.6))):
        p.slope(f"Tail{k + 1}", (0.16, w, h), (x, -9.5 - h / 2, -0.8), CLOTH, "Fabric",
                rotation=axes(right=(0, 0, 1), up=(-1 if k == 0 else 1, 0, 0)))
    # The same mark as over the gate: a disc that one blow has split.
    front = axes(right=(0, 0, 1), up=(0, 1, 0))
    p.cylinder("Disc", 0.1, 3.6, (0, -5, -0.93), IVORY, "Fabric", front)
    p.cylinder("Hole", 0.1, 2.0, (0, -5, -0.99), CLOTH, "Fabric", front)
    p.box("Cut", (0.6, 5, 0.1), (0, -5, -1.05), CLOTH, "Fabric", rotation=turn("Z", -32))
    p.box("Blade", (0.22, 5.4, 0.1), (0, -5, -1.1), IVORY, "Fabric", rotation=turn("Z", -32))
    p.finish()


def banner_torn():
    p = Piece("BannerTorn", "What is left of a Banner, on a rod that hangs by one end.")
    tilt = turn("Z", -13)
    p.box("Rod", (6.4, 0.4, 0.4), (0, -0.7, -0.8), IRON, "Metal", rotation=tilt)
    p.box("Hem", (4.6, 0.8, 0.24), (-0.3, -1.3, -0.8), IVORY, "Fabric", rotation=tilt)
    p.box("Cloth", (3.2, 5.2, 0.16), (-0.9, -3.9, -0.8), CLOTH, "Fabric", rotation=turn("Z", -5))
    p.box("Fold", (0.6, 5.2, 0.22), (-2.3, -3.8, -0.8), FOLD, "Fabric", rotation=turn("Z", -5))
    for k, (x, y, w, h) in enumerate(((-1.7, -7.4, 1.6, 2.6), (0, -6.9, 1.4, 1.8))):
        p.slope(f"Tail{k + 1}", (0.16, w, h), (x, y, -0.8), CLOTH, "Fabric", rotation=axes(right=(0, 0, 1), up=(-1 if k == 0 else 1, 0, 0)))
    p.box("Rag", (1, 2.4, 0.16), (1.9, -3.1, -0.8), CLOTH, "Fabric", rotation=turn("Z", 9))
    p.finish()


# What the further layouts are made of ---------------------------------------------------------------------------

def side_door():
    p = Piece("SideDoor", "A wall with a door 6 wide, 9 high, for men only. The wings LeafA and LeafB swing inwards.")
    for side, x in (("Left", -6.5), ("Right", 6.5)):
        p.box("Body" + side, (7, 14, 6), (x, 0, 3), FACE, solid=True)
        p.box("Plinth" + side, (6.6, 2.6, 1), (x * 1.03, 0, -0.3), DARK, solid=True)
        p.box("Jamb" + side, (1.3, 9.2, 1.9), (x * 0.56, 0, -0.1), PALE)
    p.box("BodyTop", (6, 5, 6), (0, 9, 3), FACE, solid=True)
    p.box("Ledge", (20, 1.2, 7), (0, 14, 2.6), PALE, solid=True)
    p.box("Lintel", (9.4, 1.5, 2.2), (0, 9.2, -0.1), DARK)
    p.box("Band", (20, 0.7, 0.4), (0, 11.8, -0.1), IRON, "Metal")
    for leaf, side in (("LeafA", -1), ("LeafB", 1)):
        p.box(leaf + "Wood", (2.95, 8.9, 0.5), (side * 1.5, 0.1, 1.4), WOOD, "Wood", group=leaf)
        for k, y in enumerate((1.6, 6.4)):
            p.box(f"{leaf}Iron{k + 1}", (2.95, 0.7, 0.7), (side * 1.5, y, 1.4), IRON, "Metal", group=leaf)
        p.moves[leaf] = {"about": (side * 3, 0, 1.4), "axis": (0, 1, 0), "turn": side * 88}
    _upper(p)
    p.finish()


def chamber():
    p = Piece("Chamber", "What lies behind a gate: dark, 17 wide, 20 high, 18 long behind a wall 7 deep. Origin: the threshold of the gate.")
    for side in (-1, 1):
        p.box("Side", (1, 20, 18), (side * 9, 0, 16), NIGHT, solid=True)
    p.box("Back", (19, 20, 1), (0, 0, 25.5), NIGHT, solid=True)
    p.box("Roof", (19, 1, 19), (0, 20, 16.5), NIGHT)
    p.box("Ground", (17, 0.2, 25), (0, -0.16, 12.5), NIGHT, shadow=False)
    p.finish()


def cell():
    p = Piece("Cell", "The room behind a SideDoor: 8 wide, 10 high, 12 deep behind the wall. Three men wait in it.")
    for side in (-1, 1):
        p.box("Side" + ("Left" if side < 0 else "Right"), (1, 10, 12), (side * 4.5, 0, 12), NIGHT, solid=True)
    p.box("Back", (10, 10, 1), (0, 0, 18.5), NIGHT, solid=True)
    p.box("Roof", (10, 1, 13), (0, 10, 12.5), NIGHT)
    p.box("Ground", (8, 0.2, 18), (0, -0.16, 9), NIGHT, shadow=False)
    p.finish()


def _drum(p, name, d, h, y, color, **kw):
    return p.post(name, (d, h), (0, y, 0), color, "Slate" if color == DRUM else "SmoothPlastic", **kw)


def falling_pillar():
    p = Piece("FallingPillar", "A column 16 high that can be brought down. Falls turns about the front edge of the foot; Cracks show after the first "
                               "heavy blow; Rubble lies where it came down, low enough to walk over.")
    p.box("Plinth", (5.4, 1, 5.4), (0, 0, 0), SOOT)
    p.post("Stub", (4.3, 0.2), (0, 1, 0), DRUM)  # what stays is 1.2 high: feet step on it
    kw = dict(group="Falls")
    p.post("Base", (5, 0.8), (0, 1.2, 0), ASH, **kw)
    for k, (h, y) in enumerate(((4.2, 2), (4.2, 6.2), (3.8, 10.4))):
        p.post(f"Drum{k + 1}", (4.4 - 0.12 * k, h), (0, y, 0), (ASH, DRUM, ASH)[k], **kw)
    for k, y in enumerate((6.1, 10.3)):
        p.post(f"Joint{k + 1}", (4.52, 0.2), (0, y, 0), SHADE, **kw)
    p.post("Neck", (4.9, 0.5), (0, 14.2, 0), IRON, "Metal", **kw)
    p.box("Capital", (5.2, 1.5, 5.2), (0, 14.7, 0), ASH, **kw)
    for k in range(4):  # two on every side, because it may be struck from any
        around = turn("Y", 90 * k)
        for m, (x, y, h, tilt) in enumerate(((-0.35, 3.6, 2.4, 24), (0.3, 5.3, 1.8, -34))):
            p.box(f"Crack{2 * k + m + 1}", (0.26, h, 0.3), tuple(around @ v(x, y, -2.14)), SHADE, rotation=around @ turn("Z", tilt), group="Cracks")
    for k, (x, z, yaw, long) in enumerate(((0.2, -5, 4, 3.5), (-0.3, -9, -7, 3.6), (0.4, -13, 9, 3.4))):
        p.cylinder(f"Lying{k + 1}", long, 4.5, (x, -1.1, z), (ASH, DRUM, ASH)[k], "SmoothPlastic", turn("Y", yaw) @ FRONT)["group"] = "Rubble"
    p.box("LyingCapital", (5, 1.5, 3), (0.2, 0.4, -17), ASH, rotation=turn("Y", -12) @ turn("X", 7), group="Rubble")
    for k, (x, z, s, a) in enumerate(((-2.2, -7, 1.1, 20), (2.3, -11, 1.3, 50), (-1.9, -15, 1, 70))):
        p.box(f"Chip{k + 1}", (s, 0.9, s * 1.4), (x, 0.3, z), DRUM, rotation=turn("Y", a) @ turn("Z", 12), group="Rubble")
    p.hidden = ("Cracks", "Rubble")
    p.body = ((5, 16.2, 5), (0, 8.1, 0))
    p.moves["Falls"] = {"about": (0, 0, -2.7), "axis": (1, 0, 0), "turn": -90}
    p.finish()


def falling_stone():
    p = Piece("FallingStone", "Scars where stones have come down before. Stone waits 45 above and comes down; Shards lie there afterwards.")
    p.box("Scar1", (4.6, 0.2, 3.4), (0.2, -0.13, 0.1), DARK, rotation=None, shadow=False)
    p.box("Scar2", (3, 0.2, 4.8), (-0.3, -0.12, 0.3), DARK, shadow=False)
    kw = dict(group="Stone")
    p.box("Block", (4.4, 3.8, 4), (0, 47.2, 0), FACE, rotation=turn("Y", 20) @ turn("X", 24), **kw)
    p.box("Course", (4.5, 0.9, 4.1), (0, 47.6, 0), PALE, rotation=turn("Y", 20) @ turn("X", 24), **kw)
    p.box("Corner", (3, 3.2, 4.8), (0.3, 47, 0.2), STONE, rotation=turn("Y", -28) @ turn("Z", 31), **kw)
    for k, (x, z, w, h, a) in enumerate(((-1.6, -1.2, 2.2, 1.2, 15), (1.5, -1.5, 1.8, 1, 62), (1.7, 1.4, 2.3, 1.2, -25), (-1.4, 1.7, 1.7, 0.9, 40), (0, 0.1, 2, 1.1, 80))):
        p.slope(f"Shard{k + 1}", (w, h, w * 1.2), (x, h / 2 - 0.1, z), (FACE, STONE, PALE)[k % 3], rotation=turn("Y", a), group="Shards")
    p.hidden = ("Stone", "Shards")
    p.moves["Stone"] = {"by": (0, -45, 0)}
    p.finish()


def spikes():
    p = Piece("Spikes", "An iron plate 8 x 8 in the ground; the spikes come up through it where HazardMotion says that they harm.")
    p.box("Plate", (8, 0.2, 8), (0, -0.14, 0), PLATE, "Metal", shadow=False)
    gap, thick, high = SPIKE["gap"], SPIKE["thick"], SPIKE["height"]
    count = int((8 - thick) / gap) + 1  # as HazardMotion.spikes(size) sets them
    for i in range(count):
        for j in range(count):
            at = ((i - (count - 1) / 2) * gap, -high / 2 - 0.1, (j - (count - 1) / 2) * gap)
            p.slope(f"Spike{count * i + j + 1}", (thick, high, thick), at, EDGE, "Metal", rotation=turn("Y", 90 * ((i + j) % 4)), group="Spikes")
    p.moves["Spikes"] = {"by": (0, high + 0.1, 0)}
    p.finish()


def ring_gate():
    p = Piece("RingGate", "A grille 16 wide, 8 high that comes up out of a slot and parts the ring.")
    p.box("Slot", (17, 0.2, 2.2), (0, -0.14, 0), PLATE, "Metal", shadow=False)
    p.box("Gap", (16, 0.2, 0.9), (0, -0.12, 0), NIGHT, shadow=False)
    kw = dict(group="Grille")
    for k in range(6):
        x = 3 * k - 7.5
        p.box(f"Bar{k + 1}", (0.7, 7.1, 0.7), (x, -8.1, 0), IRON, "Metal", **kw)
        p.slope(f"Tip{k + 1}", (0.7, 0.9, 0.7), (x, -0.55, 0), EDGE, "Metal", rotation=turn("Y", 90 * (k % 2)), **kw)
    for k, y in enumerate((-6.9, -4.2, -1.9)):
        p.box(f"Rail{k + 1}", (16, 0.6, 0.5), (0, y, 0), EDGE, "Metal", **kw)
    p.moves["Grille"] = {"by": (0, 8.1, 0)}
    p.finish()


def spike_pit():
    p = Piece("SpikePit", "A pit 12 x 9 and 7 deep under two trapdoors. The ground has to leave it open; shut, the doors are the ground.")
    for name, size, at in (("Front", (13, 7, 0.5), (0, -7.05, -4.7)), ("Rear", (13, 7, 0.5), (0, -7.05, 4.7)),
                           ("Left", (0.5, 7, 9), (-6.2, -7.05, 0)), ("Right", (0.5, 7, 9), (6.2, -7.05, 0))):
        p.box("Lining" + name, size, at, SHADE)
    p.box("Bottom", (12, 0.3, 9), (0, -7.2, 0), NIGHT)
    for name, size, at in (("Front", (13.6, 0.2, 0.9), (0, -0.12, -4.9)), ("Rear", (13.6, 0.2, 0.9), (0, -0.12, 4.9)),
                           ("Left", (0.9, 0.2, 9), (-6.4, -0.12, 0)), ("Right", (0.9, 0.2, 9), (6.4, -0.12, 0))):
        p.box("Rim" + name, size, at, IRON, "Metal", shadow=False)
    for k in range(12):
        p.slope(f"Spike{k + 1}", (0.8, 3.4, 0.8), (3 * (k % 4) - 4.5, -5.3, 3 * (k // 4) - 3), EDGE, "Metal", rotation=turn("Y", 90 * (k % 4)))
    for leaf, side in (("LeafA", -1), ("LeafB", 1)):
        p.box(leaf + "Wood", (11.9, 0.45, 4.45), (0, -0.45, side * 2.24), WOOD, "Wood", group=leaf)
        for k, x in enumerate((-3.6, 3.6)):
            p.box(f"{leaf}Iron{k + 1}", (0.8, 0.2, 4.45), (x, -0.15, side * 2.24), PLATE, "Metal", group=leaf)
        p.moves[leaf] = {"about": (0, -0.2, side * 4.48), "axis": (1, 0, 0), "turn": -side * 86}
    p.finish()


def stump():
    p = Piece("Stump", "What stands of a broken column, 6 high.")
    p.box("Plinth", (5.4, 1.2, 5.4), (0, 0, 0), SOOT)
    p.post("Drum1", (4.4, 3), (0, 1.2, 0), DRUM)
    p.post("Joint", (4.52, 0.2), (0, 4.1, 0), SHADE)
    p.post("Drum2", (4.3, 1), (0, 4.2, 0), ASH)
    p.slope("Break1", (3, 1.2, 2.9), (-0.1, 5.75, 0.1), ASH, rotation=turn("Y", 25))
    p.slope("Break2", (1.7, 0.7, 1.7), (0.5, 5.5, -0.8), DRUM, rotation=turn("Y", 150))
    p.box("Fallen", (1.6, 1, 1.3), (2.9, 0.4, -2.6), ASH, rotation=turn("Y", 30) @ turn("X", 14))
    p.body = ((4.6, 6.2, 4.6), (0, 3.1, 0))
    p.finish()


def lying_column():
    p = Piece("LyingColumn", "A column that fell long ago, 15 long, sunk into the sand; 3.8 high: one looks over it and has to walk round it.")
    for k, (x, long, d, yaw, z) in enumerate(((-4.7, 5.2, 4.3, 0, 0), (0.6, 5, 4.2, 2, 0.05), (5.4, 3.6, 4.2, -7, -0.15))):
        p.cylinder(f"Drum{k + 1}", long, d, (x, 1.65, z), (ASH, DRUM, ASH)[k], "SmoothPlastic", turn("Y", yaw))
    for k, x in enumerate((-2.05, 3.35)):
        p.cylinder(f"Joint{k + 1}", 0.3, 3.9, (x, 1.62, 0), SHADE, "SmoothPlastic")
    p.box("Capital", (1.4, 4.9, 4.9), (-7.9, 1.5, 0), ASH, rotation=turn("X", 12))
    p.box("Chip1", (1.7, 1.1, 1.4), (6.2, 0.35, -2.6), DRUM, rotation=turn("Y", 35) @ turn("X", 12))
    p.box("Chip2", (1.2, 0.8, 1), (2.2, 0.3, 2.6), ASH, rotation=turn("Y", 65))
    p.body = ((15.8, 3.8, 4.1), (-0.7, 1.9, 0))
    p.finish()


def low_wall():
    p = Piece("LowWall", "A stone barrier 12 long, 4.2 high, 1.9 thick.")
    p.box("Foot", (12.2, 1, 2.5), (0, 0, 0), SOOT)
    p.box("Course1", (12, 1.6, 1.8), (0, 1, 0), BASALT)
    p.box("Course2", (11.6, 1, 1.7), (-0.1, 2.6, 0), DRUM)
    for k, (x, w, h, c) in enumerate(((-4.2, 3.2, 0.7, ASH), (-0.6, 3.6, 0.6, BASALT), (3.2, 3.4, 0.7, ASH))):
        p.box(f"Cap{k + 1}", (w, h, 2.1), (x, 3.6, 0), c)
    p.slope("Broken", (1.9, 1.2, 1.2), (5.4, 4, 0), DRUM, rotation=turn("Y", 90))
    for k, x in enumerate((-2.4, 2.4)):
        p.box(f"Clamp{k + 1}", (0.7, 1.9, 2.1), (x, 1.3, 0), IRON, "Metal")
    p.body = ((12, 4.2, 2), (0, 2.1, 0))
    p.finish()


def execution_post():
    p = Piece("ExecutionPost", "A post 8 high with shackles and what is left of a red cloth.")
    p.box("Stone", (3.4, 0.7, 3.4), (0, 0, 0), SOOT)
    p.box("Post", (1.2, 7.6, 1.2), (0, 0.6, 0), WOOD, "Wood")
    p.box("Head", (1.5, 0.8, 1.5), (0, 7.8, 0), IRON, "Metal")
    p.box("Beam", (4.6, 0.8, 0.8), (0, 6.3, 0), SPLIT, "Wood")
    for k, x in enumerate((-1.9, 1.9)):
        p.box(f"Chain{k + 1}", (0.18, 1.7, 0.18), (x, 4.6, -0.1), EDGE, "Metal", rotation=None)
        p.box(f"Shackle{k + 1}", (0.75, 0.5, 0.55), (x, 4.2, -0.1), IRON, "Metal")
    p.box("Cloth", (1.3, 1.6, 1.3), (0, 2.5, 0), CLOTH, "Fabric")
    p.body = ((1.6, 8.4, 1.6), (0, 4.2, 0))
    p.finish()


def scaffold():
    p = Piece("Scaffold", "The irons along the edges of a scaffold in two steps of 1.3: 15 x 15 below, 10 x 10 above. Looks only: the ground has the slabs.")
    for half, y in ((7.5, 1.3), (5, 2.6)):
        for k in range(4):
            around = turn("Y", 90 * k)
            p.box(f"Edge{k + 1}", (2 * half + 0.2, 0.5, 0.5), tuple(around @ v(0, y - 0.2, half - 0.14)), IRON, "Metal", rotation=around)
    for k in range(4):
        around = turn("Y", 90 * k + 45)
        p.box(f"Stain{k + 1}", (0.5, 0.2, 3.6), tuple(around @ v(0, 2.53, 4.2)), SOOT, rotation=around, **FLAT)
    p.finish()


def headsman_block():
    p = Piece("HeadsmanBlock", "The block: 3.4 wide, 2.4 high.")
    p.box("Foot", (3.8, 0.6, 2.8), (0, 0, 0), SOOT)
    p.box("BodyLeft", (1.2, 1.8, 2), (-1.1, 0.6, 0), BASALT)
    p.box("BodyRight", (1.2, 1.8, 2), (1.1, 0.6, 0), BASALT)
    p.box("BodyMiddle", (1.2, 1.2, 1.9), (0, 0.6, 0), SOOT)
    p.box("Clamp", (3.6, 0.4, 2.2), (0, 0.9, 0), IRON, "Metal")
    p.body = ((3.6, 2.4, 2.4), (0, 1.2, 0))
    p.finish()


def great_wheel():
    p = Piece("GreatWheel", "An iron wheel 15 across that hangs over the middle by eight chains from the walls, 20.4 above the ground: over the "
                            "head of the Colossus. Origin on the ground.")
    for k in range(8):
        around = turn("Y", 45 * k + 22.5)
        p.box(f"Rim{k + 1}", (6.5, 1.5, 1.3), tuple(around @ v(0, 21.2, 7)), IRON, "Metal", rotation=around)
        # from the rim up to the cornices, always over the piers between two segments
        low, high = v(0, 21.6, 7.6), v(0, 24.6, 50.6)
        way = high - low
        p.box(f"Chain{k + 1}", (0.32, 0.32, way.length), tuple(around @ ((low + high) / 2)), EDGE, "Metal",
              rotation=around @ turn("X", -math.degrees(math.atan2(way.y, way.z))))
    p.box("SpokeA", (13.4, 0.9, 1), (0, 20.7, 0), WOOD, "Wood")
    p.box("SpokeB", (1, 0.86, 13.4), (0, 20.72, 0), WOOD, "Wood")
    p.post("Hub", (3, 1.9), (0, 20.2, 0), IRON, "Metal")
    p.finish()


def gibbet():
    p = Piece("Gibbet", "A gibbet 13 high; its cage hangs towards -Z.")
    p.box("Stone", (3.6, 0.8, 3.6), (0, 0, 0), SOOT)
    p.box("Post", (1.4, 12.6, 1.4), (0, 0.6, 0), WOOD, "Wood")
    p.box("Arm", (1.1, 1.1, 6), (0, 12, -2.2), WOOD, "Wood")
    p.box("Brace", (0.8, 0.8, 4.2), (0, 10.6, -1.7), SPLIT, "Wood", rotation=turn("X", 45))
    p.box("Chain", (0.22, 2, 0.22), (0, 10.1, -4.4), EDGE, "Metal")
    p.box("CageTop", (2.2, 0.5, 2.2), (0, 9.6, -4.4), IRON, "Metal")
    p.box("CageFloor", (2.4, 0.5, 2.4), (0, 5.2, -4.4), IRON, "Metal")
    for k, (x, z) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
        p.box(f"CageBar{k + 1}", (0.3, 4, 0.3), (x, 5.7, -4.4 + z), IRON, "Metal")
    p.box("CageBand", (2.3, 0.3, 2.3), (0, 7.6, -4.4), IRON, "Metal")
    p.body = ((1.8, 12, 1.8), (0, 6, 0))
    p.finish()


def rubble():
    p = Piece("Rubble", "A heap of broken stone, 7 wide, 3 high: too high to step on, low enough to look over.")
    for k, (x, y, z, size, yaw, tilt, c) in enumerate(((-1.6, 0.9, 0.3, (3.4, 2.2, 3), 18, 10, BASALT), (1.5, 0.8, -0.6, (3, 2, 3.2), -32, -12, DRUM),
                                                       (0.2, 2, 0.4, (2.8, 1.6, 2.4), 55, 14, ASH), (-2.6, 0.4, -1.8, (1.6, 1.2, 1.4), 40, 0, SOOT))):
        p.box(f"Block{k + 1}", size, (x, y, z), c, rotation=turn("Y", yaw) @ turn("Z", tilt))
    p.slope("Slope1", (3, 1.6, 2.4), (0.3, 0.7, -2.2), SOOT, rotation=turn("Y", 8))
    p.slope("Slope2", (2.6, 1.8, 2), (2.7, 0.8, 1.6), BASALT, rotation=turn("Y", 215))
    p.body = ((6.4, 2.8, 4.8), (0, 1.4, 0))
    p.finish()


def collapse():
    p = Piece("Collapse", "The front of a gate that has come down: fills the opening, 18 wide, 13 high. Nobody comes through any more.")
    for k, (x, y, z, size, yaw, tilt, c) in enumerate((
            (-5, 2.6, -2, (7, 6, 6), 8, 8, DARK), (4.6, 2.4, -2.4, (7.4, 5.6, 6), -12, -7, FACE), (0, 5, -1, (8, 5, 5), 20, 12, STONE),
            (-4.4, 8, 0, (6, 4.4, 5), -14, -16, FACE), (4.6, 7.6, 0, (6.4, 4.6, 5), 16, 14, STONE), (0.4, 10.6, 0.6, (7, 4, 4.4), -6, 7, STONE),
            (-7.6, 1.2, -6, (3.4, 2.8, 3), 34, 9, BASALT), (1.4, 1.2, -6.4, (3.6, 2.6, 3.2), 60, -10, SOOT))):
        p.box(f"Block{k + 1}", size, (x, y, z), c, rotation=turn("Y", yaw) @ turn("Z", tilt))
    p.box("Lintel", (2.6, 15, 3), (-1.6, 6.2, -4.4), PALE, rotation=turn("Z", 58) @ turn("Y", 10))
    p.box("Iron", (0.7, 12, 0.7), (4.6, 6, -4.6), IRON, "Metal", rotation=turn("Z", -28) @ turn("X", 14))
    for k, (x, z, w, h, a) in enumerate(((5.8, -6, 4, 2.6, 25), (-3.6, -7, 4.4, 2, -12), (8, -3.4, 3, 3.4, 70))):
        p.slope(f"Slope{k + 1}", (w, h, w * 0.8), (x, h / 2 - 0.1, z), (DARK, STONE, FACE)[k], rotation=turn("Y", a))
    p.body = ((17, 12, 9), (0, 6, -2.4))
    p.finish()


def dais():
    p = Piece("Dais", "The stone edge of a platform 20 x 14, 5 high, with its ramp 16 long towards +X. Looks only: the ground has the slabs.")
    for side, z in (("Front", -7.1), ("Rear", 7.1)):
        p.box("Cornice" + side, (20.8, 0.8, 0.5), (0, 4.25, z), ASH)
        p.box("Foot" + side, (20.6, 1, 0.4), (0, 0, z), SOOT)
    p.box("CorniceEnd", (0.5, 0.8, 14.6), (-10.15, 4.25, 0), ASH)
    p.box("FootEnd", (0.4, 1, 14.4), (-10.1, 0, 0), SOOT)
    for k, z in enumerate((-6, 6)):  # beside the ramp, which is 10 wide
        p.box(f"CorniceRamp{k + 1}", (0.5, 0.8, 2.4), (10.15, 4.25, z), ASH)
    slope = turn("Z", -17.354)
    for k, z in enumerate((-5.2, 5.2)):
        p.box(f"Kerb{k + 1}", (16.9, 0.9, 0.5), (18, 2.35, z), ASH, rotation=slope)
    for k, (x, y, w, z) in enumerate(((-5, 2.4, 3.4, -7), (3.6, 1.6, 2.8, -7), (5, 2.6, 3, 7), (-3, 1.7, 3.2, 7))):
        p.box(f"Stone{k + 1}", (w, 1.3, 0.35), (x, y, z), DRUM)
    p.finish()


# The ground: a few large quiet shapes. Feet and shadows are read on it, and a pattern would flicker under a moving camera.
SAND, PAVING, SEAM = (172, 148, 114), (132, 120, 108), (80, 72, 70)
KERB = 0.7
FLAT = dict(shadow=False)


def _disc(p, name, radius, lift, color, material="SmoothPlastic"):
    p.post(name, (radius * 2, 0.2), (0, lift - 0.2, 0), color, material, **FLAT)


def _way(p, gates, far, near):
    """Paved ways from the gates (0 is towards +Z, on to the left) to `near` studs from the middle, each between two kerbs:
    without them the bare edge is a hair of shadow that breaks up at a flat angle."""
    for g in gates:
        around, long = turn("Y", 90 * g), far - near
        for name, x, wide, lift in (("Way", 0, 14, 0.06), ("WayKerb", -7 - KERB / 2, KERB, 0.07), ("WayKerb", 7 + KERB / 2, KERB, 0.07)):
            p.box(name, (wide, 0.2, long), tuple(around @ v(x, lift - 0.1, near + long / 2)), PAVING if wide > 1 else SEAM, rotation=around, **FLAT)


def ring_floor():
    p = Piece("RingFloor", "The Old Ring: sand inside a kerb, paved ways from the four gates to a ring round the middle. Looks only; the floor itself is a slab.")
    _disc(p, "Kerb", 43.5, 0.02, SEAM)
    _disc(p, "Sand", 42.5, 0.04, SAND, "Sand")
    _way(p, (0, 1, 2, 3), 50.27339, 9)
    _disc(p, "Ring", 12, 0.08, SEAM)
    _disc(p, "Middle", 11.2, 0.1, PAVING)
    p.finish()


def broken_floor():
    p = Piece("BrokenFloor", "The Broken Colosseum: sand round a wide paved middle that has cracked across.")
    _disc(p, "Kerb", 43.5, 0.02, SEAM)
    _disc(p, "Sand", 42.5, 0.04, SAND, "Sand")
    _disc(p, "Ring", 20.7, 0.06, SEAM)
    _disc(p, "Middle", 20, 0.08, PAVING)
    for k, (x, z, long, a) in enumerate(((-3, 1, 39, 24), (6.5, -8, 21, -52), (-9, 8.5, 18, 80))):
        p.box(f"Crack{k + 1}", (0.4, 0.2, long), (x, -0.01, z), SEAM, rotation=turn("Y", a), **FLAT)
    p.finish()


def execution_floor():
    p = Piece("ExecutionFloor", "The Execution Grounds: two paved ways that cross between the four pits. Boxes only, because the pits are holes in the ground.")
    p.box("WayLong", (9, 0.2, 88), (0, -0.14, 0), PAVING, **FLAT)
    for side in (-1, 1):
        p.box("WayShort", (39.5, 0.2, 9), (side * 24.25, -0.14, 0), PAVING, **FLAT)
        for end in (-1, 1):
            p.box("Kerb", (KERB, 0.2, 39.5), (side * 4.85, -0.13, end * 24.25), SEAM, **FLAT)
            p.box("Kerb", (39.5, 0.2, KERB), (end * 24.25, -0.13, side * 4.85), SEAM, **FLAT)
    p.finish()


def fallen_floor():
    p = Piece("FallenFloor", "The Fallen Arena: sand that has covered the middle; ways from the three gates that are left, broken off early.")
    _disc(p, "Kerb", 43.5, 0.02, SEAM)
    _disc(p, "Sand", 42.5, 0.04, SAND, "Sand")
    _way(p, (1, 2, 3), 50.273, 35)
    p.finish()


PIECES = (ring_floor, broken_floor, execution_floor, fallen_floor, chamber, wall, wall_broken, wall_gap, banner_torn, scaffold, headsman_block, great_wheel, gibbet, gate, pillar, barricade, brazier, banner, side_door, cell, falling_pillar, falling_stone, spikes, ring_gate, spike_pit, stump,
          lying_column, low_wall, execution_post, rubble, collapse, dais)
