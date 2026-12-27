"""Standing poses the clips start and end in."""
import math

TAU = 2 * math.pi

# Empty hands that still want to fight: low, weight on the front foot, fists before the chin, the left one leading.
UNARMED = dict(
    hips=(0.0, -0.14, 0.03), hips_r=(-16, 7, 0), chest=(-8, 13, 0), head=(0, 3, 0),
    R=(-0.22, 0.12, 0.46), RE=20, RT=0, L=(-0.24, 0.20, 0.60), LE=18, LT=0,
    RF=(0.08, -0.28, 36, 14), LF=(0.05, 0.25, 6), arc=0, both=0)

# The right arm is gone: that side turned away and guarded, the good shoulder and its hand towards the opponent.
ONE_ARM = dict(
    hips=(0.01, -0.17, 0.02), hips_r=(-26, 9, 2), chest=(-16, 18, 3), head=(0, 5, 0),
    R=(0.06, -0.95, 0.02), RE=10, RT=0, L=(-0.22, 0.24, 0.58), LE=20, LT=0,
    RF=(0.10, -0.31, 44, 12), LF=(0.05, 0.27, 4), arc=0, both=0)

# Nothing left but the legs: wide and low, the trunk leans in and balances what the arms no longer can.
ARMLESS = dict(
    hips=(0.0, -0.19, 0.03), hips_r=(-10, 12, 0), chest=(-4, 25, 0), head=(0, 6, 0),
    R=(0.16, -0.95, -0.06), RE=15, RT=0, L=(0.16, -0.95, -0.06), LE=15, LT=0,
    RF=(0.14, -0.25, 34, 12), LF=(0.12, 0.25, 12), arc=0, both=0)

# Side on, left foot and left hand towards the opponent, knees bent; the hilt beside the ribs, the point at their eyes.
LONGSWORD = dict(
    hips=(-0.02, -0.095, -0.02), hips_r=(-34, 4, 1), chest=(-14, 5, 2), head=(0, 3, 0),
    R=(0.50, -0.62, 0.22), RE=20, RB=(-74, -25), L=(-0.10, -0.22, 0.62), LE=34, LT=0,
    RF=(0.13, -0.32, 42, 0), LF=(0.07, 0.31, 4), arc=0, both=0)


# The blade upright beside the right cheek, both hands at the shoulder, the right elbow out; light on bent knees, the trunk
# straight and turned a little away. From behind it stands above the shoulder where the other weapons hang low.
KATANA = dict(
    hips=(0.0, -0.13, 0.01), hips_r=(-4, 4, 0), chest=(-18, 5, 3), head=(0, 3, 0),
    R=(-0.18, 0.08, 0.46), RE=52, RB=(-172, 72, "F"), L=(-0.40, -0.20, 0.50), LE=30, LT=0,
    RF=(0.05, 0.26, 4), LF=(0.07, -0.32, 18, 18), arc=0, both=1)

# Wide, and leaning away from the weight behind the right hip: the haft trails back and down, its head a hand above the
# ground, the left hand on the butt in front.
HAMMER = dict(
    hips=(0.0, -0.14, 0.03), hips_r=(-30, 8, -3), chest=(-14, 11, -3), head=(0, 6, 0),
    R=(0.10, -0.74, 0.06), RE=36, RB=(-146, -30, "L"), L=(-0.40, -0.62, 0.36), LE=40, LT=0,
    RF=(0.17, -0.29, 44), LF=(0.14, 0.31, 8), arc=0, both=1)
# Nobody near: the head stands on the ground beside the foot, the arm hangs on the haft, the other hand is on the hip.
HAMMER_AT_REST = dict(
    hips=(-0.05, -0.02, 0.0), hips_r=(-8, -1, 3), chest=(6, 1, -5), head=(4, 1, 0),
    R=(0.40, -0.86, 0.10), RE=16, RB=(-72, -44, "D"), L=(0.34, -0.66, -0.02), LE=96, LT=0,
    RF=(0.12, 0.05, 26), LF=(0.05, -0.05, 14), arc=0, both=0)

# Under a hammer ten times its size: straight up beside the head, leaning on the shoulder, deep in the knees.
HAMMER_GROWN = dict(
    hips=(0.03, -0.24, 0.05), hips_r=(-22, 10, 0), chest=(-10, 6, 2), head=(0, 2, 0),
    R=(-0.06, -0.14, 0.44), RE=58, RB=(-168, 76, "R"), L=(-0.30, -0.50, 0.40), LE=40, LT=0,
    RF=(0.18, -0.30, 42), LF=(0.17, 0.30, 12), arc=0, both=1)

# On the shoulder like an axe, its flat side to the front so that everybody sees how large it is; tall, the other hand idle.
CLEAVER = dict(
    hips=(0.0, -0.09, 0.01), hips_r=(-20, 3, 2), chest=(-10, 4, 2), head=(0, 5, 0),
    R=(-0.02, -0.33, 0.46), RE=30, RB=(-160, 53, "R"), L=(0.26, -0.84, 0.06), LE=34, LT=0,
    RF=(0.14, -0.27, 40), LF=(0.12, 0.25, 8), arc=0, both=0)

# A wall with a point: the shield before the near half of the body, the spear upright beside it like a flagstaff. When it comes
# down, it is meant for somebody.
SPEAR = dict(
    hips=(-0.01, -0.085, -0.01), hips_r=(-28, 3, 1), chest=(-14, 4, 1), head=(0, 3, 0),
    R=(0.26, -0.64, 0.40), RE=24, RB=(-24, 68, "R"), L=(-0.12, -0.94, 0.18), LE=-107, LT=155,
    RF=(0.12, -0.29, 40, 0), LF=(0.07, 0.27, 4), arc=0, both=0)

