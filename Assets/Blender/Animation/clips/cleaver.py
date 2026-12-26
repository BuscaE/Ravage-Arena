"""The Executioner's cleaver: carried on the shoulder like an axe, and never in a hurry. He heaves it up with the whole back,
and in Execute and Reap he gives ground to make room for a blade as long as he is tall: the rear foot plants, the weight goes
back onto it, and the front foot comes to it while the blade falls."""
from . import Clip, merged
from .move import RUN, RUN_KEYS, WALK, WALK_KEYS, carried
from .stances import CLEAVER as IDLE
from .stances import breathing

EXECUTE = [
    (0.00, IDLE),
    # the other hand comes to it, the knees take the weight
    (0.18, dict(hips=(0.03, -0.20, -0.02), hips_r=(-20, 12, 0), chest=(-10, 15, 0), head=(0, 4, 0), R=(-0.16, -0.38, 0.50), RB=(-166, 50, "R"), both=1)),
    # up it goes, out of the legs
    (0.34, dict(hips=(0.03, -0.05, -0.04), hips_r=(-18, -2, 0), chest=(-8, -8, 0), R=(-0.48, 0.34, 0.50), RE=34, RB=(-170, 66, "R"), arc=0)),
    (0.48, dict(hips=(0.02, 0.0, -0.06), hips_r=(-12, -9, 0), chest=(-5, -22, 0), head=(0, -6, 0), R=(-0.60, 0.74, 0.14), RE=30, RB=(178, 62, "R"))),
    # and stands there, broadside, for everybody to see; when it turns its edge to them it falls
    (0.62, dict(hips=(0.02, 0.02, -0.05), hips_r=(-10, -9, 0), chest=(-4, -25, 0), R=(-0.60, 0.77, 0.08), RB=(178, 58, "R"), arc=0)),
    (0.76, dict(hips=(0.02, -0.04, -0.02), hips_r=(-6, -2, 0), chest=(-2, -18, 0), RB=(178, 50, "U"), arc=1)),
    (0.84, dict(R=(-0.62, 0.66, 0.40), RE=26)),
    (0.91, dict(hips=(0.0, -0.17, 0.08), hips_r=(0, 16, 0), chest=(0, 8, 0), R=(-0.62, 0.38, 0.64), RE=22, head=(0, 4, 0))),
    (0.96, dict(hips=(0.0, -0.27, 0.12), hips_r=(1, 24, 0), chest=(1, 20, 0), R=(-0.62, 0.32, 0.68))),
    (1.00, dict(hips=(0.0, -0.32, 0.14), hips_r=(2, 28, 0), chest=(2, 28, 0), R=(-0.62, 0.05, 0.75), RE=24, head=(0, 10, 0), arc=1)),
    # it lands; the back takes it, nothing moves for a moment
    (1.07, dict(hips=(0.0, -0.37, 0.12), hips_r=(2, 31, 0), chest=(2, 34, 0), R=(-0.62, -0.02, 0.74), RB=(6, -30), head=(0, 16, 0))),
    (1.18, dict(hips=(0.0, -0.33, 0.12), hips_r=(2, 28, 0), chest=(2, 29, 0), head=(0, 10, 0), arc=0)),
    (1.34, dict(hips=(0.0, -0.32, 0.12), hips_r=(0, 27, 0), chest=(0, 28, 0), R=(-0.62, 0.0, 0.74), RB=(6, -30))),
    # drawn back out of what it is stuck in, then over the shoulder again
    (1.52, dict(hips=(0.02, -0.22, 0.03), hips_r=(-12, 14, 0), chest=(-6, 14, 0), head=(0, 4, 0), R=(-0.42, -0.24, 0.62), RE=30, RB=(-8, 6))),
    (1.68, dict(hips=(0.02, -0.14, 0.0), hips_r=(-18, 4, 0), chest=(-9, 3, 0), R=(-0.26, -0.24, 0.56), RE=30, RB=(-30, 62, "F"), both=1)),
    (1.82, dict(R=(-0.12, -0.30, 0.50), RB=(-120, 72, "R"), both=0.4)),
    (1.95, IDLE),
]

