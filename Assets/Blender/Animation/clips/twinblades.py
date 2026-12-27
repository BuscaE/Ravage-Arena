"""TwinBlades: whoever carries them is never done. Every cut leaves the other blade already drawn back, so that the next one
only has to be let go. The left hand plays RightCut's twin mirrored (LeftCut), and so do the feet: he walks with his cuts."""
from . import Clip, merged
from .katana import GUARD as BEHIND_ONE
from .move import RUN, RUN_KEYS, WALK, WALK_KEYS, carried
from .stances import TWINS as IDLE
from .stances import breathing

# Out of the shoulder, flat, and past: the other blade opens while this one closes.
CUT = [
    (0.00, IDLE),
    (0.05, dict(hips=(0.03, -0.26, -0.03), hips_r=(-32, 10, 3))),
    (0.07, dict(chest=(-30, 14, 5), head=(-3, 6, 0))),
    (0.075, dict(R=(0.66, 0.04, 0.0), RE=42, RB=(-122, 18, "R"), L=(-0.16, -0.16, 0.70), LE=30, LB=(-64, 14, "F"), arc=0)),
    (0.07, dict(LF=(0.08, 0.24, 6, 4, 0.03), RF=(0.12, -0.24, 38, 8))),
    (0.12, dict(hips=(0.03, -0.27, -0.03), hips_r=(-34, 10, 3), LF=(0.085, 0.42, 4, -8, 0.045))),
    (0.165, dict(LF=(0.09, 0.52, 3, 0, 0), hips=(0.0, -0.28, 0.05), hips_r=(-12, 8, -1), arc=1)),
    (0.17, dict(chest=(-28, 9, 2), R=(0.58, 0.0, 0.58), RE=26, L=(0.30, -0.24, 0.52), LB=(-10, 14, "L"))),
    # the short blade passes close before him: the shoulder stays behind the hand until it is through
    (0.225, dict(hips=(-0.01, -0.30, 0.10), hips_r=(4, 7, -2), chest=(-12, 6, -2), R=(-0.02, 0.0, 0.95), RE=20)),
    (0.26, dict(RF=(0.10, -0.32, 26, 46))),
    (0.28, dict(hips=(-0.02, -0.31, 0.15), hips_r=(23, 9, -4), chest=(14, 10, -5), R=(-0.62, -0.06, 0.60), RE=32, L=(0.62, -0.06, 0.16), LE=42, LB=(96, 16, "B"))),
    (0.30, dict(arc=1)),
    # here the left hand could go: shoulder open, blade behind it
    (0.34, dict(hips=(-0.03, -0.30, 0.18), hips_r=(34, 11, -5), chest=(30, 15, -7), R=(-0.70, -0.14, 0.38), RE=44, RB=(118, -4, "B"), L=(0.66, 0.02, 0.02), LB=(118, 18, "R"), head=(6, 6, 0), arc=0)),
    (0.40, dict(hips=(0.0, -0.25, 0.10), hips_r=(10, 11, -2), chest=(16, 15, -3), R=(-0.44, -0.34, 0.46), RE=38, RB=(80, 6, "B"), L=(0.52, -0.18, 0.26), LB=(60, 26, "B"), RF=IDLE["RF"][:3] + (18, 0.05))),
    (0.455, dict(RF=IDLE["RF"], LF=(0.09, 0.40, 6, 0, 0.0))),
    (0.47, dict(hips_r=(-6, 11, 0), chest=(-2, 15, 0), R=(0.12, -0.48, 0.48), RB=(40, 18, "L"), L=(0.18, -0.18, 0.60), LB=(-10, 36, "L"), head=(1, 5, 0))),
    (0.49, dict(LF=(0.09, 0.27, 7, 2, 0.03))),
    (0.52, IDLE),
]

