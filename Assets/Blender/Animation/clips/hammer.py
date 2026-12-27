"""Hammer: the body is thrown behind the weapon and then dragged along by it. Slow to start, slow to get back."""
from . import Clip, merged
from .move import RUN, RUN_KEYS, WALK, WALK_KEYS, carried
from .stances import HAMMER as IDLE
from .stances import HAMMER_AT_REST as AT_REST
from .stances import HAMMER_GROWN as GROWN
from .stances import breathing

SWING = [
    (0.00, IDLE),
    # sink, and drag the head around behind
    (0.14, dict(hips=(0.06, -0.24, -0.07), hips_r=(-44, 11, 4), head=(-4, 7, 0))),
    (0.18, dict(chest=(-24, 18, 8), R=(-0.10, -0.48, 0.30), RE=40, RB=(-146, -16, "D"))),
    (0.30, dict(hips=(0.11, -0.27, -0.15), hips_r=(-60, 9, 7), LF=(0.13, 0.24, 4, 26, 0.0))),
    (0.34, dict(chest=(-42, 11, 12), R=(-0.40, -0.10, 0.62), RE=34, RB=(-158, 14, "R"), arc=0, head=(-9, 6, 0))),
    # the step falls forward before the hammer moves
    (0.42, dict(LF=(0.13, 0.38, 2, 0, 0.09), hips=(0.06, -0.20, 0.02), hips_r=(-48, 10, 3), arc=0.8)),
    (0.51, dict(LF=(0.14, 0.53, 0, 0, 0), hips=(0.0, -0.27, 0.12), hips_r=(-22, 13, 0), arc=1)),
    (0.52, dict(chest=(-46, 12, 7), R=(-0.50, -0.12, 0.62), RE=30)),
    # held close it comes around fast; then its own weight pulls the arms long
    (0.62, dict(hips=(0.0, -0.29, 0.17), hips_r=(4, 14, -2), chest=(-34, 15, 2), R=(-0.56, -0.12, 0.58), RE=28, head=(0, 5, 0))),
    (0.70, dict(RF=(0.15, -0.26, 26, 48))),
    (0.74, dict(hips=(-0.04, -0.28, 0.28), hips_r=(40, 13, -8), chest=(16, 17, -11), R=(-0.62, -0.10, 0.78), RE=28, head=(7, 7, 0))),
    # it goes on: the right foot has to come after it
    (0.82, dict(hips=(-0.09, -0.23, 0.32), hips_r=(50, 14, -11), chest=(24, 21, -13), R=(-0.56, -0.18, 0.80), RE=30, RB=(118, -16, "B"), arc=1)),
    (0.84, dict(RF=(0.10, 0.02, 8, 8, 0.07))),
    (0.92, dict(RF=(0.10, 0.26, -6, 0, 0), hips=(-0.10, -0.28, 0.30), hips_r=(52, 18, -10), chest=(22, 30, -11), R=(-0.56, -0.26, 0.76), RB=(100, -30, "B"), arc=0.4, head=(5, 11, 0))),
    (1.04, dict(hips=(-0.07, -0.30, 0.24), hips_r=(42, 21, -7), chest=(18, 33, -8), R=(-0.56, -0.28, 0.74), arc=0)),
    # heave it back
    (0.98, dict(RB=(100, -30, "B"))),
    (1.09, dict(R=(-0.50, -0.30, 0.68), RE=32, RB=(44, -6))),
    (1.16, dict(hips=(0.0, -0.17, 0.06), hips_r=(8, 7, 0), chest=(6, 9, 0), RF=(0.14, 0.0, 16, 0, 0.06), head=(0, 6, 0))),
    (1.18, dict(R=(-0.30, -0.36, 0.56), RE=36, RB=(-24, 0))),
    (1.27, dict(R=(-0.04, -0.56, 0.32), RE=40, RB=(-92, -12))),
    (1.24, dict(RF=(0.17, -0.27, 42, 0, 0), LF=(0.14, 0.42, 6, 0, 0.035))),
    (1.30, dict(LF=IDLE["LF"], hips=(0.03, -0.20, -0.04), hips_r=(-26, 9, 2))),
    (1.36, IDLE),
]

