"""What blows, clashes and losses do to a fighter. One stretch each, stretched over the length of the stagger."""
from . import Clip, merged
from .stances import BALANCE, ONE_ARM, READY, UNARMED

T = 0.6  # seconds these are written for

# Pushed backwards: head and chest are flung back at once, then the hind foot catches the body, which takes its time.
BACK = [
    (0.00, merged(READY, dict(head=(0, 2, 0)))),
    (0.06, dict(chest=(6, -34, 4), hips=(0, -0.10, -0.14), hips_r=(-14, -16, 0), head=(0, -18, 0), R=(0.52, -0.06, 0.56), L=(0.56, 0.04, 0.60))),
    (0.08, dict(RF=(0.08, -0.40, 30, 0, 0.05), LF=(0.05, 0.24, 6, -18, 0))),
    (0.13, dict(chest=(4, -38, 4), hips=(0.01, -0.13, -0.24), hips_r=(-16, -18, 0), head=(0, -26, 0))),
    (0.15, dict(RF=(0.10, -0.66, 34, 0, 0), R=(0.74, -0.14, 0.20), L=(0.78, 0.02, 0.26), LF=(0.05, 0.20, 6, -24, 0))),
    (0.25, dict(chest=(-2, -6, 0), hips=(0.02, -0.26, -0.28), hips_r=(-18, 2, 0), head=(0, -2, 0), LF=(0.05, 0.16, 6, 0, 0))),
    (0.33, dict(chest=(-4, 17, 0), head=(0, 10, 0), R=(0.46, -0.46, 0.30), L=(0.46, -0.38, 0.36))),
    (0.43, dict(chest=(-6, 16, 0), hips=(0.01, -0.20, -0.18), hips_r=(-18, 8, 0), RF=(0.09, -0.46, 34, 0, 0.03))),
    (0.51, dict(RF=READY["RF"], LF=READY["LF"])),
    (T, READY),
]
# Pushed forwards, from behind.
FRONT = [
    (0.00, merged(READY, dict(head=(0, -4, 0)))),
    (0.06, dict(chest=(-4, 42, 0), hips=(0, -0.10, 0.14), hips_r=(-10, 14, 0), head=(0, -18, 0), R=(0.36, -0.40, -0.30), L=(0.36, -0.34, -0.26))),
    (0.09, dict(RF=(0.08, 0.05, 14, 0, 0.06), LF=(0.05, 0.22, 6, 14, 0))),
    (0.15, dict(chest=(-2, 46, 0), hips=(0, -0.18, 0.22), hips_r=(0, 18, 0), head=(0, 22, 0), RF=(0.08, 0.52, 4, 0, 0))),
    (0.22, dict(R=(0.40, -0.52, 0.50), L=(0.44, -0.44, 0.52), LF=(0.05, 0.20, 8, 30, 0))),
    (0.30, dict(chest=(0, 26, 0), hips=(0, -0.26, 0.24), hips_r=(2, 14, 0), head=(0, 6, 0))),
    (0.42, dict(chest=(-4, 14, 0), hips=(0, -0.15, 0.10), RF=(0.08, 0.14, 18, 0, 0.05), LF=(0.05, 0.24, 6, 0, 0))),
    (0.51, dict(RF=READY["RF"])),
    (T, READY),
]
# Pushed to the left.
SIDE = [
    (0.00, merged(READY, dict(head=(0, 2, 4)))),
    (0.06, dict(chest=(18, 4, -32), hips=(-0.12, -0.11, 0), hips_r=(-6, 4, -10), head=(-6, 4, 10), R=(0.52, -0.34, 0.40), L=(0.10, -0.30, 0.56))),
    (0.10, dict(LF=(0.26, 0.20, 10, 0, 0.05), RF=(0.10, -0.25, 34, 12, 0))),
    (0.15, dict(chest=(22, 6, -36), hips=(-0.20, -0.17, 0), hips_r=(-4, 4, -12), head=(4, 4, -16), LF=(0.42, 0.16, 16, 0, 0))),
    (0.20, dict(R=(0.50, -0.10, 0.40), L=(0.72, -0.30, 0.16))),
    (0.30, dict(chest=(-2, 14, 6), hips=(-0.20, -0.26, 0), hips_r=(-12, 8, 2), head=(0, 4, 2), RF=(0.06, -0.22, 32, 22, 0))),
    (0.42, dict(chest=(-6, 12, 2), hips=(-0.08, -0.16, 0), LF=(0.22, 0.20, 10, 0, 0.04), RF=(0.08, -0.25, 34, 0, 0))),
    (0.51, dict(LF=READY["LF"])),
    (T, READY),
]
# The weapon is knocked wide and takes the arm, the shoulder and the balance with it.
PARRIED = [
    (0.00, merged(READY, dict(R=(0.40, 0.0, 0.70), RB=(-30, 40, "B")))),
    (0.08, dict(chest=(-34, -14, 8), hips=(0.03, -0.09, -0.08), hips_r=(-28, -6, 2), head=(2, 4, 0), R=(0.80, 0.38, 0.10), RE=40, RB=(-104, 58, "B"), L=(0.40, -0.10, 0.60))),
    (0.12, dict(RF=(0.10, -0.40, 40, 0, 0.05), LF=(0.05, 0.24, 6, -14, 0))),
    (0.18, dict(chest=(-44, -18, 10), hips=(0.05, -0.12, -0.17), hips_r=(-34, -8, 3), R=(0.78, 0.44, -0.16), RE=44, RB=(-140, 56, "B"), L=(0.62, 0.0, 0.40), LE=44, RF=(0.12, -0.60, 46, 0, 0))),
    (0.32, dict(chest=(-34, 4, 6), hips=(0.05, -0.24, -0.20), hips_r=(-34, 6, 2), head=(2, 8, 0), R=(0.72, -0.10, -0.12), RB=(-130, 14, "B"), L=(0.56, -0.30, 0.36), LF=(0.05, 0.22, 6, 0, 0))),
    (0.44, dict(chest=(-16, 14, 2), hips=(0.02, -0.18, -0.12), hips_r=(-26, 8, 0), R=(0.34, -0.48, 0.30), RB=(-60, 14, "D"), L=(0.20, -0.44, 0.44), RF=(0.10, -0.42, 40, 0, 0.03))),
    (0.52, dict(RF=READY["RF"])),
    (T, merged(READY, dict(R=(0.02, -0.52, 0.48), RB=(8, 40)))),
]
# The right arm is gone: the shoulder is thrown back, the other hand goes to where it was.
ARM = [
    (0.00, READY),
    (0.06, dict(chest=(-34, -6, 10), hips=(0.02, -0.10, -0.05), hips_r=(-24, -2, 2), head=(-10, -8, 8), L=(0.30, -0.10, 0.60))),
    (0.12, dict(RF=(0.08, -0.36, 38, 0, 0.04))),
    (0.18, dict(chest=(-30, 14, 14), hips=(0.04, -0.17, -0.12), hips_r=(-28, 10, 4), RF=(0.10, -0.48, 42, 0, 0))),
    (0.20, dict(L=(-0.62, -0.16, 0.44), LE=20, head=(-26, 22, 6), R=(0.20, -0.70, 0.10))),
    (0.34, dict(chest=(-22, 30, 12), hips=(0.03, -0.24, -0.10), hips_r=(-26, 16, 4), L=(-0.64, -0.14, 0.42), head=(-22, 28, 6))),
    # it does not get up from that again: what follows is as low as a one-armed fighter stands
    (0.48, dict(chest=(-20, 25, 8), hips=(0.02, -0.21, -0.03), hips_r=(-26, 12, 3), L=(-0.40, 0.04, 0.52), head=(-4, 12, 2), RF=(0.10, -0.38, 44, 6, 0.03))),
    (0.54, dict(RF=ONE_ARM["RF"])),
    (T, ONE_ARM),
]
# The left leg is gone: the body drops into the gap, arms windmill, the right leg catches the balance.
LEG = [
    (0.00, merged(BALANCE, dict(hips=(0.0, -0.06, 0), chest=(0, 6, 0)))),
    (0.09, dict(hips=(-0.03, -0.17, 0.02), hips_r=(8, 6, -14), chest=(10, 10, -20), head=(6, 10, 4), R=(0.80, 0.20, 0.10), L=(0.40, -0.80, 0.10))),
    (0.18, dict(hips=(0.05, -0.25, 0.02), hips_r=(4, 10, -9), chest=(4, 20, -10), R=(0.60, 0.70, 0.10), RE=50, L=(0.86, -0.20, 0.20), LE=50)),
    (0.27, dict(hips=(0.15, -0.20, 0.0), hips_r=(-4, 6, 6), chest=(-8, 6, 14), head=(0, 4, -4), R=(0.70, 0.10, 0.50), L=(0.70, 0.52, 0.10), RF=(-0.045, 0, 10, 14, 0))),
    (0.37, dict(hips=(0.13, -0.12, 0.0), hips_r=(0, 4, 4), chest=(4, 10, -14), R=(0.86, -0.30, 0.10), L=(0.82, 0.10, 0.20), RF=(-0.045, 0, 6, 0, 0))),
    (0.48, dict(hips=(0.11, -0.12, 0.0), chest=(-2, 10, -2), R=(0.70, -0.30, 0.20), L=(0.76, -0.30, 0.20), head=(0, 3, 0))),
    (T, BALANCE),
]
# The hand is empty: it springs open, the eyes go to it, the body backs off.
DISARMED = [
    (0.00, READY),
    (0.08, dict(chest=(-22, -8, 4), hips=(0.02, -0.08, -0.08), hips_r=(-22, -2, 0), R=(0.56, 0.10, 0.50), RE=36, L=(0.10, -0.30, 0.50), head=(-22, 6, 0))),
    (0.12, dict(RF=(0.09, -0.36, 36, 0, 0.04))),
    (0.20, dict(chest=(-24, 4, 4), hips=(0.03, -0.16, -0.15), hips_r=(-24, 4, 0), R=(0.36, -0.16, 0.52), head=(-24, 14, 0), RF=(0.10, -0.46, 38, 0, 0))),
    (0.40, dict(chest=(-10, 14, 0), hips=(0.01, -0.17, -0.06), head=(0, 4, 0), R=(-0.14, 0.0, 0.52), L=(-0.14, 0.06, 0.62), RF=(0.09, -0.34, 36, 0, 0.03))),
    (0.48, dict(RF=UNARMED["RF"])),
    (T, UNARMED),
]
# Over the right shoulder and back: the weapons change at 0.45 of the time.
DRAW = [
    (0.00, merged(READY, dict(RB=(8, 40)))),
    (0.14, dict(chest=(-16, 2, 4), R=(0.44, 0.10, 0.36), RE=40, RB=(-120, 70, "F"), L=(0.10, -0.40, 0.44))),
    (0.25, dict(chest=(-26, -4, 8), hips=(0.02, -0.11, -0.02), hips_r=(-22, 2, 0), R=(0.06, 0.34, -0.24), RE=56, RB=(172, -52, "B"), head=(0, 2, 0))),
    (0.30, dict(R=(0.05, 0.32, -0.26), RE=56, RB=(172, -54, "B"))),
    (0.40, dict(chest=(-12, 6, 2), hips=(0.0, -0.13, 0.02), R=(0.14, 0.50, 0.16), RE=44, RB=(-168, 66, "U"))),
    (0.50, dict(chest=(-2, 12, 0), R=(0.02, -0.20, 0.72), RE=28, RB=(0, 24, "D"))),
    (T, merged(READY, dict(R=(0.02, -0.50, 0.50), RB=(8, 40)))),
]
# Tried to strike with an arm that is not there.
REFUSED = [
    (0.00, READY),
    (0.12, dict(chest=(-22, 4, 4), hips_r=(-24, 3, 0), hips=(0.02, -0.11, -0.03))),
    (0.24, dict(chest=(24, 14, -8), hips_r=(2, 6, 0), hips=(-0.01, -0.13, 0.06), head=(0, 4, 0), R=(-0.10, -0.40, 0.40))),
    (0.36, dict(chest=(4, 14, 2), head=(-28, 24, 4), L=(-0.30, -0.36, 0.44))),
    (0.48, dict(head=(-22, 20, 2), chest=(-4, 12, 0))),
    (T, READY),
]

CLIPS = [Clip("React_" + name, (T,), keys) for name, keys in dict(
    Back=BACK, Front=FRONT, Side=SIDE, Parried=PARRIED, ArmLost=ARM, LegLost=LEG, WeaponLost=DISARMED, Draw=DRAW,
    Refused=REFUSED).items()]
