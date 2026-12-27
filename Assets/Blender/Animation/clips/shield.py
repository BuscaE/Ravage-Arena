"""Behind the shield. Where it is comes from the guard's lines (Weapons.all.Shield.guard) and from the way of the Bash; this is
the body behind it."""
from . import Clip, merged
from .stances import SPEAR as IDLE
from .stances import breathing

# Square, sat back on the rear foot, the near half behind the iron and the other one out beside it, a little ahead: the spear
# lies low and level at that hip, and there the wall ends.
GUARD = merged(IDLE, dict(
    hips=(0.14, -0.18, -0.12), hips_r=(8, 2, 2), chest=(5, 6, 1), head=(0, 6, 0),
    R=(0.06, -0.56, 0.20), RE=40, RB=(0, 2, "R"), L=(-0.14, -0.60, 0.20), LE=-100, LT=150,
    RF=(0.17, -0.36, 40, 0), LF=(0.04, 0.31, 2)))

# Drawn in, a step, and the whole man behind it. The spear stays out of the way: its turn comes after.
BASH = [
    (0.00, IDLE),
    (0.10, dict(hips=(0.03, -0.21, -0.07), hips_r=(-46, 4, 3))),
    (0.13, dict(chest=(-26, 4, 4), head=(-4, 5, 0), L=(-0.06, -0.20, 0.24), LE=-150, LT=168, arc=0)),
    (0.14, dict(R=(0.24, -0.50, 0.14), RE=44, RB=(-8, 14, "R"))),
    (0.13, dict(LF=(0.07, 0.29, 4, 4, 0.02), RF=(0.12, -0.32, 46, 4))),
    (0.18, dict(hips=(0.03, -0.24, -0.10), hips_r=(-48, 4, 3), chest=(-28, 3, 4), L=(-0.05, -0.11, 0.20), LE=-158, LT=171, arc=0)),
    (0.21, dict(LF=(0.07, 0.40, 3, -12, 0.06))),
    (0.28, dict(LF=(0.075, 0.48, 2, 0, 0), hips=(0.01, -0.24, 0.02), hips_r=(-44, 8, 1))),
    (0.30, dict(chest=(-30, 8, 2), arc=1)),
    # it lands with the front foot, and the shoulder goes through
    (0.40, dict(L=(-0.13, -0.15, 0.41), LE=-155, LT=198)),
    (0.38, dict(hips=(-0.01, -0.22, 0.08), hips_r=(-33, 10, -1), chest=(-18, 10, -1), RF=(0.11, -0.30, 34, 44), head=(0, 6, 0))),
    (0.43, dict(hips=(-0.02, -0.24, 0.12), hips_r=(-30, 12, -2), chest=(-15, 13, -2), R=(0.34, -0.46, -0.04), RE=46, RB=(-10, 10, "R"), arc=1)),
    (0.52, dict(hips=(-0.02, -0.25, 0.13), hips_r=(-30, 12, -2), chest=(-15, 13, -2), RF=(0.11, -0.30, 34, 46), arc=0.9)),
    (0.62, dict(hips=(0.0, -0.19, 0.09), hips_r=(-32, 8, 0), chest=(-18, 9, 0), RF=IDLE["RF"][:3] + (12, 0.04), LF=(0.075, 0.48, 2, 0, 0), L=(-0.12, -0.56, 0.30), LE=-128, LT=172)),
    (0.66, dict(arc=0, R=(0.28, -0.54, 0.22), RE=36, RB=(-14, 24, "R"), head=(0, 4, 0))),
    (0.70, dict(RF=IDLE["RF"], LF=(0.07, 0.36, 4, 0, 0.04))),
    (0.76, dict(hips=(-0.01, -0.10, -0.01), hips_r=(-29, 3, 1), chest=(-15, 4, 1), LF=IDLE["LF"], R=(0.27, -0.63, 0.38), RE=25, RB=(-24, 66, "R"))),
    (0.85, IDLE),
]

CLIPS = [
    Clip("Shield_Guard", (3.0,), breathing(GUARD, 3.0, 3.0, 0.012, shift=0.02, point=2), loop=True),
    Clip("Shield_Bash", (0.30, 0.43, 0.85), BASH, lunge=1.6, left=(0.13, 0.28), right=(0.52, 0.66)),
]
