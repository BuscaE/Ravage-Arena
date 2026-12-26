"""The Colosseum: warm stone held together by cold iron."""
from .kit import Piece, axes, turn, v

STONE, PALE, DARK, SHADE = (190, 162, 124), (212, 186, 146), (142, 118, 92), (52, 44, 46)
FACE = (170, 143, 110)  # the lower wall, behind the bodies: quieter than what lies above it
BASALT, ASH, SOOT = (108, 101, 101), (148, 138, 130), (76, 70, 73)  # the pillars: darker than sand and wall, to be found at a glance
IRON, EDGE = (66, 72, 88), (116, 124, 142)
WOOD, SPLIT, ROPE = (104, 70, 46), (142, 102, 66), (158, 142, 112)
CLOTH, FOLD, IVORY = (132, 30, 36), (96, 22, 30), (228, 214, 182)
COAL, EMBER, FLAME = (40, 34, 36), (255, 190, 84), (255, 222, 138)  # golden: orange is the colour of wounds, and only theirs


def wall():
    p = Piece("Wall", "20 wide, 26 high. Its front face is z = 0; the buttress stands on its right end and hides the seam.")
    p.box("Body", (20, 14, 6), (0, 0, 3), FACE, solid=True)
    p.box("Plinth", (20, 2.6, 1), (0, 0, -0.3), DARK, solid=True)
    p.box("Ledge", (20, 1.2, 7), (0, 14, 2.6), PALE, solid=True)
    p.box("Band", (20, 0.7, 0.4), (0, 11.8, -0.1), IRON, "Metal")
    # A few stones stand out of the face; enough to give it a scale, too few to flicker.
    for k, (x, y, w, c) in enumerate(((-5.4, 8.6, 3.4, PALE), (3.6, 9.4, 2.6, DARK), (-1.2, 4.6, 3, DARK), (6.6, 5.4, 3.2, PALE))):
        p.box(f"Stone{k + 1}", (w, 1.5, 0.3), (x, y, -0.05), c)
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
    p.finish()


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
        p.post(f"Post{k + 1}", (0.9, h), (x, 0, 0.4), WOOD, "Wood", solid=True, **kw)
    for k, (y, w, tilt, c) in enumerate(((0.9, 10, 1.5, WOOD), (2.2, 9.4, -2, SPLIT), (3.5, 9.8, 2.5, WOOD), (4.6, 7.4, -3, SPLIT))):
        p.box(f"Plank{k + 1}", (w, 1.05, 0.4), ((-0.4, 0.3, 0, -0.8)[k], y, -0.2), c, "Wood", rotation=turn("Z", tilt), solid=True, **kw)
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
    p.finish()


def brazier():
    p = Piece("Brazier", "5 high. The point Flame is where fire and light belong; ArenaLight says how.")
    p.post("Foot", (2.8, 0.4), (0, 0, 0), IRON, "Metal", solid=True)
    p.post("Stem", (0.8, 3), (0, 0.4, 0), IRON, "Metal", solid=True)
    for k in range(3):
        around = turn("Y", 120 * k)
        x, _, z = around @ v(0, 0, -0.85)
        p.box(f"Leg{k + 1}", (0.35, 2.4, 0.5), (x, 1.35, z), EDGE, "Metal", rotation=around @ turn("X", 32))
    p.post("Neck", (1.3, 0.4), (0, 3.2, 0), EDGE, "Metal")
    p.post("Bowl", (2.6, 0.7), (0, 3.5, 0), IRON, "Metal", solid=True)
    p.post("Rim", (3.4, 0.6), (0, 4.1, 0), EDGE, "Metal", solid=True)
    p.post("Coal", (2.8, 0.3), (0, 4.55, 0), COAL, "Slate")
    for k, (x, z, s, a) in enumerate(((-0.5, -0.3, 1, 20), (0.6, 0.1, 0.8, 50), (0, 0.6, 0.7, 5))):
        p.box(f"Ember{k + 1}", (s, 0.5, s), (x, 4.95, z), FLAME if k == 0 else EMBER, "Neon", rotation=turn("Y", a))
    p.points["Flame"] = (0, 5.2, 0)
    p.finish()


def banner():
    p = Piece("Banner", "6 wide, 13 long. Origin at the wall behind the rod, which is 0 high: hang it by that point.")
    p.cylinder("Rod", 6.4, 0.4, (0, 0, -0.8), IRON, "Metal")
    for side, x in (("Left", -3.3), ("Right", 3.3)):
        p.cylinder("Knob" + side, 0.5, 0.9, (x, 0, -0.8), EDGE, "Metal")
    for side, x in (("Left", -2.2), ("Right", 2.2)):
        p.box("Hook" + side, (0.4, 0.5, 1), (x, 0.1, -0.4), IRON, "Metal")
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


PIECES = (wall, gate, pillar, barricade, brazier, banner)
