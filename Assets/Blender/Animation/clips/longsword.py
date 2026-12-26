"""Longsword: balanced. A step into the blow, hips before shoulders before arm, an honest follow-through."""
from . import Clip, merged
from .move import RUN, RUN_KEYS, WALK, WALK_KEYS, carried
from .stances import LONGSWORD as IDLE
from .stances import breathing

SLASH = [
    (0.00, IDLE),
    # wind up: sink onto the back leg, chest turned away behind the free hand, blade drawn back over the shoulder
    (0.09, dict(hips=(0.06, -0.19, -0.12), hips_r=(-52, 5, 4))),
    (0.12, dict(chest=(-32, 7, 7), head=(-5, 5, 0))),
    (0.14, dict(R=(0.58, 0.14, -0.12), RE=35, RB=(-130, 36, "R"), L=(0.0, 0.05, 0.94), LE=30, arc=0)),
    (0.13, dict(LF=(0.05, 0.30, 4, 0, 0.045), RF=(0.10, -0.31, 48, 4))),
    # the step reaches out, the hips fly open under a chest that is still behind them
    (0.19, dict(LF=(0.06, 0.41, 2, -16, 0.045), RB=(-108, 14, "F"), arc=0.7, hips_r=(-36, 6, 3))),
    (0.255, dict(LF=(0.06, 0.49, 2, 0, 0), hips=(0.0, -0.20, 0.07), hips_r=(-8, 6, -1), arc=1)),
    (0.26, dict(chest=(-28, 9, 4), R=(0.66, -0.06, 0.50), RE=25, L=(0.44, -0.40, 0.44))),
    # square to the opponent while the blade is on them; the chest goes on after it
    (0.34, dict(hips=(-0.02, -0.22, 0.14), hips_r=(9, 7, -3), R=(0.05, -0.05, 0.97), RE=20)),
    (0.35, dict(chest=(-3, 8, -2), head=(3, 4, 0))),
    (0.39, dict(RF=(0.09, -0.29, 28, 46), L=(0.64, -0.40, -0.42), LE=40)),
    (0.42, dict(hips=(-0.03, -0.225, 0.19), hips_r=(30, 10, -5), R=(-0.62, -0.13, 0.62), RE=30)),
    # follow through: the shoulder ends under the chin, and there the blade hangs for a moment
    (0.48, dict(chest=(42, 16, -9), R=(-0.74, -0.20, 0.42), RE=38, RB=(124, -10, "B"), head=(8, 6, 0))),
    (0.44, dict(arc=1)),
    (0.55, dict(arc=0)),
    (0.48, dict(hips=(-0.04, -0.225, 0.22), hips_r=(40, 11, -6))),
    (0.52, dict(L=(0.62, -0.44, -0.40))),
    # recover, in the order of the blow: the front foot pushes the hips back under a chest that is still turned away...
    (0.535, dict(chest=(43, 15, -9), R=(-0.74, -0.26, 0.42), RB=(120, -15, "B"))),
    (0.56, dict(hips=(-0.02, -0.20, 0.15), hips_r=(20, 9, -4))),
    (0.63, dict(hips=(0.01, -0.165, 0.05), hips_r=(-10, 7, 0))),
    # ...then the shoulders come round, and the blade last, a little past its place
    (0.60, dict(chest=(33, 13, -6), R=(-0.60, -0.40, 0.46), RE=36, RB=(100, -12), head=(5, 5, 0))),
    (0.66, dict(chest=(9, 11, -2), R=(-0.24, -0.50, 0.54), RE=34, RB=(56, 8), L=(0.34, -0.36, 0.14), LE=36)),
    (0.69, dict(hips=(0.025, -0.145, -0.005), hips_r=(-31, 5, 1))),
    (0.71, dict(chest=(-9, 10, 2), R=(0.08, -0.46, 0.57), RB=(20, 30), L=(0.10, -0.22, 0.52), LE=30, head=(0, 3, 0))),
    (0.735, dict(chest=(-13, 10, 3), R=(0.17, -0.41, 0.56), RB=(10, 40))),
    (0.48, dict(RF=(0.09, -0.29, 28, 44))),
    (0.54, dict(RF=(0.10, -0.31, 36, 16, 0.05))),
    (0.60, dict(RF=IDLE["RF"], LF=(0.06, 0.49, 2, 0, 0))),
    (0.66, dict(LF=(0.06, 0.38, 4, 0, 0.04))),
    (0.72, dict(LF=IDLE["LF"])),
    (0.76, IDLE),
]

