"""The Sentinel's spear, one hand of it, and the shield on his other arm: he gives no ground he need not give, and everything
he does starts and ends behind the shield. The spear stands upright until it is used, so its fall is the tell."""
from . import Clip, merged
from .move import RUN, RUN_KEYS, WALK, WALK_KEYS, carried
from .stances import SPEAR as IDLE
from .stances import breathing

# The shield as it hangs at the side of an arm that has been thrown back: the iron outward.
ASIDE = dict(L=(0.30, -0.80, -0.14), LE=6, LT=8)

# Down comes the point, the hand goes back over the rear foot, and out it drives behind the turn of the hips.
THRUST = [
    (0.00, IDLE),
    (0.10, dict(hips=(0.02, -0.17, -0.07), hips_r=(-44, 3, 3))),
    (0.13, dict(chest=(-30, 3, 4), head=(-2, 4, 0), L=(-0.12, -0.66, 0.34), LE=-100, LT=134)),
    (0.15, dict(R=(0.40, -0.22, 0.16), RE=52, RB=(-6, 6, "R"), arc=0)),
    (0.14, dict(LF=(0.07, 0.30, 4, 4, 0.03))),
    (0.21, dict(hips=(0.025, -0.20, -0.10), hips_r=(-49, 3, 3), chest=(-34, 3, 4), R=(0.44, -0.18, 0.04), RE=56, RB=(-1, 0, "R"), arc=0)),
    (0.25, dict(LF=(0.07, 0.42, 3, -10, 0.05), L=(-0.10, -0.60, 0.36), LE=-96, LT=126)),
    (0.30, dict(LF=(0.075, 0.45, 2, 0, 0), hips=(0.01, -0.21, -0.03), hips_r=(-30, 5, 1), arc=1)),
    (0.32, dict(chest=(-26, 5, 2), R=(0.10, 0.05, 0.30), RE=36, RB=(0, 0, "R"))),
    (0.40, dict(hips=(0.0, -0.23, 0.05), hips_r=(-10, 7, -1), chest=(2, 7, -1), R=(0.0, 0.10, 0.80), RE=20)),
    (0.42, dict(**ASIDE, RF=(0.11, -0.31, 32, 34))),
    # all of it in one line from the rear toes to the point, for a moment
    (0.45, dict(hips=(0.0, -0.245, 0.07), hips_r=(-5, 8, -1), chest=(8, 8, -2), R=(-0.02, 0.10, 0.88), RE=18, head=(0, 4, 0), arc=1)),
    (0.52, dict(hips=(0.0, -0.245, 0.07), hips_r=(-5, 8, -1), chest=(8, 9, -2), R=(-0.02, 0.06, 0.82), RB=(0, -2, "R"), RF=(0.11, -0.31, 32, 36), arc=0)),
    # back behind the shield: the shield comes first
    (0.60, dict(L=(-0.10, -0.76, 0.26), LE=-84, LT=116, R=(0.20, -0.24, 0.52), RE=34, RB=(-6, 10, "R"))),
    (0.62, dict(hips=(0.0, -0.17, 0.03), hips_r=(-20, 5, 0), chest=(-8, 6, 0), RF=IDLE["RF"][:3] + (10, 0.02), LF=(0.075, 0.45, 2, 0, 0))),
    (0.70, dict(R=(0.30, -0.52, 0.42), RE=26, RB=(-18, 42, "R"), RF=IDLE["RF"], LF=(0.07, 0.36, 4, 0, 0.04))),
    (0.76, dict(hips=(-0.01, -0.095, -0.01), hips_r=(-29, 3, 1), chest=(-15, 4, 1), LF=IDLE["LF"], L=(-0.13, -0.93, 0.19), LE=-107, LT=155)),
    (0.80, dict(R=(0.27, -0.63, 0.39), RB=(-25, 72, "R"))),
    (0.87, IDLE),
]

