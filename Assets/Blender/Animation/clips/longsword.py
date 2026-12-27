"""Longsword: balanced. A step into the blow, hips before shoulders before arm, an honest follow-through."""
from . import Clip, merged
from .move import RUN, RUN_KEYS, WALK, WALK_KEYS, carried
from .stances import LONGSWORD as IDLE
from .stances import breathing

# Flat and low: coiled behind the free hand, still for a moment, then thrown open into the longest step.
SLASH = [
    (0.00, IDLE),
    (0.08, dict(hips=(0.05, -0.25, -0.11), hips_r=(-58, 6, 5))),
    (0.11, dict(chest=(-36, 8, 8), head=(-6, 5, 0))),
    (0.13, dict(R=(0.62, 0.12, -0.12), RE=35, RB=(-138, 26, "R"), L=(-0.06, 0.02, 0.97), LE=20, arc=0)),
    (0.12, dict(LF=(0.05, 0.28, 4, 6, 0.02), RF=(0.12, -0.33, 50, 2))),
    # stillness: only the weight goes on creeping back
    (0.19, dict(hips=(0.06, -0.27, -0.12), hips_r=(-60, 6, 5), chest=(-38, 8, 9), RB=(-141, 24, "R"), arc=0)),
    (0.19, dict(LF=(0.06, 0.42, 2, -12, 0.06), L=(-0.04, 0.0, 0.97))),
    (0.255, dict(LF=(0.07, 0.54, 2, 0, 0), hips=(0.01, -0.27, 0.05), hips_r=(-10, 6, -1), arc=1)),
    (0.26, dict(chest=(-30, 9, 4), R=(0.66, 0.0, 0.50), RE=25, L=(0.44, -0.36, 0.44))),
    (0.34, dict(hips=(-0.02, -0.29, 0.14), hips_r=(10, 7, -3), R=(0.05, 0.02, 0.97), RE=20)),
    (0.35, dict(chest=(-3, 8, -2), head=(4, 4, 0))),
    (0.39, dict(RF=(0.10, -0.38, 30, 50), L=(0.70, -0.24, -0.40), LE=40)),
    (0.42, dict(hips=(-0.03, -0.31, 0.19), hips_r=(34, 10, -6), R=(-0.62, -0.08, 0.62), RE=30)),
    # follow through: the blade goes all the way around the far shoulder, the free arm is thrown back, and there it hangs
    (0.44, dict(arc=1)),
    (0.50, dict(chest=(46, 15, -10), R=(-0.80, -0.06, 0.36), RE=38, RB=(142, 4, "B"), head=(10, 6, 0))),
    (0.48, dict(hips=(-0.04, -0.32, 0.22), hips_r=(44, 11, -7), L=(0.70, -0.20, -0.52), arc=0)),
    (0.55, dict(hips=(-0.035, -0.31, 0.21), chest=(47, 14, -10), R=(-0.80, -0.10, 0.36), RB=(147, -2, "B"))),
    (0.53, dict(hips_r=(43, 11, -7), RF=(0.10, -0.38, 30, 48), L=(0.68, -0.26, -0.50), LE=40)),
    # recover, in the order of the blow: the front foot pushes the hips back under a chest that is still turned away...
    (0.60, dict(hips=(0.0, -0.23, 0.12), hips_r=(12, 9, -3), RF=IDLE["RF"][:3] + (14, 0.05), LF=(0.07, 0.54, 2, 0, 0))),
    (0.66, dict(hips=(-0.01, -0.11, 0.02), hips_r=(-22, 6, 0), RF=IDLE["RF"])),
    # ...then the shoulders come round, and the blade last, low through the front and a little past its place
    (0.61, dict(chest=(32, 13, -6), R=(-0.58, -0.40, 0.48), RE=34, RB=(104, -14), head=(5, 5, 0))),
    (0.665, dict(chest=(6, 11, -1), R=(-0.12, -0.62, 0.54), RE=28, RB=(34, -20), L=(0.36, -0.34, 0.16), LE=38)),
    (0.71, dict(hips_r=(-37, 4, 1), chest=(-12, 6, 2), R=(0.36, -0.66, 0.36), RE=22, RB=(-44, -27), head=(0, 3, 0))),
    (0.74, dict(chest=(-17, 5, 3), R=(0.53, -0.61, 0.19), RE=20, RB=(-80, -24), L=(-0.06, -0.24, 0.60), LE=34)),
    (0.67, dict(LF=(0.07, 0.42, 4, 0, 0.045))),
    (0.73, dict(LF=IDLE["LF"])),
    (0.76, IDLE),
]