# A short blade wants to get close: low and square behind the free arm, the hilt at the hip and the point at their belly.
GLADIUS = dict(
    hips=(0.0, -0.17, 0.02), hips_r=(-30, 9, 1), chest=(-10, 13, 1), head=(0, 4, 0),
    R=(0.34, -0.66, 0.34), RE=24, RB=(6, 12), L=(-0.22, -0.14, 0.60), LE=42, LT=0,
    RF=(0.14, -0.34, 44, 8), LF=(0.08, 0.30, 6), arc=0, both=0)

# Two blades: folded low over both feet, nearly square, so that either side can go first. Both points lie in front of the
# chest like the arms of a mantis.
TWINS = dict(
    hips=(0.0, -0.21, 0.03), hips_r=(-9, 11, 0), chest=(-6, 15, 0), head=(0, 5, 0),
    R=(0.30, -0.50, 0.46), RE=36, RB=(26, 22, "D"), L=(0.04, -0.14, 0.64), LE=34, LB=(-30, 40, "U"),
    RF=(0.11, -0.22, 30, 14), LF=(0.09, 0.21, 8, 4), arc=0, both=0)

# On the right leg alone.
BALANCE = dict(
    hips=(0.11, -0.07, 0.0), hips_r=(0, 4, 3), chest=(0, 8, -7), head=(0, 3, 0),
    R=(0.52, -0.62, 0.10), RE=40, RT=0, L=(0.66, -0.42, 0.16), LE=46, LT=0,
    RF=(-0.045, 0.0, 6), LF=(0.02, 0.12, 6, 0, 0.42), arc=0, both=0)

# The same without a weapon: lower, the hands up and still wide enough to balance with.
BALANCE_UNARMED = dict(
    hips=(0.11, -0.13, 0.01), hips_r=(0, 8, 3), chest=(0, 15, -7), head=(0, 5, 0),
    R=(0.10, 0.02, 0.52), RE=30, RT=0, L=(0.24, 0.12, 0.54), LE=34, LT=0,
    RF=(-0.045, 0.0, 6), LF=(0.02, 0.06, 6, 0, 0.40), arc=0, both=0)

# Hands up without a weapon: where reactions end when nothing else is known.
READY = dict(
    hips=(0.0, -0.09, 0.0), hips_r=(-16, 4, 0), chest=(-6, 10, 0), head=(0, 2, 0),
    R=(-0.05, -0.36, 0.50), RE=26, RT=0, L=(-0.05, -0.30, 0.56), LE=24, LT=0,
    RF=(0.08, -0.25, 34), LF=(0.05, 0.24, 6), arc=0, both=0)


def breathing(stance, length, chest=2.0, rise=0.010, shift=0.0, point=0.0, sway=0.0):
    """A stance that lives: the chest fills, the weight shifts a little, the hands follow late.
    shift: leg lengths the weight goes to the front foot and back, once per loop while the chest fills twice.
    point: degrees the weapon's point wanders, a slow eight in front of the opponent.
    sway: leg lengths the weight goes from one foot to the other while the chest stays over them."""
    def add(name, *d):
        return tuple(a + b for a, b in zip(stance[name], d))

    def wave(name, at, cycles, *d):
        return at, name, cycles, d
    # every part as a sum of slow waves: (lag, entry, waves per loop, amplitude)
    breaths = 2 if shift else 1
    waves = [
        wave("hips", 0.00, breaths, 0.006, -rise / 2, 0.006), wave("hips_r", 0.00, breaths, 0.75, 0.25, 0.4),
        wave("chest", -0.05, breaths, -0.5, -chest / 2, -0.3), wave("head", -0.02, breaths, 0, 0.3, 0),
        wave("R", 0.05, breaths, 0.004, 0.011, 0.0), wave("L", 0.05, breaths, 0.006, 0.013, 0.0),
    ]
    if shift:
        waves += [
            wave("hips", 0.0, 1, 0.3 * shift, -0.35 * shift, shift), wave("hips_r", 0.03, 1, 70 * shift, 30 * shift, 40 * shift),
            wave("chest", 0.07, 1, -40 * shift, 60 * shift, -40 * shift), wave("L", 0.10, 1, 0.0, 0.5 * shift, 0.8 * shift),
            wave("R", 0.12, 1, 0.0, -0.4 * shift, 0.6 * shift),
        ]
    if sway:
        waves += [wave("hips", 0.0, 1, sway, -0.1 * sway, 0.0), wave("chest", 0.0, 1, 0.0, 0.0, 90 * sway)]
    if "RB" in stance:
        waves += [wave("RB", 0.10, breaths, 0.75, 1.5 + 0.6 * point), wave("RB", 0.35, 1, point, 0.0)]
    count = 6 * breaths
    keys = [(0, stance)]
    for name in {w[1]: None for w in waves}:
        for i in range(count + 1):
            u, total = i / count, [0.0] * (2 if name == "RB" else 3)
            for lag, _, cycles, d in (w for w in waves if w[1] == name):
                # starts and ends as the stance itself: only what a wave has gained since the seam counts
                now = math.sin(TAU * (cycles * u - lag)) + math.sin(TAU * lag)
                for j, x in enumerate(d):
                    total[j] += x * now
            keys.append((u * length, {name: add(name, *total) + tuple(stance[name][len(total):])}))
    return keys
