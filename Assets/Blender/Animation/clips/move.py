"""Standing and getting about with empty hands. The feet of Move_Walk and Move_Run serve every weapon: only how a foot is
lifted and rolls is used, its way over the ground follows the real speed. Phase 0 is the touch-down of the right foot."""
from . import Clip, merged, mirrored, shifted
from .stances import ARMLESS, ONE_ARM, READY, UNARMED, breathing

WALK, RUN = 1.0, 0.65  # seconds of a cycle
WALK_STANCE, RUN_STANCE = 0.62, 0.38


def stepping(length, foot, half):
    """A cycle from the right foot's keys and the body's keys of the right half; the left half mirrors them."""
    keys = []
    for at, (out, z, toe, heel, lift) in foot:
        keys.append((at * length, dict(RF=(out, z, toe, heel, lift))))
        keys.append(((at + 0.5) % 1 * length, dict(LF=(out, z, toe, heel, lift))))
    for at, pose in half:
        keys.append((at * length, pose))
        keys += shifted([(at * length, mirrored(pose))], length / 2, length)
    return keys


def foot(stance, reach, *swing):
    """The planted part runs straight back; swing keys: phase, forward (share of reach), heel, lift."""
    return [(0, (0.02, reach, 4, swing[0][0], 0)), (0.16 * stance, (0.02, reach * 0.68, 4, 0, 0)),
            (0.62 * stance, (0.02, -reach * 0.24, 4, swing[0][1], 0)), (stance, (0.02, -reach, 6, swing[0][2], 0)),
            *((p, (0.02, reach * z, 5, heel, lift)) for p, z, heel, lift in swing[1:])]


walk_feet = foot(WALK_STANCE, 0.42, (-20, 4, 38), (0.74, -0.55, 40, 0.07), (0.88, 0.55, 2, 0.085), (0.96, 1.02, -18, 0.03))
run_feet = foot(RUN_STANCE, 0.5, (-6, 12, 58), (0.50, -0.85, 74, 0.20), (0.66, 0.0, 48, 0.30), (0.84, 0.95, 6, 0.17),
                (0.94, 1.08, -8, 0.05))

# The hips turn with the leg that reaches, the shoulders against them; the weight falls onto the foot and is lifted over it.
walk_body = [
    (0.00, dict(hips=(0, -0.075, 0), hips_r=(10, 2, 0), chest=(-23, 4, 0), head=(0, 1, 0))),
    (0.10, dict(hips=(0.028, -0.100, 0))),
    (0.13, dict(chest=(-17, 7, 3), head=(0, 2, 0))),
    (0.30, dict(hips=(0.042, -0.035, 0), hips_r=(0, 2, -5), chest=(0, 3, 5), head=(0, 0, -0.5))),
    (0.03, dict(R=(0.12, -0.92, -0.20), RE=20, L=(0.08, -0.84, 0.34), LE=20)),
]
run_body = [
    (0.00, dict(hips=(0, -0.100, 0.08), hips_r=(14, 8, 0), chest=(-26, 10, 0), head=(0, 4, 0))),
    (0.17, dict(hips=(0.024, -0.165, 0.09), hips_r=(7, 10, -4), chest=(-12, 13, 5), head=(0, 6, -1))),
    (0.42, dict(hips=(0.0, -0.050, 0.08), hips_r=(-12, 7, 1), chest=(21, 9, -1), head=(0, 2, 0))),
    (0.02, dict(R=(0.24, -0.60, -0.40), RE=30, L=(0.02, -0.36, 0.54), LE=38)),
    (0.25, dict(R=(0.17, -0.70, 0.02), RE=30, L=(0.14, -0.68, 0.12), LE=30)),
]


def body_only(keys, *drop):
    return [(t, {n: v for n, v in p.items() if n not in drop}) for t, p in keys]


WALK_KEYS = stepping(WALK, walk_feet, walk_body)
RUN_KEYS = stepping(RUN, run_feet, run_body)


def carried(name, length, keys, stance, own, **by):
    """A weapon's walk or run: legs and trunk of the plain one, arms of its own. by: what the trunk adds all the way
    through, so that one who is ready to fight walks lower and further turned than one who is not. Whatever `own` moves
    is its alone."""
    kept = body_only(leaning(keys, **by), *{n for _, p in own for n in p})
    return Clip(name, (length,), kept + [(at * length, p) for at, p in own], loop=True,
                Stance=RUN_STANCE if length == RUN else WALK_STANCE)


def leaning(keys, **by):
    """Keys of a cycle with something added all the way through."""
    return [(t, {n: tuple(a + b for a, b in zip(v, by[n])) if n in by else v for n, v in p.items()}) for t, p in keys]