# Both at once: up like wings, and closed across them like shears.
CROSS = [
    (0.00, IDLE),
    (0.07, dict(hips=(0.0, -0.24, -0.05), hips_r=(-14, 6, 1))),
    (0.10, dict(chest=(-12, -2, 2), head=(0, 9, 0))),
    (0.125, dict(R=(0.54, 0.66, -0.04), RE=52, RB=(-146, 50, "R"), L=(0.52, 0.66, 0.0), LE=52, LB=(146, 50, "R"), arc=0)),
    (0.12, dict(LF=(0.08, 0.24, 6, 6, 0.03), RF=(0.12, -0.24, 36, 20))),
    (0.18, dict(hips=(0.0, -0.12, -0.05), hips_r=(-16, 1, 1), chest=(-13, -8, 2), RB=(-152, 46, "R"), LB=(152, 46, "R"), LF=(0.08, 0.40, 4, -10, 0.07))),
    (0.235, dict(LF=(0.09, 0.55, 3, 0, 0), hips=(0.0, -0.21, 0.07), hips_r=(-6, 9, 0), arc=1)),
    (0.24, dict(chest=(-8, 10, 0), R=(0.46, 0.36, 0.60), RE=30, L=(0.46, 0.30, 0.64), LE=30, LB=(70, 44, "B"), head=(0, 7, 0))),
    (0.305, dict(hips=(0.0, -0.30, 0.16), hips_r=(6, 15, -1), chest=(4, 18, -1), R=(-0.05, 0.0, 0.92), RE=20, L=(0.02, -0.20, 0.86), LE=24, LB=(-14, 4, "L"))),
    (0.34, dict(RF=(0.10, -0.32, 26, 48))),
    (0.37, dict(hips=(-0.01, -0.34, 0.19), hips_r=(14, 19, -2), chest=(10, 24, -3), R=(-0.52, -0.42, 0.62), RE=30, L=(-0.36, -0.44, 0.70), LE=32, LB=(-78, -14, "F"))),
    (0.39, dict(arc=1)),
    # closed: the arms crossed low before him, face over them
    (0.45, dict(hips=(-0.01, -0.36, 0.20), hips_r=(16, 20, -2), chest=(13, 28, -3), R=(-0.58, -0.50, 0.40), RE=38, RB=(108, -30, "B"), L=(-0.46, -0.46, 0.60), LE=40, LB=(-104, -8, "F"), head=(3, 14, 0), arc=0)),
    (0.52, dict(hips=(-0.01, -0.355, 0.195), hips_r=(15, 20, -2), chest=(12, 27, -3), RF=(0.10, -0.32, 26, 44))),
    (0.60, dict(hips=(0.0, -0.28, 0.10), hips_r=(2, 15, -1), chest=(4, 21, -1), R=(-0.20, -0.56, 0.48), RB=(66, -6, "B"), L=(-0.12, -0.40, 0.62), LB=(-62, 12, "F"), RF=IDLE["RF"][:3] + (18, 0.05))),
    (0.66, dict(RF=IDLE["RF"], LF=(0.09, 0.42, 6, 0, 0))),
    (0.69, dict(hips=(0.0, -0.22, 0.05), hips_r=(-7, 12, 0), chest=(-4, 16, 0), R=(0.18, -0.52, 0.46), RE=36, RB=(36, 14, "L"), L=(0.12, -0.36, 0.60), LE=38, LB=(-34, 26, "L"), head=(0, 6, 0))),
    (0.72, dict(LF=(0.09, 0.29, 7, 2, 0.035))),
    (0.77, IDLE),
]

# Gone from where he was: folded onto the rear leg, then stretched out along the ground with one blade before him and the other
# far behind.
DART = [
    (0.00, IDLE),
    (0.08, dict(hips=(0.02, -0.29, -0.09), hips_r=(-30, 10, 2))),
    (0.11, dict(chest=(-24, 12, 3), head=(-2, 6, 0), L=(-0.10, -0.06, 0.74), LE=28, LB=(-40, 10, "L"))),
    (0.13, dict(R=(0.30, 0.32, -0.10), RE=52, RB=(0, 0, "D"), arc=0)),
    (0.12, dict(LF=(0.08, 0.20, 6, 8, 0.03), RF=(0.12, -0.24, 36, 26))),
    (0.18, dict(hips=(0.02, -0.31, -0.11), hips_r=(-34, 10, 2), chest=(-27, 12, 3), R=(0.32, 0.34, -0.15), RE=52, RB=(0, 0, "D"), arc=0)),
    (0.20, dict(LF=(0.085, 0.52, 4, -12, 0.09))),
    (0.245, dict(LF=(0.09, 0.74, 3, 0, 0), hips=(0.0, -0.25, 0.10), hips_r=(-14, 13, 0), arc=1)),
    (0.255, dict(chest=(-12, 10, 1), R=(-0.10, 0.36, 0.20), RE=40, RB=(0, 0, "L"), L=(0.42, -0.24, 0.20), LE=34, LB=(70, 6, "B"))),
    (0.33, dict(hips=(0.0, -0.235, 0.27), hips_r=(6, 12, -1), chest=(8, 8, -2), R=(0.0, 0.08, 0.90), RE=18, RB=(0, 0, "L"), L=(0.50, -0.12, -0.60), LE=24, LB=(158, 8, "R"), RF=(0.10, -0.40, 24, 58))),
    (0.38, dict(hips=(0.0, -0.24, 0.31), hips_r=(11, 13, -2), chest=(11, 9, -3), R=(-0.02, 0.10, 0.94), RE=16, RB=(0, 0, "L"), L=(0.48, -0.06, -0.68), LB=(166, 10, "R"), head=(0, 7, 0), arc=1)),
    (0.42, dict(RB=(0, -1, "L"))),
    (0.46, dict(hips=(0.0, -0.25, 0.30), hips_r=(10, 14, -2), chest=(10, 10, -3), R=(-0.02, 0.05, 0.89), RE=18, RB=(0, -2, "L"), RF=(0.10, -0.40, 24, 56), arc=0)),
    (0.50, dict(R=(0.06, -0.10, 0.74), RE=26, RB=(4, 2, "L"), L=(0.48, -0.22, -0.40), LB=(140, 10, "R"))),
    (0.56, dict(hips=(0.0, -0.28, 0.16), hips_r=(-2, 15, 0), chest=(0, 16, 0), R=(0.16, -0.34, 0.54), RE=32, RB=(14, 12), L=(0.44, -0.40, 0.12), LE=38, LB=(60, 18, "B"), RF=IDLE["RF"][:3] + (22, 0.06), head=(0, 6, 0))),
    (0.64, dict(hips=(0.0, -0.23, 0.07), hips_r=(-8, 12, 0), R=(0.28, -0.48, 0.48), RE=35, RB=(24, 20), L=(0.26, -0.34, 0.54), LE=36, LB=(0, 32, "L"), RF=IDLE["RF"], LF=(0.09, 0.50, 5, 0, 0))),
    (0.70, dict(LF=(0.09, 0.34, 7, 2, 0.045))),
    (0.76, dict(LF=IDLE["LF"])),
    (0.80, IDLE),
]

