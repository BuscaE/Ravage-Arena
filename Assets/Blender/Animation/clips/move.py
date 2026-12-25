"""Standing and getting about with empty hands. The feet of Move_Walk and Move_Run serve every weapon: only how a foot is
lifted and rolls is used, its way over the ground follows the real speed. Phase 0 is the touch-down of the right foot."""
from . import Clip, mirrored, shifted
from .stances import ARMLESS, ONE_ARM, UNARMED, breathing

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

walk_body = [
    (0.00, dict(hips=(0, -0.060, 0), hips_r=(6, 1, 0), chest=(-9, 3, 0), head=(0, 1, 0))),
    (0.10, dict(hips=(0.022, -0.075, 0))),
    (0.28, dict(hips=(0.034, -0.035, 0), hips_r=(0, 1, -3), chest=(0, 2, 2.5), head=(0, 0, -0.5))),
    (0.03, dict(R=(0.12, -0.92, -0.20), RE=20, L=(0.08, -0.84, 0.34), LE=20)),
]
run_body = [
    (0.00, dict(hips=(0, -0.085, 0.07), hips_r=(11, 5, 0), chest=(-20, 7, 0), head=(0, 3, 0))),
    (0.17, dict(hips=(0.02, -0.135, 0.08), hips_r=(5, 6, -3), chest=(-9, 9, 4), head=(0, 4, -1))),
    (0.42, dict(hips=(0.0, -0.045, 0.07), hips_r=(-9, 4, 1), chest=(16, 6, -1), head=(0, 1, 0))),
    (0.02, dict(R=(0.24, -0.62, -0.34), RE=30, L=(0.02, -0.42, 0.48), LE=38)),
    (0.25, dict(R=(0.17, -0.70, 0.02), RE=30, L=(0.14, -0.68, 0.12), LE=30)),
]


def body_only(keys, *drop):
    return [(t, {n: v for n, v in p.items() if n not in drop}) for t, p in keys]


WALK_KEYS = stepping(WALK, walk_feet, walk_body)
RUN_KEYS = stepping(RUN, run_feet, run_body)
LEGS = ("R", "RE", "L", "LE")


def carried(name, length, keys, stance, own):
    """A weapon's walk or run: legs and trunk of the plain one, arms of its own."""
    kept = body_only(keys, *(LEGS if any("L" in p for _, p in own) else LEGS[:2]))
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
        Clip(name + "_Idle", (idle["length"],), swaying(breathing(stance, idle["length"], idle["chest"], idle["rise"]), idle["length"], sway), loop=True),
        Clip(name + "_Walk", (WALK,), body_only(leaning(WALK_KEYS, **walk), *hands) + walking, loop=True, Stance=WALK_STANCE),
        Clip(name + "_Run", (RUN,), body_only(leaning(RUN_KEYS, **run), *still) + [(0, {n: stance[n] for n in still})], loop=True, Stance=RUN_STANCE),
    ]


def swaying(keys, length, by):
    """The weight goes from one foot to the other while the chest stays over them."""
    if not by:
        return keys
    _, stance = keys[0]
    (x, y, z), (yaw, lean, tilt) = stance["hips"], stance["chest"]
    return keys + [(at * length, dict(hips=(x + side * by, y - 0.006, z), chest=(yaw, lean + 1, tilt + side * by * 90)))
                   for at, side in ((0.25, 1), (0.75, -1))]


CLIPS = [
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