def empty(name, stance, walk, run, pumping, sway, **idle):
    """Idle, walk and run without a weapon. walk, run: how much lower and further forward than an upright body; walking
    keeps the hands where the stance has them, running swings those named in `pumping`."""
    hands = ("R", "RE", "L", "LE")
    up = {n: stance[n] for n in hands}

    def bobbing(rise):
        x, y, z = stance["R"]
        u, v, w = stance["L"]
        return dict(R=(x, y + rise, z - rise), L=(u, v + rise, w + rise))
    walking = [(at * WALK, pose) for at, pose in ((0.05, up), (0.05, bobbing(-0.025)), (0.30, bobbing(0.02)), (0.55, bobbing(-0.025)), (0.80, bobbing(0.02)))]
    still = [n for n in hands if n[0] not in pumping]
    return [
        Clip(name + "_Idle", (idle["length"],), breathing(stance, idle["length"], idle["chest"], idle["rise"], sway=sway), loop=True),
        Clip(name + "_Walk", (WALK,), body_only(leaning(WALK_KEYS, **walk), *hands) + walking, loop=True, Stance=WALK_STANCE),
        Clip(name + "_Run", (RUN,), body_only(leaning(RUN_KEYS, **run), *still) + [(0, {n: stance[n] for n in still})], loop=True, Stance=RUN_STANCE),
    ]


# Over the shoulder, as if the body stayed upright: Moves.roll turns it over while it is a ball, and sets the feet down where
# they stay. The weapon lies across the way of the roll, so that it turns about itself.
ACROSS = dict(R=(0.0, -0.36, 0.46), RE=40, RB=(-88, 4, "D"), L=(-0.10, -0.40, 0.46), LE=40, LT=0)
ROLL = [
    (0.00, merged(READY, ACROSS)),
    (0.06, dict(hips=(0, -0.30, 0.08), hips_r=(-14, 26, 4), chest=(18, 34, 8), head=(0, 34, 0), RF=(0.06, -0.30, 24, 40), LF=(0.05, 0.22, 4))),
    # a ball: knees at the chest, chin on it, one shoulder in front
    (0.13, dict(hips=(0, -0.42, 0.0), hips_r=(-16, 34, 6), chest=(20, 50, 8), head=(0, 126, 0), RF=(0.02, 0.06, 6, 20, 0.18), LF=(0.02, 0.18, 6, 10, 0.19))),
    (0.29, dict(hips=(0, -0.42, 0.0), hips_r=(-14, 34, 4), chest=(16, 50, 6), head=(0, 122, 0), RF=(0.02, 0.06, 6, 20, 0.18), LF=(0.02, 0.20, 6, 0, 0.18))),
    # the left foot comes down first and takes the weight
    (0.41, dict(hips=(0, -0.36, 0.0), hips_r=(-22, 16, 0), chest=(-4, 26, 2), head=(0, 10, 0), LF=(0.05, 0.27, 4, 0, 0), RF=(0.09, -0.16, 24, 34, 0.04))),
    (0.47, dict(hips=(0, -0.27, 0.02), RF=(0.09, -0.27, 34, 24, 0))),
    (0.55, merged(READY, ACROSS)),
]

CLIPS = [
    Clip("Move_Roll", (0.55,), ROLL),
    *empty("Unarmed", UNARMED, dict(hips=(0, -0.07, 0.02), hips_r=(-8, 5, 0), chest=(-6, 9, 0), head=(0, 2, 0)),
           dict(hips=(0, -0.03, 0.02), hips_r=(0, 4, 0), chest=(0, 6, 0), head=(0, 2, 0), R=(0, 0.10, 0.04), L=(0, 0.10, 0.04)), "RL", 0.014,
           length=2.6, chest=2.5, rise=0.014),
    *empty("OneArm", ONE_ARM, dict(hips=(0, -0.09, 0.02), hips_r=(-14, 7, 1), chest=(-12, 13, 2), head=(0, 3, 0)),
           dict(hips=(0, -0.04, 0.02), hips_r=(-6, 5, 0), chest=(-8, 10, 2), head=(0, 3, 0), L=(0, 0.10, 0.04)), "L", 0.010,
           length=2.0, chest=4.5, rise=0.018),
    *empty("Armless", ARMLESS, dict(hips=(0, -0.10, 0.03), hips_r=(-4, 9, 0), chest=(-2, 19, 0), head=(0, 4, 0)),
           dict(hips=(0, -0.05, 0.03), hips_r=(0, 7, 0), chest=(0, 15, 0), head=(0, 4, 0)), "", 0.030,
           length=2.4, chest=4.0, rise=0.016),
    Clip("Move_Walk", (WALK,), WALK_KEYS, loop=True, Stance=WALK_STANCE),
    Clip("Move_Run", (RUN,), RUN_KEYS, loop=True, Stance=RUN_STANCE),
]