# Rising: wound up small, the blade low behind the far hip, and out of the knees up to the tallest he gets.
BACKSLASH = [
    (0.00, IDLE),
    (0.09, dict(hips=(-0.04, -0.33, -0.03), hips_r=(32, 12, -7))),
    (0.12, dict(chest=(44, 20, -10), head=(9, 0, 0))),
    (0.14, dict(R=(-0.62, -0.34, 0.42), RE=56, RB=(140, -20, "L"), L=(0.34, -0.40, 0.10), LE=44, arc=0)),
    (0.12, dict(LF=(0.07, 0.28, 6, 4), RF=(0.12, -0.30, 40, 24, 0))),
    (0.19, dict(hips=(-0.05, -0.35, -0.03), hips_r=(33, 13, -7), chest=(46, 21, -10), RB=(142, -20, "L"), arc=0)),
    (0.20, dict(RF=(0.07, 0.20, 10, 0, 0.08))),
    (0.255, dict(RF=(0.08, 0.46, 4, 0, 0), hips=(0.0, -0.27, 0.06), hips_r=(4, 9, -1), arc=1)),
    (0.26, dict(chest=(34, 11, -3), R=(-0.62, 0.02, 0.66), RE=48)),
    (0.33, dict(hips=(0.02, -0.17, 0.15), hips_r=(-26, 8, 4), R=(0.02, -0.02, 0.97), RE=24)),
    (0.35, dict(chest=(-8, 9, 4), head=(-2, 3, 0))),
    (0.39, dict(LF=(0.06, 0.24, 12, 46), L=(0.52, -0.66, -0.20), LE=30)),
    (0.42, dict(hips=(0.04, -0.07, 0.22), hips_r=(-46, 3, 7), R=(0.72, 0.10, 0.58), RE=24)),
    (0.435, dict(arc=1)),
    # up on the toes, the chest open, the blade carried up over the shoulder
    (0.485, dict(chest=(-40, -9, 10), R=(0.72, 0.60, 0.10), RE=30, RB=(-116, 50, "B"), head=(-9, 0, 0), arc=0)),
    (0.49, dict(hips=(0.05, -0.035, 0.23), hips_r=(-52, 0, 8), L=(0.54, -0.74, -0.34), LE=26, LF=(0.06, 0.24, 11, 52))),
    (0.55, dict(hips=(0.05, -0.045, 0.22), hips_r=(-51, 1, 8), chest=(-40, -8, 10), R=(0.74, 0.55, 0.08), RB=(-120, 46, "B"), LF=(0.06, 0.24, 11, 46))),
    (0.60, dict(LF=(0.065, 0.28, 8, 14, 0.05))),
    (0.61, dict(hips=(0.045, -0.13, 0.14), hips_r=(-44, 6, 5), chest=(-32, 2, 8), R=(0.78, 0.20, 0.10), RB=(-108, 26), RF=(0.08, 0.46, 4, 0, 0), head=(-5, 2, 0))),
    (0.655, dict(LF=IDLE["LF"], RF=(0.11, 0.10, 24, 6, 0.07))),
    (0.67, dict(hips=(0.0, -0.13, 0.04), hips_r=(-34, 6, 2), chest=(-20, 7, 4), R=(0.66, -0.30, 0.18), RE=24, RB=(-88, -8), L=(0.22, -0.46, 0.24), LE=34)),
    (0.72, dict(RF=IDLE["RF"])),
    (0.735, dict(hips=(-0.02, -0.10, -0.02), chest=(-13, 5, 2), R=(0.51, -0.65, 0.21), RE=20, RB=(-72, -30), head=(0, 3, 0))),
    (0.76, IDLE),
]