# Back the way it came: the right foot passes, the back of the shoulder leads.
BACKSLASH = [
    (0.00, IDLE),
    (0.10, dict(hips=(-0.04, -0.19, -0.05), hips_r=(20, 6, -5))),
    (0.12, dict(chest=(44, 9, -8), head=(9, 5, 0))),
    (0.14, dict(R=(-0.66, 0.06, 0.42), RE=62, RB=(130, 32, "L"), L=(0.26, -0.50, 0.02), LE=30, arc=0)),
    (0.10, dict(RF=(0.10, -0.27, 32, 30, 0))),
    (0.19, dict(RF=(0.06, 0.18, 8, 0, 0.065), RB=(102, 14, "F"), arc=0.7, hips_r=(18, 8, -3))),
    (0.255, dict(RF=(0.08, 0.43, 4, 0, 0), hips=(0.0, -0.20, 0.10), hips_r=(-2, 9, 0), arc=1)),
    (0.26, dict(chest=(32, 11, -3), R=(-0.62, -0.02, 0.66), RE=48)),
    (0.33, dict(hips=(0.02, -0.22, 0.20), hips_r=(-28, 11, 4), R=(0.02, -0.04, 0.97), RE=24)),
    (0.35, dict(chest=(-8, 13, 4), head=(-2, 4, 0))),
    (0.39, dict(LF=(0.06, 0.24, 12, 42), L=(0.44, -0.62, -0.34), LE=36)),
    (0.42, dict(hips=(0.04, -0.215, 0.23), hips_r=(-44, 10, 6), R=(0.70, 0.0, 0.62), RE=24)),
    # the arm is thrown open, the free hand answers low behind the back
    (0.48, dict(chest=(-36, 6, 8), R=(0.88, 0.12, 0.26), RE=26, RB=(-124, 14, "B"), arc=1, head=(-7, 4, 0))),
    (0.53, dict(hips=(0.04, -0.20, 0.215), hips_r=(-48, 9, 6), L=(0.42, -0.66, -0.36), arc=0.8)),
    (0.55, dict(chest=(-37, 5, 8), R=(0.88, 0.03, 0.25), RB=(-122, 10, "B"))),
    (0.48, dict(LF=(0.06, 0.24, 11, 38))),
    (0.54, dict(LF=(0.06, 0.27, 8, 14, 0.05))),
    (0.60, dict(LF=IDLE["LF"], RF=(0.08, 0.43, 4, 0, 0))),
    (0.62, dict(arc=0)),
    (0.66, dict(RF=(0.09, 0.06, 24, 4, 0.06))),
    (0.60, dict(hips=(0.035, -0.17, 0.12), hips_r=(-42, 7, 4))),
    (0.62, dict(chest=(-29, 7, 6), R=(0.74, -0.16, 0.38), RE=28, RB=(-92, 14), head=(-4, 3, 0), L=(0.32, -0.54, -0.08))),
    (0.68, dict(hips=(0.02, -0.14, 0.02), hips_r=(-32, 5, 1), chest=(-16, 9, 3), R=(0.42, -0.36, 0.52), RE=32, RB=(-34, 28), L=(0.16, -0.32, 0.32))),
    (0.735, dict(hips_r=(-28, 5, 0), chest=(-8, 10, 2), R=(0.12, -0.42, 0.57), RE=34, RB=(18, 39), head=(0, 3, 0), L=(0.03, -0.18, 0.57), LE=30)),
    (0.73, dict(RF=IDLE["RF"])),
    (0.76, IDLE),
]