# As the hammer's, but he steps away from it.
REAP = [
    (0.00, IDLE),
    (0.16, dict(hips=(0.05, -0.20, -0.05), hips_r=(-36, 9, 3), chest=(-20, 12, 5), head=(-2, 5, 0), R=(-0.10, -0.34, 0.44), RE=36, RB=(-160, 44, "R"), both=1)),
    # off the shoulder and out behind him
    (0.36, dict(hips=(0.10, -0.25, -0.12), hips_r=(-56, 8, 6), chest=(-38, 10, 10), R=(-0.36, -0.12, 0.60), RE=34, RB=(-156, 18, "R"), arc=0, head=(-8, 6, 0))),
    (0.50, dict(hips=(0.10, -0.24, -0.14), hips_r=(-58, 8, 6), chest=(-46, 10, 11), RB=(-158, 12, "R"))),
    (0.58, dict(hips=(0.06, -0.22, -0.08), hips_r=(-44, 9, 3), arc=0.8)),
    (0.67, dict(hips=(0.0, -0.27, -0.02), hips_r=(-22, 13, 0), chest=(-46, 12, 7), R=(-0.50, -0.12, 0.62), RE=30, arc=1)),
    (0.79, dict(hips=(0.0, -0.29, 0.05), hips_r=(4, 14, -2), chest=(-34, 15, 2), R=(-0.56, -0.12, 0.58), RE=28, head=(0, 5, 0))),
    (0.92, dict(hips=(-0.04, -0.28, 0.12), hips_r=(40, 13, -8), chest=(16, 17, -11), R=(-0.62, -0.10, 0.78), RE=28, head=(7, 7, 0))),
    (1.02, dict(hips=(-0.07, -0.25, 0.14), hips_r=(48, 14, -10), chest=(24, 20, -12), R=(-0.56, -0.18, 0.80), RE=30, RB=(118, -10, "B"), arc=1)),
    # its weight turns him further than he wants
    (1.16, dict(hips=(-0.08, -0.27, 0.12), hips_r=(50, 16, -9), chest=(24, 24, -10), R=(-0.56, -0.24, 0.74), RB=(112, -20, "B"), arc=0, head=(5, 8, 0))),
    (1.28, dict(hips=(-0.05, -0.22, 0.06), hips_r=(34, 12, -5), chest=(16, 16, -6), R=(-0.54, -0.18, 0.66), RE=32, RB=(80, 2, "B"), both=1)),
    # the way it came, across in front of him, and up onto the shoulder
    (1.40, dict(hips=(0.0, -0.16, 0.02), hips_r=(6, 7, 0), chest=(2, 7, 0), R=(-0.42, -0.20, 0.62), RE=34, RB=(16, 10, "L"))),
    (1.50, dict(hips=(0.03, -0.14, 0.0), hips_r=(-14, 5, 2), chest=(-10, 5, 3), R=(-0.26, -0.32, 0.56), RB=(-62, 22, "F"), both=1, head=(0, 4, 0))),
    (1.61, dict(R=(-0.10, -0.36, 0.48), RB=(-128, 40, "R"), both=0.3)),
    (1.72, IDLE),
]

# The one with which he comes closer: across from the right shoulder to the left knee.
CLEAVE = [
    (0.00, IDLE),
    (0.16, dict(hips=(0.04, -0.19, -0.04), hips_r=(-32, 9, 3), chest=(-18, 10, 5), head=(-2, 5, 0), R=(-0.12, -0.30, 0.46), RE=36, RB=(-164, 50, "R"), both=1)),
    (0.38, dict(hips=(0.08, -0.12, -0.12), hips_r=(-48, 0, 5), chest=(-32, -8, 9), R=(-0.40, 0.26, 0.54), RE=34, RB=(-158, 46, "R"), arc=0, head=(-6, 4, 0))),
    (0.50, dict(hips=(0.09, -0.11, -0.13), hips_r=(-50, -1, 5), chest=(-38, -10, 10), R=(-0.44, 0.32, 0.48), RB=(-160, 42, "R"))),
    (0.60, dict(hips=(0.05, -0.16, 0.0), hips_r=(-38, 6, 2), arc=0.8)),
    (0.69, dict(hips=(0.0, -0.24, 0.10), hips_r=(-20, 11, 0), chest=(-40, 4, 7), R=(-0.50, 0.10, 0.62), RE=30, arc=1)),
    (0.80, dict(hips=(0.0, -0.28, 0.17), hips_r=(4, 14, -2), chest=(-28, 14, 2), R=(-0.56, -0.06, 0.60), RE=28, head=(0, 5, 0))),
    (0.91, dict(hips=(-0.04, -0.30, 0.24), hips_r=(34, 16, -6), chest=(14, 22, -8), R=(-0.62, -0.18, 0.74), RE=28, head=(6, 9, 0))),
    (1.01, dict(hips=(-0.06, -0.31, 0.25), hips_r=(42, 18, -8), chest=(20, 28, -9), R=(-0.58, -0.30, 0.74), RE=30, RB=(106, -34, "B"), arc=1)),
    (1.16, dict(hips=(-0.06, -0.30, 0.22), hips_r=(40, 19, -7), chest=(18, 29, -8), R=(-0.56, -0.32, 0.72), RB=(100, -36, "B"), arc=0, head=(5, 10, 0))),
    (1.32, dict(hips=(-0.04, -0.23, 0.12), hips_r=(26, 13, -4), chest=(12, 18, -5), R=(-0.54, -0.20, 0.66), RE=32, RB=(74, -10, "B"), both=1)),
    (1.43, dict(hips=(0.0, -0.17, 0.04), hips_r=(4, 8, 0), chest=(2, 9, 0), R=(-0.42, -0.22, 0.62), RE=34, RB=(12, 8, "L"))),
    (1.53, dict(hips=(0.03, -0.14, 0.01), hips_r=(-14, 5, 2), chest=(-10, 5, 3), R=(-0.26, -0.32, 0.56), RB=(-62, 22, "F"), both=1, head=(0, 4, 0))),
    (1.64, dict(R=(-0.10, -0.36, 0.48), RB=(-128, 40, "R"), both=0.3)),
    (1.75, IDLE),
]


