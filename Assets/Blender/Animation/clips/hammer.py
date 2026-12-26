"""Hammer: the body is thrown behind the weapon and then dragged along by it. Slow to start, slow to get back."""
from . import Clip, merged
from .move import RUN, RUN_KEYS, WALK, WALK_KEYS, carried
from .stances import HAMMER as IDLE
from .stances import breathing

SWING = [
    (0.00, IDLE),
    # sink, and drag the head around behind
    (0.14, dict(hips=(0.05, -0.19, -0.06), hips_r=(-42, 8, 3), head=(-4, 5, 0))),
    (0.18, dict(chest=(-24, 14, 6), R=(-0.36, -0.26, 0.66), RE=36, RB=(-100, 18, "R"))),
    (0.30, dict(hips=(0.09, -0.21, -0.13), hips_r=(-56, 6, 5), LF=(0.12, 0.22, 4, 22, 0.0))),
    (0.34, dict(chest=(-40, 8, 9), R=(-0.44, -0.20, 0.72), RE=34, RB=(-150, 6, "R"), arc=0, head=(-8, 5, 0))),
    # the step falls forward before the hammer moves
    (0.42, dict(LF=(0.12, 0.34, 2, 0, 0.07), hips=(0.05, -0.18, 0.02), hips_r=(-46, 8, 2), arc=0.8)),
    (0.51, dict(LF=(0.13, 0.48, 0, 0, 0), hips=(0.0, -0.22, 0.14), hips_r=(-22, 12, 0), arc=1)),
    (0.52, dict(chest=(-46, 10, 5), R=(-0.46, -0.10, 0.80), RE=30)),
    (0.63, dict(hips=(-0.02, -0.24, 0.24), hips_r=(24, 14, -4), chest=(-10, 14, -2), R=(-0.62, -0.10, 0.74), RE=26, head=(0, 4, 0))),
    (0.70, dict(RF=(0.14, -0.24, 26, 44))),
    (0.74, dict(hips=(-0.03, -0.23, 0.28), hips_r=(38, 12, -6), chest=(16, 14, -8), R=(-0.62, -0.10, 0.76), RE=28, head=(6, 5, 0))),
    # it goes on: the right foot has to come after it
    (0.82, dict(hips=(-0.07, -0.20, 0.30), hips_r=(46, 12, -8), chest=(22, 18, -10), R=(-0.56, -0.18, 0.80), RE=30, RB=(118, -16, "B"), arc=1)),
    (0.84, dict(RF=(0.10, 0.02, 8, 8, 0.05))),
    (0.92, dict(RF=(0.10, 0.22, -6, 0, 0), hips=(-0.08, -0.23, 0.28), hips_r=(48, 16, -8), chest=(20, 26, -9), R=(-0.56, -0.26, 0.76), RB=(100, -30, "B"), arc=0.4, head=(4, 8, 0))),
    (1.04, dict(hips=(-0.06, -0.24, 0.22), hips_r=(40, 18, -6), chest=(18, 28, -7), R=(-0.56, -0.28, 0.74), arc=0)),
    # heave it back
    (1.16, dict(hips=(0.0, -0.14, 0.06), hips_r=(8, 6, 0), chest=(6, 10, 0), R=(-0.48, -0.26, 0.64), RE=32, RB=(20, 26, "F"), RF=(0.13, 0.0, 16, 0, 0.05), head=(0, 5, 0))),
    (1.24, dict(RF=(0.15, -0.24, 40, 0, 0), LF=(0.12, 0.38, 6, 0, 0.03))),
    (1.30, dict(LF=IDLE["LF"], hips=(0.03, -0.15, -0.04), hips_r=(-24, 5, 1))),
    (1.36, IDLE),
]