# Down through the middle: up onto the toes, then the whole weight drops with the blade.
CHOP = [
    (0.00, IDLE),
    (0.08, dict(hips=(0.03, -0.14, -0.06), hips_r=(-26, 6, 0), R=(0.10, -0.30, 0.50), RB=(-4, 66))),
    (0.17, dict(hips=(0.02, -0.035, -0.05), hips_r=(-24, -5, 0), chest=(-14, -12, 0), head=(0, -2, 0))),
    (0.18, dict(R=(-0.10, 0.70, 0.04), RE=30, RB=(-170, 62, "U"), L=(0.10, 0.04, 0.86), LE=28, arc=0)),
    (0.18, dict(LF=(0.05, 0.28, 4, 0, 0.06), RF=(0.09, -0.27, 36, 16))),
    (0.26, dict(R=(-0.12, 0.80, 0.12), arc=0.8, LF=(0.05, 0.36, 2, -12, 0.045))),
    (0.315, dict(LF=(0.05, 0.42, 2, 0, 0), hips=(0.0, -0.12, 0.10), hips_r=(-12, 6, 0), arc=1)),
    (0.32, dict(chest=(-6, -2, 0), R=(-0.13, 0.76, 0.46), L=(0.44, -0.34, 0.42), RE=26)),
    (0.39, dict(hips=(-0.01, -0.18, 0.19), hips_r=(-4, 12, 0), chest=(4, 12, 0), R=(-0.16, 0.50, 0.82), RE=20, head=(0, 4, 0))),
    (0.44, dict(R=(-0.18, 0.18, 0.93))),
    (0.46, dict(RF=(0.09, -0.27, 28, 40), L=(0.42, -0.62, -0.30), LE=34)),
    (0.48, dict(hips=(-0.02, -0.23, 0.21), hips_r=(2, 20, 0), chest=(8, 26, 0), R=(-0.20, -0.28, 0.88), RE=24, head=(0, 8, 0))),
    (0.54, dict(hips=(-0.02, -0.235, 0.20), hips_r=(3, 20, 0), chest=(10, 28, 0), R=(-0.26, -0.50, 0.70), RE=30, RB=(14, -50), arc=1)),
    (0.62, dict(hips=(-0.02, -0.22, 0.17), chest=(9, 25, 0), L=(0.42, -0.60, -0.26), arc=0.7)),
    (0.58, dict(RF=(0.09, -0.27, 28, 38))),
    (0.65, dict(RF=(0.09, -0.27, 33, 12, 0.05))),
    (0.72, dict(RF=IDLE["RF"], LF=(0.05, 0.42, 2, 0, 0), arc=0)),
    (0.77, dict(LF=(0.05, 0.34, 4, 0, 0.035))),
    # the legs lift the hips, the back straightens over them, and the point rises last
    (0.63, dict(hips_r=(2, 19, 0), R=(-0.26, -0.55, 0.66), RB=(14, -47))),
    (0.70, dict(hips=(-0.005, -0.18, 0.11), hips_r=(-10, 12, 0), chest=(7, 24, 0), R=(-0.21, -0.60, 0.60), RB=(13, -32), head=(0, 6, 0))),
    (0.77, dict(hips=(0.01, -0.135, 0.03), hips_r=(-25, 6, 0), chest=(-3, 15, 1), R=(-0.06, -0.56, 0.56), RE=32, RB=(12, 2), L=(0.26, -0.36, 0.24))),
    (0.84, dict(hips=(0.018, -0.128, 0.0), hips_r=(-32, 4, 0), chest=(-11, 9, 2), R=(0.12, -0.42, 0.56), RE=34, RB=(13, 34), head=(0, 3, 0), L=(0.06, -0.18, 0.57), LE=30)),
    (0.87, dict(R=(0.155, -0.39, 0.55), RB=(14, 40))),
    (0.83, dict(LF=IDLE["LF"])),
    (0.90, IDLE),
]

GUARD = merged(IDLE, dict(hips=(0.02, -0.19, -0.03), hips_r=(-28, 6, 0), chest=(-4, 9, 0), head=(0, 5, 0),
                          L=(0.02, -0.40, 0.42), LE=20, RF=(0.13, -0.34, 46, 6), LF=(0.08, 0.29, 6)))
COMBAT = dict(hips=(0, -0.045, 0.01), hips_r=(-12, 3, 0), chest=(-6, 6, 1), head=(0, 2, 0))

CLIPS = [
    Clip("Longsword_Idle", (3.6,), breathing(IDLE, 3.6, 4.0, 0.016, shift=0.035, point=4), loop=True),
    # the shoulders roll over the stride, the point hangs back and swings after them
    carried("Longsword_Walk", WALK, WALK_KEYS, IDLE, [
        (0.05, dict(R=(0.16, -0.46, 0.48), RE=34, RB=(18, 28), L=(0.04, -0.40, 0.52), LE=28)),
        (0.30, dict(R=(0.14, -0.40, 0.53), RE=34, RB=(12, 38), L=(0.08, -0.48, 0.40), LE=26)),
        (0.55, dict(R=(0.12, -0.46, 0.56), RE=34, RB=(6, 28), L=(0.14, -0.62, 0.20), LE=26)),
        (0.80, dict(R=(0.14, -0.40, 0.53), RE=34, RB=(12, 38), L=(0.08, -0.48, 0.38), LE=26)),
    ], **COMBAT),
    # the blade lies back over the shoulder, clear of the head, and beats time
    carried("Longsword_Run", RUN, RUN_KEYS, IDLE, [
        (0.04, dict(R=(0.20, -0.50, 0.14), RE=34, RB=(-142, 40, "F"))),
        (0.24, dict(R=(0.16, -0.60, 0.34), RE=32, RB=(-146, 56, "F"))),
        (0.54, dict(R=(0.10, -0.44, 0.50), RE=30, RB=(-154, 46, "F"))),
        (0.74, dict(R=(0.16, -0.60, 0.32), RE=32, RB=(-148, 58, "F"))),
    ], hips=(0, -0.01, 0.01), hips_r=(-3, 1, 0)),
    Clip("Longsword_Guard", (2.4,), breathing(GUARD, 2.4), loop=True),
    Clip("Longsword_Slash", (0.26, 0.42, 0.76), SLASH, lunge=0.8, left=(0.11, 0.25), right=(0.48, 0.60)),
    Clip("Longsword_Backslash", (0.26, 0.42, 0.76), BACKSLASH, lunge=0.8, right=(0.11, 0.25), left=(0.48, 0.60)),
    Clip("Longsword_Chop", (0.32, 0.48, 0.90), CHOP, lunge=1.1, left=(0.18, 0.31), right=(0.58, 0.72)),
]