# One blade meets the blow, the other waits below it with its point on the opponent. The trunk is the Katana's to the number:
# the guard table was fitted on it.
GUARD = merged(BEHIND_ONE, dict(L=(0.12, -0.36, 0.54), LE=36, LB=(-20, 26, "U"), RF=(0.11, -0.25, 32, 14), LF=(0.09, 0.25, 7, 2), both=0))
PROWL = dict(hips=(0, -0.14, 0.03), hips_r=(-6, 9, 0), chest=(-3, 13, 0), head=(0, 4, 0))

CLIPS = [
    Clip("TwinBlades_Idle", (2.4,), breathing(IDLE, 2.4, 3.0, 0.012, shift=0.026, sway=0.016, point=4), loop=True),
    Clip("TwinBlades_Guard", (2.4,), breathing(GUARD, 2.4, 1.4, 0.008), loop=True),
    # he prowls: the trunk level and low, the blades take turns in front
    carried("TwinBlades_Walk", WALK, WALK_KEYS, IDLE, [
        (0.05, dict(R=(0.30, -0.54, 0.38), RE=36, RB=(20, 16, "D"), L=(0.02, -0.12, 0.66), LE=36, LB=(-32, 43, "U"))),
        (0.30, dict(R=(0.30, -0.50, 0.45), RE=36, RB=(25, 22, "D"), L=(0.05, -0.15, 0.62), LE=36, LB=(-29, 39, "U"))),
        (0.55, dict(R=(0.28, -0.45, 0.53), RE=36, RB=(28, 28, "D"), L=(0.08, -0.19, 0.57), LE=36, LB=(-26, 35, "U"))),
        (0.80, dict(R=(0.30, -0.50, 0.45), RE=36, RB=(25, 22, "D"), L=(0.05, -0.15, 0.62), LE=36, LB=(-29, 39, "U"))),
    ], **PROWL),
    # both arms left behind, the blades like a tail: from the front there is only a head coming
    carried("TwinBlades_Run", RUN, RUN_KEYS, IDLE, [
        (0.04, dict(R=(0.44, -0.70, -0.36), RE=20, RB=(-160, -4, "D"), L=(0.44, -0.76, -0.22), LE=20, LB=(160, -10, "U"))),
        (0.29, dict(R=(0.44, -0.74, -0.29), RE=20, RB=(-158, -10, "D"), L=(0.44, -0.74, -0.29), LE=20, LB=(158, -10, "U"))),
        (0.54, dict(R=(0.44, -0.76, -0.22), RE=20, RB=(-160, -10, "D"), L=(0.44, -0.70, -0.36), LE=20, LB=(160, -4, "U"))),
        (0.79, dict(R=(0.44, -0.74, -0.29), RE=20, RB=(-158, -10, "D"), L=(0.44, -0.74, -0.29), LE=20, LB=(158, -10, "U"))),
    ], hips=(0, -0.09, 0.08), hips_r=(0, 14, 0), chest=(0, 16, 0), head=(0, -4, 0)),
    Clip("TwinBlades_RightCut", (0.17, 0.28, 0.52), CUT, lunge=1.3, left=(0.07, 0.165), right=(0.34, 0.455)),
    Clip("TwinBlades_LeftCut", (0.17, 0.28, 0.52), CUT, lunge=1.3, left=(0.07, 0.165), right=(0.34, 0.455)),
    Clip("TwinBlades_Cross", (0.24, 0.37, 0.77), CROSS, lunge=1.5, left=(0.12, 0.235), right=(0.52, 0.66)),
    Clip("TwinBlades_Dart", (0.25, 0.38, 0.80), DART, lunge=3.2, left=(0.12, 0.245), right=(0.46, 0.64)),
]
