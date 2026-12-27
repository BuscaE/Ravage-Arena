"""Gladius: short and handy. He works from close by, so nothing swings far: a small coil, the step, the hips, and the point is
back on the opponent before the arm of a longsword would have come round."""
from . import Clip
from .move import RUN, RUN_KEYS, WALK, WALK_KEYS, carried
from .stances import GLADIUS as IDLE
from .stances import breathing

# Flat across the belly, out of the elbow and the hips.
CUT = [
    (0.00, IDLE),
    (0.07, dict(hips=(0.04, -0.24, -0.06), hips_r=(-48, 9, 4))),
    (0.10, dict(chest=(-30, 13, 6), head=(-4, 5, 0))),
    (0.11, dict(R=(0.60, 0.06, -0.04), RE=44, RB=(-132, 22, "R"), L=(-0.10, 0.0, 0.80), LE=30, arc=0)),
    (0.11, dict(LF=(0.06, 0.28, 4, 4, 0.03), RF=(0.13, -0.34, 50, 2))),
    (0.17, dict(hips=(0.045, -0.25, -0.07), hips_r=(-51, 9, 4), chest=(-32, 13, 6), RB=(-136, 20, "R"), arc=0)),
    (0.18, dict(LF=(0.07, 0.46, 2, -10, 0.05))),
    (0.235, dict(LF=(0.08, 0.56, 2, 0, 0), hips=(0.0, -0.26, 0.06), hips_r=(-8, 9, -1), arc=1)),
    (0.24, dict(chest=(-26, 12, 3), R=(0.64, 0.0, 0.48), RE=26, L=(0.36, -0.36, 0.40))),
    (0.31, dict(hips=(-0.02, -0.28, 0.14), hips_r=(12, 10, -3), chest=(0, 11, -2), R=(0.05, 0.02, 0.95), RE=20, head=(4, 4, 0))),
    (0.35, dict(RF=(0.11, -0.40, 32, 46), L=(0.60, -0.24, -0.20), LE=46)),
    (0.38, dict(hips=(-0.03, -0.29, 0.17), hips_r=(30, 12, -5), R=(-0.60, -0.08, 0.60), RE=30)),
    (0.40, dict(arc=1)),
    # it ends at the far shoulder, the elbow still bent: from there it can come back at once
    (0.44, dict(hips=(-0.03, -0.295, 0.18), hips_r=(36, 12, -6), chest=(36, 16, -8), R=(-0.72, -0.14, 0.36), RE=44, RB=(120, 0, "B"), head=(8, 6, 0), arc=0)),
    (0.50, dict(hips=(0.0, -0.24, 0.10), hips_r=(10, 10, -2), chest=(30, 15, -6), R=(-0.56, -0.34, 0.42), RB=(84, -6), RF=IDLE["RF"][:3] + (14, 0.05))),
    (0.57, dict(hips=(0.0, -0.19, 0.04), hips_r=(-18, 9, 0), chest=(8, 14, -1), R=(-0.10, -0.56, 0.46), RE=30, RB=(36, 2), L=(0.16, -0.30, 0.30), LE=40, RF=IDLE["RF"], head=(2, 5, 0))),
    (0.60, dict(LF=(0.08, 0.42, 4, 0, 0.04))),
    (0.65, dict(hips_r=(-31, 9, 1), chest=(-8, 13, 1), R=(0.28, -0.64, 0.36), RB=(10, 9), L=(-0.18, -0.18, 0.56), LF=IDLE["LF"])),
    (0.70, IDLE),
]