def stepping_back(keys, rear, front, wide=0.0):
    """Feet of a blow that gives ground: when the rear foot goes and stands, when the front one does. The way itself comes
    from `lunge`, these keys lift them."""
    (a, b), (c, d) = rear, front
    end = keys[-1][0]
    RF, LF = IDLE["RF"], IDLE["LF"]

    def on(foot, forward=0.0, lift=0.0, pitch=0):
        return (foot[0], foot[1] + forward, foot[2], pitch, lift)
    return keys + [
        (a, dict(RF=on(RF))), ((a + b) / 2, dict(RF=on(RF, -wide / 2, 0.075, 10))), (b, dict(RF=on(RF, -wide))),
        (c, dict(LF=on(LF), RF=on(RF, -wide))), ((c + d) / 2, dict(LF=on(LF, 0, 0.035, -8))), (d, dict(LF=on(LF))),
        (end - 0.45, dict(RF=on(RF, -wide))), (end - 0.33, dict(RF=on(RF, -wide / 2, 0.05, 8))), (end - 0.20, dict(RF=on(RF)))]


def stepping_up(keys, front, rear):
    """The front foot goes first and the rear one follows it."""
    (a, b), (c, d) = front, rear
    RF, LF = IDLE["RF"], IDLE["LF"]

    def on(foot, lift=0.0, pitch=0):
        return (foot[0], foot[1], foot[2], pitch, lift)
    return keys + [(a, dict(LF=on(LF))), ((a + b) / 2, dict(LF=on(LF, 0.09, -6))), (b, dict(LF=on(LF))),
                   (b, dict(RF=on(RF, 0, 24))), (c, dict(RF=on(RF, 0, 40))), ((c + d) / 2, dict(RF=on(RF, 0.05, 14))), (d, dict(RF=on(RF)))]


CLIPS = [
    Clip("Cleaver_Idle", (4.4,), breathing(IDLE, 4.4, 5.0, 0.016, shift=0.016, sway=0.012), loop=True),
    # like a man who has all day: the shoulders roll over every step
    carried("Cleaver_Walk", WALK, WALK_KEYS, IDLE, [
        (0.00, dict(hips=(-0.03, -0.085, 0.01), hips_r=(6, 4, 3), chest=(-20, 4, 4), head=(0, 5, 0))),
        (0.12, dict(hips=(0.05, -0.150, 0.01), chest=(-16, 8, 7))),
        (0.32, dict(hips=(0.06, -0.055, 0.01), hips_r=(-10, 3, -5), chest=(-4, 3, 2))),
        (0.50, dict(hips=(0.03, -0.085, 0.01), hips_r=(-24, 4, -3), chest=(6, 4, -4))),
        (0.62, dict(hips=(-0.05, -0.150, 0.01), chest=(4, 8, -6))),
        (0.82, dict(hips=(-0.06, -0.055, 0.01), hips_r=(-8, 3, 5), chest=(-8, 3, -2))),
        (0.14, dict(R=(-0.02, -0.36, 0.45), RE=30, RB=(-160, 50, "R"), both=0)),
        (0.38, dict(R=(-0.02, -0.31, 0.46), RE=30, RB=(-160, 55, "R"))),
        (0.64, dict(R=(-0.02, -0.36, 0.45), RE=30, RB=(-160, 50, "R"))),
        (0.88, dict(R=(-0.02, -0.31, 0.46), RE=30, RB=(-160, 55, "R"))),
        (0.02, dict(L=(0.24, -0.84, 0.22), LE=26)),
        (0.50, dict(L=(0.26, -0.84, -0.14), LE=26)),
    ]),
    carried("Cleaver_Run", RUN, RUN_KEYS, IDLE, [
        (0.05, dict(R=(-0.08, -0.34, 0.44), RE=34, RB=(-162, 48, "R"), both=1)),
        (0.28, dict(R=(-0.08, -0.29, 0.46), RE=34, RB=(-160, 53, "R"))),
        (0.55, dict(R=(-0.08, -0.34, 0.44), RE=34, RB=(-162, 48, "R"))),
        (0.78, dict(R=(-0.08, -0.29, 0.46), RE=34, RB=(-160, 53, "R"))),
    ], hips=(0, -0.05, 0.02), hips_r=(-4, 5, 0), chest=(-6, 8, 0), head=(0, 4, 0)),
    Clip("Cleaver_Execute", (0.82, 1.00, 1.95), stepping_back(EXECUTE, (0.36, 0.58), (0.68, 0.93)), lunge=-0.8, right=(0.38, 0.56), left=(0.70, 0.92)),
    Clip("Cleaver_Reap", (0.68, 0.92, 1.72), stepping_back(REAP, (0.24, 0.44), (0.56, 0.82), 0.06), lunge=-0.8, right=(0.26, 0.42), left=(0.58, 0.80)),
    Clip("Cleaver_Cleave", (0.70, 0.91, 1.75), stepping_up(CLEAVE, (0.44, 0.68), (0.80, 1.04)), lunge=0.8, left=(0.46, 0.66), right=(0.82, 1.02)),
]