# Giving ground: the rear foot goes back, and the spear comes round flat at the height of a throat, five studs of it.
SWEEP = [
    (0.00, IDLE),
    (0.13, dict(hips=(0.03, -0.20, -0.04), hips_r=(-46, 5, 3), head=(-4, 4, 0))),
    (0.16, dict(chest=(-30, 6, 6), L=(-0.12, -0.66, 0.34), LE=-100, LT=134)),
    (0.20, dict(R=(0.56, -0.02, 0.10), RE=40, RB=(-104, 30, "R"), arc=0)),
    (0.17, dict(RF=(0.12, -0.24, 44, 6, 0.06))),
    (0.28, dict(RF=(0.13, -0.40, 52, 0, 0), hips=(0.06, -0.25, -0.13), hips_r=(-56, 6, 5))),
    # the weight on the back foot, the spear laid out behind him: it stays there for a moment
    (0.33, dict(chest=(-38, 7, 8), R=(0.62, 0.10, -0.12), RE=35, RB=(-138, 14, "R"), arc=0, head=(-6, 5, 0))),
    (0.38, dict(hips=(0.06, -0.26, -0.13), hips_r=(-57, 6, 5), chest=(-39, 7, 8), RB=(-141, 12, "R"))),
    (0.44, dict(hips=(0.02, -0.26, -0.08), hips_r=(-24, 6, 1), arc=1)),
    (0.45, dict(chest=(-32, 8, 4), R=(0.66, 0.0, 0.50), RE=25, L=(0.06, -0.72, 0.20), LE=-50, LT=70)),
    (0.54, dict(hips=(0.0, -0.25, -0.03), hips_r=(6, 6, -2), chest=(-4, 8, -2), R=(0.05, 0.02, 0.97), RE=20, head=(3, 4, 0))),
    (0.57, dict(**ASIDE)),
    (0.64, dict(hips=(-0.02, -0.24, 0.0), hips_r=(24, 8, -4), R=(-0.62, -0.08, 0.62), RE=30, LF=(0.07, 0.29, 8, 0))),
    (0.66, dict(arc=1)),
    # it pulls him round, and he lets it
    (0.74, dict(chest=(38, 12, -8), R=(-0.80, -0.08, 0.36), RE=38, RB=(130, 2, "B"), head=(8, 5, 0))),
    (0.73, dict(hips=(-0.03, -0.24, 0.0), hips_r=(32, 9, -5), arc=0)),
    (0.82, dict(hips=(-0.02, -0.22, 0.0), hips_r=(26, 8, -4), chest=(36, 11, -7), R=(-0.78, -0.12, 0.38), RB=(128, 0, "B"))),
    # the shield closes the front first, then the front foot comes back to him, and the spear goes up again
    (0.90, dict(hips=(0.0, -0.17, 0.0), hips_r=(0, 6, -1), L=(0.08, -0.80, 0.14), LE=-50, LT=74, LF=(0.07, 0.31, 6, 0, 0.04))),
    (0.94, dict(chest=(12, 8, -2), R=(-0.50, -0.38, 0.52), RE=32, RB=(80, 4, "D"), head=(3, 4, 0))),
    (1.00, dict(hips=(0.0, -0.12, 0.0), hips_r=(-22, 4, 0), LF=IDLE["LF"], L=(-0.08, -0.92, 0.18), LE=-96, LT=140)),
    (1.04, dict(chest=(-8, 5, 0), R=(0.0, -0.60, 0.54), RE=26, RB=(24, 34, "R"), head=(0, 3, 0))),
    (1.10, dict(hips_r=(-29, 3, 1), chest=(-15, 4, 1), R=(0.25, -0.64, 0.42), RB=(-20, 71, "R"))),
    (1.16, IDLE),
]

COMBAT = dict(hips=(0, -0.045, 0.01), hips_r=(-20, 3, 0), chest=(-12, 5, 1), head=(0, 2, 0))

CLIPS = [
    Clip("Spear_Idle", (4.0,), breathing(IDLE, 4.0, 4.0, 0.014, shift=0.03, point=2), loop=True),
    # a wall that comes closer: the shield does not swing with the stride
    carried("Spear_Walk", WALK, WALK_KEYS, IDLE, [
        (0.05, dict(R=(0.26, -0.64, 0.38), RE=24, RB=(-24, 64, "R"), L=(-0.17, -0.92, 0.23), LE=-102, LT=156)),
        (0.30, dict(R=(0.26, -0.62, 0.42), RE=24, RB=(-22, 68, "R"), L=(-0.17, -0.90, 0.23), LE=-102, LT=156)),
        (0.55, dict(R=(0.26, -0.64, 0.40), RE=24, RB=(-20, 64, "R"), L=(-0.17, -0.92, 0.23), LE=-102, LT=156)),
        (0.80, dict(R=(0.26, -0.62, 0.36), RE=24, RB=(-22, 68, "R"), L=(-0.17, -0.90, 0.23), LE=-102, LT=156)),
    ], **COMBAT),
    # the spear level at the hip, the shield before the chest: whoever stands in the way meets both
    carried("Spear_Run", RUN, RUN_KEYS, IDLE, [
        (0.04, dict(R=(0.30, -0.52, 0.02), RE=44, RB=(-4, 7, "R"), L=(-0.29, -0.51, 0.38), LE=-122, LT=172)),
        (0.29, dict(R=(0.30, -0.56, 0.10), RE=40, RB=(-3, 3, "R"), L=(-0.29, -0.47, 0.38), LE=-122, LT=172)),
        (0.54, dict(R=(0.30, -0.52, 0.06), RE=42, RB=(-1, 7, "R"), L=(-0.29, -0.51, 0.38), LE=-122, LT=172)),
        (0.79, dict(R=(0.30, -0.56, -0.02), RE=46, RB=(-3, 3, "R"), L=(-0.29, -0.47, 0.38), LE=-122, LT=172)),
    ], hips=(0, -0.05, 0.03), hips_r=(-14, 6, 0), chest=(-10, 6, 0), head=(0, 2, 0)),
    Clip("Spear_Thrust", (0.32, 0.45, 0.87), THRUST, lunge=0.4, left=(0.12, 0.30), right=(0.54, 0.68)),
    Clip("Spear_Sweep", (0.44, 0.64, 1.16), SWEEP, lunge=-1.2, right=(0.10, 0.28), left=(0.82, 1.00)),
]