# Over the shoulder and down through them, the whole body goes along.
CLEAVE = [
    (0.00, IDLE),
    (0.08, dict(hips=(0.04, -0.20, -0.06), hips_r=(-46, 4, 4))),
    (0.12, dict(chest=(-28, 2, 8), head=(-4, 6, 0))),
    (0.14, dict(R=(0.46, 0.66, -0.08), RE=48, RB=(-150, 52, "R"), L=(-0.14, 0.14, 0.80), LE=30, arc=0)),
    (0.13, dict(LF=(0.06, 0.28, 4, 4, 0.03), RF=(0.13, -0.34, 50, 12))),
    (0.20, dict(hips=(0.04, -0.15, -0.07), hips_r=(-50, 2, 4), chest=(-31, 0, 9), RB=(-154, 48, "R"), arc=0)),
    (0.21, dict(LF=(0.07, 0.46, 2, -12, 0.07))),
    (0.275, dict(LF=(0.08, 0.56, 2, 0, 0), hips=(0.0, -0.22, 0.06), hips_r=(-8, 9, -1), arc=1)),
    (0.28, dict(chest=(-24, 9, 4), R=(0.46, 0.40, 0.56), RE=28, L=(0.36, -0.30, 0.40))),
    (0.355, dict(hips=(-0.02, -0.30, 0.14), hips_r=(12, 14, -3), chest=(0, 18, -3), R=(-0.04, 0.04, 0.95), RE=20, head=(4, 8, 0))),
    (0.40, dict(RF=(0.11, -0.40, 32, 46), L=(0.62, -0.10, -0.34), LE=44)),
    (0.43, dict(hips=(-0.03, -0.35, 0.17), hips_r=(28, 20, -5), R=(-0.50, -0.44, 0.60), RE=30)),
    (0.45, dict(arc=1)),
    (0.50, dict(hips=(-0.03, -0.37, 0.18), hips_r=(33, 21, -6), chest=(32, 28, -8), R=(-0.62, -0.58, 0.34), RE=40, RB=(110, -34, "B"), head=(6, 12, 0), arc=0)),
    (0.55, dict(hips=(-0.03, -0.365, 0.175), hips_r=(32, 21, -6), chest=(33, 28, -8), RB=(114, -38, "B"), RF=(0.11, -0.40, 32, 44))),
    (0.62, dict(hips=(0.0, -0.28, 0.09), hips_r=(6, 14, -2), chest=(22, 22, -4), R=(-0.42, -0.62, 0.42), RB=(70, -16), RF=IDLE["RF"][:3] + (14, 0.05))),
    (0.69, dict(hips=(0.0, -0.20, 0.04), hips_r=(-20, 10, 0), chest=(4, 16, 0), R=(0.0, -0.66, 0.42), RE=28, RB=(30, 0), L=(0.14, -0.28, 0.32), LE=40, RF=IDLE["RF"], head=(2, 6, 0))),
    (0.71, dict(LF=(0.08, 0.42, 4, 0, 0.04))),
    (0.76, dict(hips_r=(-31, 9, 1), chest=(-8, 13, 1), R=(0.29, -0.65, 0.35), RB=(10, 9), L=(-0.18, -0.18, 0.56), LF=IDLE["LF"])),
    (0.81, IDLE),
]

# What it is made for: drawn back level beside the cheek, the free arm before it, and straight on along the longest step he
# has. The point stays on one line all the way, so whoever watches it can read it.
STAB = [
    (0.00, IDLE),
    (0.08, dict(hips=(0.02, -0.21, -0.06), hips_r=(-50, 6, 3))),
    (0.11, dict(chest=(-32, 10, 4), head=(-2, 5, 0), L=(-0.16, -0.04, 0.80), LE=26)),
    (0.13, dict(R=(0.30, 0.30, -0.08), RE=52, RB=(0, 0, "D"), arc=0)),
    (0.12, dict(LF=(0.07, 0.30, 4, 4, 0.03))),
    (0.19, dict(hips=(0.02, -0.23, -0.09), hips_r=(-56, 5, 3), chest=(-35, 6, 4), R=(0.32, 0.32, -0.14), RE=52, RB=(0, 0, "D"), arc=0)),
    (0.21, dict(LF=(0.08, 0.50, 3, -12, 0.06))),
    (0.265, dict(LF=(0.085, 0.64, 2, 0, 0), hips=(0.0, -0.24, 0.05), hips_r=(-28, 8, 0), arc=1)),
    (0.275, dict(chest=(-22, 8, 2), R=(-0.10, 0.36, 0.20), RE=40, RB=(0, 0, "L"), L=(0.10, -0.10, 0.56))),
    (0.35, dict(hips=(-0.01, -0.245, 0.19), hips_r=(4, 9, -2), chest=(6, 7, -2), R=(0.0, 0.08, 0.84), RE=18, RB=(0, 0, "L"), L=(0.56, -0.30, -0.40), LE=34, RF=(0.11, -0.42, 30, 44))),
    # one line from the rear toes to the point, for a moment
    (0.39, dict(hips=(-0.01, -0.25, 0.23), hips_r=(10, 10, -2), chest=(10, 8, -3), R=(-0.03, 0.10, 0.92), RE=16, RB=(0, 0, "L"), head=(0, 5, 0), arc=1)),
    (0.43, dict(RB=(0, -1, "L"))),
    (0.46, dict(hips=(-0.01, -0.255, 0.22), hips_r=(9, 11, -2), chest=(9, 9, -3), R=(-0.03, 0.06, 0.88), RB=(0, -2, "L"), RF=(0.11, -0.42, 30, 46), arc=0)),
    (0.50, dict(R=(0.04, -0.10, 0.72), RE=24, RB=(0, 0, "L"))),
    (0.54, dict(hips=(0.0, -0.24, 0.11), hips_r=(-12, 12, 0), chest=(-2, 13, 0), R=(0.14, -0.30, 0.52), RE=28, RB=(-2, 4, "L"), L=(0.30, -0.40, 0.10), RF=IDLE["RF"][:3] + (14, 0.05), head=(0, 6, 0))),
    (0.61, dict(hips=(0.0, -0.20, 0.05), hips_r=(-26, 9, 1), chest=(-8, 13, 1), R=(0.28, -0.58, 0.36), RE=25, RB=(4, 9), L=(-0.08, -0.24, 0.46), LE=38, RF=IDLE["RF"])),
    (0.64, dict(LF=(0.08, 0.46, 4, 0, 0.045))),
    (0.70, dict(LF=IDLE["LF"], L=(-0.20, -0.15, 0.58), LE=41)),
    (0.75, IDLE),
]