# From overhead with a leap: crouch, both hands up behind the head, off the ground, and down onto one knee's height with the
# whole weight.
CHOP = [
    (0.00, IDLE),
    (0.08, dict(hips=(0.03, -0.31, -0.05), hips_r=(-26, 13, 0), chest=(-10, 14, 0), R=(0.20, -0.10, 0.50), RE=30, RB=(-30, 62))),
    (0.10, dict(L=(0.10, -0.10, 0.62), LE=40, RF=(0.12, -0.30, 40, 14), LF=(0.06, 0.31, 4))),
    (0.17, dict(R=(-0.16, 0.78, -0.04), RE=30, RB=(-174, 40, "U"), L=(-0.22, 0.74, 0.04), LE=34, arc=0)),
    (0.17, dict(RF=(0.10, -0.26, 34, 44, 0.02), LF=(0.05, 0.33, 4, -8, 0.05))),
    (0.18, dict(hips=(0.02, 0.0, 0.0), hips_r=(-18, -9, 0), chest=(-10, -17, 0), head=(0, 2, 0))),
    # in the air, bent like a bow
    (0.26, dict(hips=(0.0, 0.09, 0.05), hips_r=(-14, -4, 0), chest=(-8, -18, 0), R=(-0.16, 0.80, 0.0), RB=(-174, 34, "U"), arc=0,
                RF=(0.10, -0.24, 26, 56, 0.17), LF=(0.06, 0.36, 2, -4, 0.19))),
    (0.315, dict(hips=(0.0, 0.05, 0.10), hips_r=(-10, 8, 0), arc=1, L=(0.10, 0.50, 0.50))),
    (0.32, dict(chest=(-6, -4, 0), R=(-0.13, 0.78, 0.46), RE=26)),
    (0.39, dict(LF=(0.07, 0.46, 2, 0, 0), RF=(0.11, -0.24, 26, 48, 0.02))),
    (0.39, dict(hips=(-0.01, -0.16, 0.18), hips_r=(-2, 16, 0), chest=(4, 14, 0), R=(-0.16, 0.52, 0.82), RE=20, head=(0, 5, 0))),
    (0.44, dict(R=(-0.18, 0.20, 0.93), RF=(0.11, -0.26, 26, 44, 0))),
    (0.46, dict(L=(0.60, -0.30, -0.44), LE=36)),
    (0.48, dict(hips=(-0.02, -0.34, 0.21), hips_r=(3, 25, 0), chest=(8, 30, 0), R=(-0.20, -0.26, 0.88), RE=24, head=(0, 10, 0))),
    # folded over the blade, the free arm up behind
    (0.54, dict(hips=(-0.02, -0.42, 0.21), hips_r=(4, 28, 0), chest=(10, 36, 0), R=(-0.26, -0.46, 0.72), RE=30, RB=(12, -40), L=(0.62, 0.02, -0.60), arc=1, head=(0, 12, 0))),
    (0.62, dict(hips=(-0.02, -0.41, 0.20), hips_r=(4, 27, 0), chest=(10, 35, 0), R=(-0.26, -0.48, 0.70), RB=(12, -40), L=(0.62, -0.04, -0.58), arc=0.6)),
    (0.63, dict(LF=(0.07, 0.46, 2, 0, 0), RF=(0.11, -0.26, 26, 42, 0))),
    (0.70, dict(hips=(0.0, -0.31, 0.13), hips_r=(-6, 20, 0), chest=(6, 28, 0), R=(-0.18, -0.62, 0.60), RB=(4, -36), RF=(0.13, -0.33, 40, 14, 0.05), arc=0)),
    (0.77, dict(hips=(0.0, -0.16, 0.05), hips_r=(-22, 10, 0), chest=(-4, 14, 0), R=(0.08, -0.72, 0.48), RE=26, RB=(-22, -34), RF=IDLE["RF"], L=(0.34, -0.42, 0.10), head=(0, 5, 0))),
    (0.78, dict(LF=(0.07, 0.38, 4, 0, 0.045))),
    (0.84, dict(hips=(-0.018, -0.095, -0.02), hips_r=(-35, 4, 1), chest=(-13, 6, 2), R=(0.42, -0.67, 0.30), RE=21, RB=(-62, -29), L=(0.02, -0.26, 0.56), LE=34, LF=IDLE["LF"], head=(0, 3, 0))),
    (0.87, dict(chest=(-15, 5, 2), R=(0.52, -0.61, 0.21), RB=(-78, -24))),
    (0.90, IDLE),
]