SMASH = [
    (0.00, IDLE),
    (0.16, dict(hips=(0.03, -0.29, -0.03), hips_r=(-22, 17, 0), chest=(-8, 25, 0), R=(0.02, -0.72, 0.14), RE=38, RB=(-138, -34, "L"), head=(0, 6, 0))),
    # hoist: legs first, then the back, the head of the hammer comes over last
    (0.32, dict(hips=(0.02, -0.07, -0.02), hips_r=(-18, 1, 0), RF=(0.16, -0.29, 40, 14))),
    (0.27, dict(R=(-0.18, -0.20, 0.52), RE=38, RB=(-100, 16, "F"))),
    (0.36, dict(chest=(-8, -6, 2), R=(-0.50, 0.40, 0.50), RE=34, RB=(-80, 68, "F"), arc=0, head=(0, 0, 0))),
    (0.46, dict(hips=(0.0, 0.0, -0.05), hips_r=(-14, -10, 0), chest=(-6, -22, 0), RF=(0.16, -0.29, 34, 30), LF=(0.14, 0.29, 6, 24, 0.0), head=(0, -4, 0))),
    (0.50, dict(R=(-0.60, 0.72, 0.10), RE=30, RB=(178, 44, "U"), arc=0.5)),
    (0.56, dict(LF=(0.14, 0.40, 3, 0, 0.08), hips=(0.0, -0.02, 0.04), arc=1)),
    (0.63, dict(LF=(0.14, 0.50, 2, 0, 0), hips=(0.0, -0.12, 0.13), hips_r=(-6, 4, 0))),
    (0.64, dict(chest=(-2, -10, 0), R=(-0.62, 0.68, 0.38), RE=26)),
    (0.74, dict(hips=(0.0, -0.19, 0.20), hips_r=(0, 16, 0), chest=(0, 8, 0), R=(-0.62, 0.38, 0.64), RE=22, head=(0, 6, 0), RF=(0.16, -0.29, 28, 44))),
    (0.80, dict(hips=(0.0, -0.28, 0.21), hips_r=(1, 24, 0), chest=(1, 20, 0), R=(-0.62, 0.32, 0.68))),
    (0.84, dict(hips=(0.0, -0.33, 0.20), hips_r=(2, 28, 0), chest=(2, 28, 0), R=(-0.62, 0.05, 0.75), RE=24, head=(0, 12, 0))),
    # it lands; the back takes it, nothing moves for a moment
    (0.90, dict(hips=(0.0, -0.37, 0.16), hips_r=(2, 31, 0), chest=(2, 34, 0), R=(-0.62, -0.02, 0.74), RB=(4, -30), head=(0, 17, 0))),
    (0.88, dict(arc=1)),
    (1.00, dict(arc=0)),
    (0.98, dict(hips=(0.0, -0.33, 0.17), hips_r=(2, 28, 0), chest=(2, 29, 0), head=(0, 10, 0))),
    (1.10, dict(hips=(0.0, -0.32, 0.15), hips_r=(0, 27, 0), chest=(0, 28, 0), R=(-0.62, 0.0, 0.74), RF=(0.16, -0.29, 30, 30))),
    (1.26, dict(hips=(0.01, -0.18, 0.05), hips_r=(-10, 12, 0), chest=(-2, 14, 0), R=(-0.44, -0.24, 0.64), RE=32, RB=(-14, -2), head=(0, 5, 0))),
    (1.42, dict(R=(-0.08, -0.52, 0.34), RE=38, RB=(-88, -14))),
    (1.14, dict(RF=(0.16, -0.29, 30, 30))),
    (1.21, dict(RF=(0.17, -0.29, 38, 10, 0.07))),
    (1.28, dict(RF=IDLE["RF"], LF=(0.14, 0.50, 2, 0, 0))),
    (1.36, dict(LF=(0.14, 0.39, 6, 0, 0.045))),
    (1.44, dict(LF=IDLE["LF"], hips=(0.03, -0.20, -0.04), hips_r=(-26, 9, 0))),
    (1.58, IDLE),
]

# The ground is struck with the foot: up goes the hammer, up goes the knee, there he stands like a tower, and comes down. What is
# in his hands by then is ten times as heavy: it nearly buries him before it leans on the shoulder.
TITAN = [
    (0.00, IDLE),
    (0.13, dict(hips=(0.03, -0.30, -0.02), hips_r=(-22, 17, 0), chest=(-8, 24, 0), R=(0.02, -0.72, 0.14), RE=38, RB=(-138, -34, "L"), head=(0, 6, 0))),
    (0.23, dict(R=(-0.18, -0.20, 0.52), RE=38, RB=(-100, 16, "F"))),
    (0.26, dict(hips=(0.05, -0.08, -0.02), hips_r=(-12, 2, 0), LF=(0.13, 0.30, 8, 20, 0.0), RF=(0.12, -0.18, 34))),
    (0.32, dict(chest=(-6, -4, 0), R=(-0.46, 0.42, 0.50), RE=34, RB=(-84, 66, "F"), arc=0, head=(0, 0, 0))),
    (0.42, dict(hips=(0.12, 0.0, -0.05), hips_r=(-6, -6, -3), chest=(-2, -14, -3), R=(-0.50, 0.82, 0.16), RE=26, RB=(-120, 80, "R"), LF=(0.12, 0.30, 8, -8, 0.44))),
    (0.53, dict(hips=(0.13, 0.015, -0.06), hips_r=(-5, -8, -3), chest=(-1, -17, -3), R=(-0.50, 0.86, 0.12), RB=(-140, 80, "R"), LF=(0.12, 0.32, 8, -10, 0.54), RF=(0.12, -0.18, 34), head=(0, -4, 0))),
    # the foot comes down
    (0.62, dict(LF=(0.19, 0.38, 16, 0, 0), hips=(0.0, -0.32, 0.07), hips_r=(-4, 18, 0))),
    (0.64, dict(chest=(-2, 4, 0), R=(-0.48, 0.80, 0.22), RE=26, RB=(-150, 84, "R"), head=(0, 6, 0))),
    # the weight arrives
    (0.75, dict(hips=(0.0, -0.45, 0.06), hips_r=(-8, 20, 0), chest=(-4, 14, 0), R=(-0.36, 0.34, 0.30), RE=52, RB=(-160, 82, "R"), head=(0, 8, 0), RF=(0.18, -0.30, 42))),
    (0.86, dict(hips=(0.03, -0.34, 0.05), hips_r=(-18, 13, 0), chest=(-8, 8, 2), R=(-0.12, 0.02, 0.42), RE=58, RB=(-166, 77, "R"), head=(0, 3, 0), LF=(0.19, 0.38, 16, 0, 0))),
    (0.93, dict(LF=(0.18, 0.34, 14, 0, 0.035))),
    (1.00, GROWN),
]