COMBAT = dict(hips=(0, -0.09, 0.02), hips_r=(-12, 6, 0), chest=(-5, 10, 1), head=(0, 3, 0))

CLIPS = [
    Clip("Gladius_Idle", (3.0,), breathing(IDLE, 3.0, 3.4, 0.014, shift=0.03, point=5), loop=True),
    # the point never leaves them; only the free arm works with the stride
    carried("Gladius_Walk", WALK, WALK_KEYS, IDLE, [
        (0.05, dict(R=(0.34, -0.68, 0.30), RE=24, RB=(4, 9), L=(-0.14, -0.26, 0.58), LE=40)),
        (0.30, dict(R=(0.34, -0.64, 0.34), RE=24, RB=(8, 13), L=(-0.12, -0.32, 0.48), LE=38)),
        (0.55, dict(R=(0.33, -0.66, 0.40), RE=24, RB=(8, 9), L=(-0.08, -0.40, 0.38), LE=36)),
        (0.80, dict(R=(0.34, -0.64, 0.34), RE=24, RB=(6, 13), L=(-0.12, -0.32, 0.48), LE=38)),
    ], **COMBAT),
    # head down behind the forearm, the blade beside the hip like a horn
    carried("Gladius_Run", RUN, RUN_KEYS, IDLE, [
        (0.04, dict(R=(0.46, -0.66, -0.14), RE=30, RB=(-8, 18, "R"), L=(-0.20, 0.0, 0.62), LE=48)),
        (0.24, dict(R=(0.46, -0.70, 0.02), RE=28, RB=(-4, 15, "R"), L=(-0.04, -0.28, 0.42), LE=42)),
        (0.36, dict(R=(0.46, -0.66, 0.14), RE=28, RB=(0, 18, "R"), L=(0.10, -0.46, 0.06), LE=40)),
        (0.54, dict(R=(0.46, -0.70, 0.0), RE=28, RB=(-4, 15, "R"), L=(-0.04, -0.28, 0.40), LE=42)),
    ], hips=(0, -0.08, 0.06), hips_r=(-8, 11, 0), chest=(-4, 12, 0), head=(0, -2, 0)),
    Clip("Gladius_Cut", (0.24, 0.38, 0.70), CUT, lunge=0.9, left=(0.11, 0.235), right=(0.44, 0.57)),
    Clip("Gladius_Cleave", (0.28, 0.43, 0.81), CLEAVE, lunge=0.9, left=(0.13, 0.275), right=(0.55, 0.69)),
    Clip("Gladius_Stab", (0.27, 0.39, 0.75), STAB, lunge=1.4, left=(0.12, 0.265), right=(0.46, 0.61)),
]