# The wave: a salute, tall and quite still, the blade upright before the face and the other palm on it. Then the body drops and
# winds up over the far hip, comes up out of the knees with everything it has, and stands wide open while the wave flies.
AIR_SLASH = [
    (0.00, IDLE),
    (0.10, dict(hips=(0.0, -0.05, -0.03), hips_r=(-16, 0, 1), chest=(-4, -2, 1))),
    (0.14, dict(LF=(0.06, 0.24, 6), R=(-0.32, -0.02, 0.58), RE=62, RB=(-10, 82, "L"), L=(-0.34, 0.16, 0.52), LE=44, arc=0)),
    (0.16, dict(hips=(0.0, -0.02, -0.04), hips_r=(-10, -4, 0), chest=(2, -8, 0), head=(0, 5, 0))),
    (0.27, dict(hips=(0.0, -0.015, -0.045), hips_r=(-9, -5, 0), chest=(3, -9, 0), R=(-0.32, 0.01, 0.57), RB=(-8, 85, "L"), L=(-0.34, 0.26, 0.50), LE=46, arc=0)),
    (0.35, dict(hips=(-0.04, -0.26, -0.05), hips_r=(26, 10, -5), RF=(0.12, -0.32, 38, 20))),
    (0.37, dict(chest=(38, 18, -8), head=(9, 0, 0), R=(-0.62, -0.16, 0.42), RE=58, RB=(118, 22, "L"), L=(0.24, -0.30, 0.22), LE=44)),
    (0.40, dict(hips=(-0.05, -0.34, -0.04), hips_r=(34, 13, -7), LF=(0.06, 0.24, 6))),
    (0.41, dict(chest=(48, 21, -10), R=(-0.64, -0.30, 0.38), RB=(148, -6, "L"), RF=(0.09, 0.10, 14, 0, 0.09))),
    (0.465, dict(RF=(0.08, 0.44, 4, 0, 0), hips=(0.0, -0.27, 0.07), hips_r=(6, 10, -1), arc=1)),
    (0.47, dict(chest=(34, 11, -3), R=(-0.62, 0.0, 0.66), RE=48)),
    (0.53, dict(hips=(0.03, -0.16, 0.17), hips_r=(-28, 7, 5), R=(0.02, 0.0, 0.97), RE=22, chest=(-6, 9, 4), head=(-4, 3, 0), L=(0.40, -0.60, 0.0), LE=34)),
    (0.60, dict(hips=(0.05, -0.07, 0.23), hips_r=(-50, 1, 8), R=(0.78, 0.08, 0.54), RE=20, chest=(-30, 0, 9), LF=(0.06, 0.18, 12, 48), arc=1)),
    # wide open: one line from the blade through the chest to the other hand
    (0.665, dict(chest=(-44, -10, 11), R=(0.95, 0.18, -0.10), RE=16, RB=(-112, 14, "B"), L=(0.88, 0.02, -0.34), LE=18, head=(-12, 0, 0), arc=0)),
    (0.67, dict(hips=(0.06, -0.055, 0.24), hips_r=(-56, -2, 9), LF=(0.06, 0.18, 12, 52))),
    (0.84, dict(hips=(0.06, -0.07, 0.23), hips_r=(-55, 0, 9), chest=(-43, -8, 10), R=(0.94, 0.12, -0.10), RB=(-116, 9, "B"), L=(0.87, -0.05, -0.32), LF=(0.06, 0.18, 12, 48))),
    (0.90, dict(LF=(0.065, 0.24, 9, 14, 0.05))),
    (0.92, dict(hips=(0.045, -0.13, 0.14), hips_r=(-46, 5, 6), chest=(-33, 2, 8), R=(0.82, -0.12, 0.06), RE=18, RB=(-104, -4), RF=(0.08, 0.44, 4, 0, 0), head=(-6, 2, 0))),
    (0.96, dict(LF=IDLE["LF"])),
    (0.985, dict(RF=(0.11, 0.08, 24, 6, 0.07))),
    (1.01, dict(hips=(0.0, -0.13, 0.03), hips_r=(-35, 6, 2), chest=(-20, 7, 4), R=(0.62, -0.46, 0.18), RE=20, RB=(-86, -18), L=(0.18, -0.40, 0.32), LE=32)),
    (1.05, dict(RF=IDLE["RF"], head=(0, 3, 0))),
    (1.10, IDLE),
]