GUARD = merged(IDLE, dict(hips=(0.02, -0.21, -0.04), hips_r=(-22, 8, 0), chest=(-4, 11, 0), head=(0, 7, 0),
                          RF=(0.19, -0.32, 46), LF=(0.16, 0.29, 12)))

CLIPS = [
    Clip("Hammer_Idle", (4.0,), breathing(IDLE, 4.0, 5.0, 0.022, shift=0.018, sway=0.02), loop=True, Trails=1),
    Clip("Hammer_Rest", (4.0,), breathing(AT_REST, 4.0, 4.0, 0.012), loop=True),
    Clip("Hammer_Grown", (3.0,), breathing(GROWN, 3.0, 2.0, 0.03, sway=0.025), loop=True, Trails=1),
    Clip("Hammer_Titan", (0.55, 0.65, 1.00), TITAN),
    # every step takes the weight of two: the body drops onto the foot, the head of the hammer nods after it
    carried("Hammer_Walk", WALK, WALK_KEYS, IDLE, [
        (0.00, dict(hips=(-0.02, -0.115, 0.03), hips_r=(-14, 8, 3), chest=(-18, 12, 2), head=(0, 6, 0))),
        (0.14, dict(hips=(0.045, -0.185, 0.03), chest=(-14, 16, -4))),
        (0.16, dict(R=(0.10, -0.76, 0.03), RE=36, RB=(-149, -33, "L"), L=IDLE["L"], LE=IDLE["LE"], both=1)),
        (0.36, dict(R=(0.10, -0.71, 0.08), RE=36, RB=(-143, -24, "L"), hips=(0.05, -0.10, 0.03), hips_r=(-22, 8, -4))),
        (0.50, dict(hips=(0.02, -0.115, 0.03), hips_r=(-28, 8, -3), chest=(-8, 12, -6))),
        (0.64, dict(hips=(-0.045, -0.185, 0.03), chest=(-10, 16, 3))),
        (0.66, dict(R=(0.10, -0.76, 0.03), RE=36, RB=(-149, -33, "L"))),
        (0.86, dict(R=(0.10, -0.71, 0.08), RE=36, RB=(-143, -24, "L"), hips=(-0.05, -0.10, 0.03), hips_r=(-20, 8, 4))),
    ]),
    # it is pulled along: one long arm behind, the whole body leaning into it, the head swinging from side to side
    carried("Hammer_Run", RUN, RUN_KEYS, IDLE, [
        (0.06, dict(R=(0.24, -0.74, -0.34), RE=18, RB=(-158, -22, "L"), both=0)),
        (0.28, dict(R=(0.24, -0.70, -0.30), RE=18, RB=(-150, -15, "L"))),
        (0.56, dict(R=(0.22, -0.74, -0.26), RE=18, RB=(-142, -22, "L"))),
        (0.78, dict(R=(0.23, -0.70, -0.30), RE=18, RB=(-150, -15, "L"))),
    ], hips=(0, -0.05, 0.03), hips_r=(-8, 6, 0), chest=(-8, 10, 0), head=(0, 4, 0)),
    Clip("Hammer_Guard", (3.0,), breathing(GUARD, 3.0, 2.4, 0.012), loop=True),
    Clip("Hammer_Swing", (0.52, 0.74, 1.36), SWING, lunge=0.7, left=(0.35, 0.50), right=(0.83, 0.92)),
    Clip("Hammer_Smash", (0.64, 0.84, 1.58), SMASH, lunge=0.9, left=(0.47, 0.62), right=(1.14, 1.28)),
]