SMASH = [
    (0.00, IDLE),
    (0.16, dict(hips=(0.03, -0.23, -0.03), hips_r=(-22, 14, 0), chest=(-8, 20, 0), R=(-0.42, -0.38, 0.62), RE=32, RB=(-60, 20, "F"), head=(0, 6, 0))),
    # hoist: legs first, then the back, the head of the hammer comes over last
    (0.32, dict(hips=(0.02, -0.05, -0.02), hips_r=(-18, 0, 0), RF=(0.14, -0.26, 38, 14))),
    (0.36, dict(chest=(-8, -6, 2), R=(-0.52, 0.42, 0.52), RE=34, RB=(-40, 84, "F"), arc=0, head=(0, 0, 0))),
    (0.46, dict(hips=(0.0, 0.0, -0.05), hips_r=(-14, -10, 0), chest=(-6, -22, 0), RF=(0.14, -0.26, 34, 30), LF=(0.12, 0.26, 6, 22, 0.0), head=(0, -4, 0))),
    (0.50, dict(R=(-0.60, 0.72, 0.10), RE=30, RB=(178, 44, "U"), arc=0.5)),
    (0.56, dict(LF=(0.12, 0.36, 3, 0, 0.06), hips=(0.0, -0.02, 0.04), arc=1)),
    (0.63, dict(LF=(0.13, 0.46, 2, 0, 0), hips=(0.0, -0.12, 0.13), hips_r=(-6, 4, 0))),
    (0.64, dict(chest=(-2, -10, 0), R=(-0.62, 0.68, 0.38), RE=26)),
    (0.74, dict(hips=(0.0, -0.19, 0.20), hips_r=(0, 16, 0), chest=(0, 8, 0), R=(-0.62, 0.38, 0.64), RE=22, head=(0, 6, 0), RF=(0.14, -0.26, 28, 44))),
    (0.80, dict(hips=(0.0, -0.28, 0.21), hips_r=(1, 24, 0), chest=(1, 20, 0), R=(-0.62, 0.32, 0.68))),
    (0.84, dict(hips=(0.0, -0.33, 0.20), hips_r=(2, 28, 0), chest=(2, 28, 0), R=(-0.62, 0.05, 0.75), RE=24, head=(0, 12, 0))),
    # it lands; the back takes it, nothing moves for a moment
    (0.90, dict(hips=(0.0, -0.37, 0.16), hips_r=(2, 31, 0), chest=(2, 34, 0), R=(-0.62, -0.02, 0.74), RB=(4, -30), head=(0, 17, 0))),
    (0.88, dict(arc=1)),
    (1.00, dict(arc=0)),
    (0.98, dict(hips=(0.0, -0.33, 0.17), hips_r=(2, 28, 0), chest=(2, 29, 0), head=(0, 10, 0))),
    (1.10, dict(hips=(0.0, -0.32, 0.15), hips_r=(0, 27, 0), chest=(0, 28, 0), R=(-0.62, 0.0, 0.74), RF=(0.14, -0.26, 30, 30))),
    (1.26, dict(hips=(0.01, -0.18, 0.05), hips_r=(-10, 12, 0), chest=(-2, 14, 0), R=(-0.50, -0.20, 0.68), RE=32, RB=(-24, 10), head=(0, 5, 0))),
    (1.14, dict(RF=(0.14, -0.26, 30, 30))),
    (1.21, dict(RF=(0.15, -0.26, 36, 10, 0.06))),
    (1.28, dict(RF=IDLE["RF"], LF=(0.13, 0.46, 2, 0, 0))),
    (1.36, dict(LF=(0.12, 0.36, 6, 0, 0.04))),
    (1.44, dict(LF=IDLE["LF"], hips=(0.03, -0.15, -0.04), hips_r=(-24, 6, 0))),
    (1.58, IDLE),
]

GUARD = merged(IDLE, dict(hips=(0.02, -0.20, -0.06), hips_r=(-22, 6, 0), chest=(-4, 10, 0), head=(0, 6, 0),
                          RF=(0.17, -0.30, 44), LF=(0.14, 0.26, 12)))
SHOULDERED = dict(RE=30, RB=(-168, 34, "U"), both=1)

CLIPS = [
    Clip("Hammer_Idle", (4.0,), breathing(IDLE, 4.0, 3.0, 0.016), loop=True),
    carried("Hammer_Walk", WALK, WALK_KEYS, IDLE, [
        (0.00, dict(hips_r=(-6, 6, 2), chest=(-10, 10, 3))),
        (0.08, dict(R=(-0.51, -0.05, 0.69), RE=18, RB=(-58, 44, "F"), L=IDLE["L"], LE=IDLE["LE"], both=1)),
        (0.30, dict(R=(-0.51, 0.0, 0.69), RE=18, RB=(-60, 49, "F"))),
        (0.50, dict(hips_r=(-16, 6, -2), chest=(-4, 10, -3))),
        (0.58, dict(R=(-0.51, -0.05, 0.69), RE=18, RB=(-58, 44, "F"))),
        (0.80, dict(R=(-0.51, 0.0, 0.69), RE=18, RB=(-60, 49, "F"))),
    ]),
    carried("Hammer_Run", RUN, RUN_KEYS, IDLE, [
        (0.06, dict(R=(-0.30, -0.12, 0.52), **SHOULDERED)),
        (0.28, dict(R=(-0.30, -0.02, 0.52), **merged(SHOULDERED, dict(RB=(-168, 40, "U"))))),
        (0.56, dict(R=(-0.30, -0.12, 0.52), **SHOULDERED)),
        (0.78, dict(R=(-0.30, -0.02, 0.52), **merged(SHOULDERED, dict(RB=(-168, 40, "U"))))),
    ]),
    Clip("Hammer_Guard", (3.0,), breathing(GUARD, 3.0, 2.4, 0.012), loop=True),
    Clip("Hammer_Swing", (0.52, 0.74, 1.36), SWING, lunge=0.7, left=(0.35, 0.50), right=(0.83, 0.92)),
    Clip("Hammer_Smash", (0.64, 0.84, 1.58), SMASH, lunge=0.9, left=(0.47, 0.62), right=(1.14, 1.28)),
]