GUARD = merged(IDLE, dict(hips=(-0.01, -0.13, -0.03), hips_r=(-28, 5, 0), chest=(-4, 7, 0), head=(0, 5, 0),
                          L=(0.02, -0.40, 0.42), LE=20, RF=(0.13, -0.34, 46, 6), LF=(0.08, 0.29, 6)))
COMBAT = dict(hips=(0, -0.045, 0.01), hips_r=(-12, 3, 0), chest=(-6, 6, 1), head=(0, 2, 0))

CLIPS = [
    Clip("Longsword_Idle", (3.6,), breathing(IDLE, 3.6, 4.0, 0.016, shift=0.035, point=4), loop=True),
    # the blade stays out at the side and swings against the stride
    carried("Longsword_Walk", WALK, WALK_KEYS, IDLE, [
        (0.05, dict(R=(0.48, -0.66, 0.14), RE=22, RB=(-88, -22), L=(0.06, -0.52, 0.50), LE=30)),
        (0.30, dict(R=(0.50, -0.60, 0.22), RE=20, RB=(-74, -30), L=(0.10, -0.62, 0.30), LE=26)),
        (0.55, dict(R=(0.48, -0.66, 0.32), RE=20, RB=(-60, -22), L=(0.18, -0.78, 0.02), LE=24)),
        (0.80, dict(R=(0.50, -0.60, 0.22), RE=20, RB=(-74, -30), L=(0.10, -0.62, 0.28), LE=26)),
    ], **COMBAT),
    # leaning into it, the blade trails low behind and the free arm does the work of two
    carried("Longsword_Run", RUN, RUN_KEYS, IDLE, [
        (0.04, dict(R=(0.62, -0.50, -0.34), RE=22, RB=(-146, -6, "L"), L=(-0.10, -0.24, 0.62), LE=44)),
        (0.24, dict(R=(0.60, -0.58, -0.26), RE=22, RB=(-140, -12, "L"), L=(0.14, -0.62, 0.12), LE=34)),
        (0.36, dict(R=(0.60, -0.52, -0.24), RE=22, RB=(-138, -6, "L"), L=(0.24, -0.62, -0.38), LE=30)),
        (0.54, dict(R=(0.60, -0.58, -0.28), RE=22, RB=(-142, -12, "L"), L=(0.14, -0.66, 0.10), LE=34)),
    ], hips=(0, -0.05, 0.05), hips_r=(-8, 8, 0), chest=(-6, 8, 0), head=(0, 2, 0)),
    Clip("Longsword_Guard", (2.4,), breathing(GUARD, 2.4), loop=True),
    Clip("Longsword_Slash", (0.26, 0.42, 0.76), SLASH, lunge=0.8, left=(0.13, 0.25), right=(0.53, 0.66)),
    Clip("Longsword_Backslash", (0.26, 0.42, 0.76), BACKSLASH, lunge=0.8, right=(0.13, 0.25), left=(0.55, 0.655)),
    Clip("Longsword_AirSlash", (0.46, 0.60, 1.10), AIR_SLASH),
    Clip("Longsword_Chop", (0.32, 0.48, 0.90), CHOP, lunge=1.1, left=(0.17, 0.39), right=(0.17, 0.39)),
]
