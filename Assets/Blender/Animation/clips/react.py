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
# The blade is slapped away and takes everything with it: the arm flies up and behind, the chest lies open, one foot goes far
# back to save the balance. There it hangs, which is the moment to strike it, and only then gathers itself.
PARRIED = [
    (0.00, merged(READY, dict(R=(0.40, 0.0, 0.70), RB=(-30, 40, "B")))),
    (0.06, dict(chest=(-38, -18, 10), hips=(0.03, -0.07, -0.08), hips_r=(-30, -8, 3), head=(4, 16, 0), R=(0.84, 0.44, 0.10), RE=40, RB=(-104, 62, "B"), L=(0.50, 0.0, 0.62))),
    (0.10, dict(RF=(0.12, -0.46, 40, 0, 0.09), LF=(0.05, 0.24, 6, -20, 0))),
    (0.16, dict(chest=(-54, -30, 14), hips=(0.06, -0.10, -0.24), hips_r=(-42, -14, 4), head=(2, -10, 4), R=(0.76, 0.58, -0.22), RE=46, RB=(-146, 52, "B"), L=(0.86, 0.12, 0.30), LE=50, RF=(0.15, -0.76, 50, 10, 0))),
    (0.30, dict(chest=(-50, -20, 12), hips=(0.07, -0.24, -0.30), hips_r=(-42, -4, 3), head=(2, 14, 4), R=(0.84, 0.30, -0.28), RB=(-140, 24, "B"), L=(0.84, -0.12, 0.30), LF=(0.05, 0.22, 6, 0, 0))),
    (0.42, dict(chest=(-42, 0, 8), hips=(0.06, -0.26, -0.24), R=(0.78, -0.10, -0.16), RB=(-130, 0, "B"), L=(0.62, -0.32, 0.36))),
    (0.53, dict(chest=(-22, 14, 2), hips=(0.02, -0.18, -0.10), hips_r=(-34, 8, 0), R=(0.42, -0.48, 0.24), RB=(-70, 8, "D"), L=(0.20, -0.44, 0.44), RF=(0.12, -0.46, 44, 0, 0.05))),
    (0.61, dict(RF=READY["RF"])),
    (0.65, merged(READY, dict(R=(0.02, -0.52, 0.48), RB=(8, 40)))),
]
# Knocked off its feet. The runtime turns the body over in the direction it is pushed, from FALL to the ground and from RISE
# up again (Moves.knockdown), and lies it on whatever is lowest; these are the limbs meanwhile, and "forward" is up while it
# lies on its back. The weapon is laid beside it by the runtime. Between LIE and RISE it can lie for as long as it has to.
LYING = 1.3
# Backwards: the hips go first, head and hands trail, the legs fly up; down on the shoulder blades, the heels follow.
DOWN_BACK = [
    (0.00, READY),
    (0.06, dict(chest=(4, 24, 2), hips=(0, -0.02, -0.10), hips_r=(-10, 12, 0), head=(0, 36, 0), R=(0.38, 0.0, 0.86), L=(0.42, 0.06, 0.86), RF=(0.10, -0.06, 20, 10, 0.08), LF=(0.08, 0.34, 6, -24, 0.12))),
    (0.17, dict(chest=(2, 20, 0), hips=(0, -0.04, 0), hips_r=(0, 0, 0), head=(0, 34, 0), R=(0.72, 0.42, 0.50), L=(0.76, 0.48, 0.46), RF=(0.15, 0.50, 10, -20, 0.26), LF=(0.13, 0.72, 6, -30, 0.36))),
    (0.28, dict(chest=(0, 4, 0), head=(0, -4, 0), R=(0.86, 0.36, 0.06), L=(0.88, 0.40, 0.04), RF=(0.17, 0.62, 10, -10, 0.22), LF=(0.15, 0.56, 8, -10, 0.26))),
    (0.35, dict(chest=(0, -16, 0), hips_r=(0, -8, 0), head=(0, -14, 0), R=(0.90, 0.24, 0.12), L=(0.92, 0.28, 0.12), RF=(0.18, 0.26, 12, 16, 0.04))),
    (0.44, dict(chest=(2, 2, 0), hips_r=(0, 0, 0), head=(0, 10, 0), R=(0.90, 0.16, -0.04), L=(0.92, 0.14, -0.04), RF=(0.20, -0.04, 20, 24, 0.0), LF=(0.16, 0.04, 14, 14, 0.02))),
    (0.52, dict(chest=(3, 0, 0), head=(4, 4, 0), LF=(0.14, 0.02, 12, 40, 0.14))),
    (0.62, dict(chest=(4, 6, 2), head=(0, 18, 0), R=(0.84, -0.06, -0.02), L=(0.78, -0.30, -0.06), LF=(0.12, 0.05, 10, 56, 0.34))),
    (0.76, dict(chest=(10, 22, 4), hips_r=(0, 6, 0), head=(0, 34, 0), R=(0.70, -0.20, 0.20), L=(0.66, -0.52, -0.16), RF=(0.14, 0.18, 14, 20, 0.24), LF=(0.10, 0.16, 8, 30, 0.40))),
    # up over the feet, one hand behind it on the ground
    (0.90, dict(hips=(0, -0.40, -0.02), hips_r=(-6, 20, 0), chest=(18, 40, 6), head=(0, 26, 0), R=(0.52, -0.26, 0.46), L=(0.62, -0.72, -0.22), LE=30, RF=(0.10, 0.02, 16, 24, 0.10), LF=(0.07, 0.26, 6, 0, 0.10))),
    (1.03, dict(hips=(0, -0.43, 0.02), hips_r=(-14, 20, 0), chest=(14, 40, 6), head=(0, 12, 0), R=(0.42, -0.50, 0.44), L=(0.40, -0.76, 0.20), RF=(0.10, -0.24, 30, 40, 0), LF=(0.06, 0.29, 4, 0, 0))),
    (1.14, dict(hips=(0, -0.32, 0.03), chest=(4, 30, 2), L=(0.26, -0.50, 0.46))),
    (1.24, dict(RF=READY["RF"], LF=READY["LF"])),
    (LYING, READY),
]
# On its face: the hands go ahead to break the fall, the heels fly up behind; it pushes itself off the ground, one knee under it.
DOWN_FRONT = [
    (0.00, READY),
    (0.06, dict(chest=(-2, -22, 0), hips=(0, -0.04, 0.12), hips_r=(-8, -10, 0), head=(0, -30, 0), R=(0.46, 0.10, -0.30), L=(0.46, 0.10, -0.30), RF=(0.10, -0.36, 24, 50, 0.06), LF=(0.08, 0.10, 6, 30, 0.04))),
    (0.17, dict(chest=(0, -8, 0), hips=(0, -0.03, 0), hips_r=(0, 0, 0), head=(0, -36, 0), R=(0.40, 0.44, 0.66), L=(0.36, 0.50, 0.68), RF=(0.12, -0.34, 10, 60, 0.18), LF=(0.12, -0.20, 6, 60, 0.10))),
    (0.28, dict(chest=(0, -4, 0), head=(0, -30, 0), R=(0.56, 0.36, 0.34), RE=70, L=(0.54, 0.40, 0.34), LE=70, RF=(0.14, -0.56, 10, 60, 0.30), LF=(0.13, -0.44, 6, 60, 0.24))),
    (0.35, dict(chest=(0, -16, 0), hips_r=(0, -6, 0), head=(6, -18, 0), R=(0.72, 0.34, 0.16), L=(0.68, 0.40, 0.16), RF=(0.15, -0.30, 14, 62, 0.10))),
    (0.44, dict(chest=(0, 2, 0), hips_r=(0, 0, 0), head=(24, -8, 0), R=(0.80, 0.30, 0.08), L=(0.76, 0.36, 0.08), RF=(0.16, 0.02, 20, 62, 0.02), LF=(0.15, -0.06, 14, 62, 0.02))),
    (0.60, dict(head=(20, -14, 0), L=(0.52, 0.10, 0.16), LE=80, LF=(0.20, 0.04, 26, 56, 0.16))),
    (0.76, dict(chest=(0, -14, 0), head=(6, -34, 0), R=(0.48, 0.04, 0.42), RE=70, L=(0.40, 0.04, 0.44), LF=(0.16, 0.20, 20, 40, 0.36), RF=(0.12, 0.0, 16, 56, 0.10))),
    (0.90, dict(hips=(0, -0.36, 0.06), hips_r=(-4, 6, 0), chest=(8, 24, 4), head=(0, -10, 0), R=(0.42, -0.36, 0.60), RE=40, L=(0.34, -0.30, 0.80), LE=40, LF=(0.08, 0.28, 10, 10, 0.12), RF=(0.10, -0.14, 20, 50, 0.08))),
    (1.03, dict(hips=(0, -0.43, 0.06), hips_r=(-12, 20, 0), chest=(12, 42, 4), head=(0, 10, 0), R=(0.40, -0.52, 0.48), L=(0.30, -0.66, 0.50), RF=(0.10, -0.30, 30, 46, 0), LF=(0.06, 0.29, 4, 0, 0))),
    (1.14, dict(hips=(0, -0.32, 0.03), chest=(2, 30, 2), L=(0.22, -0.48, 0.50))),
    (1.24, dict(RF=READY["RF"], LF=READY["LF"])),
    (LYING, READY),
]
# Onto its left side: the legs are knocked away to the right, the left arm goes under the head.
DOWN_SIDE = [
    (0.00, READY),
    (0.06, dict(chest=(10, 6, 22), hips=(-0.10, -0.03, 0), hips_r=(-4, 2, 6), head=(0, 6, -26), R=(0.70, 0.10, 0.44), L=(0.10, -0.10, 0.66), RF=(0.22, -0.20, 26, 20, 0.10), LF=(-0.04, 0.24, 6, 0, 0.05))),
    (0.17, dict(chest=(6, 8, 6), hips=(0, -0.04, 0), hips_r=(0, 4, 0), head=(0, 8, -34), R=(0.76, 0.36, 0.40), L=(0.44, 0.44, 0.52), RF=(0.44, 0.04, 16, 10, 0.16), LF=(-0.22, 0.20, 6, 0, 0.12))),
    (0.28, dict(chest=(2, 10, -4), head=(0, 10, -30), R=(0.60, 0.20, 0.60), L=(0.34, 0.70, 0.34), RF=(0.46, 0.14, 14, 0, 0.18), LF=(-0.18, 0.16, 8, 10, 0.12))),
    (0.35, dict(chest=(0, 8, 12), head=(0, 8, -8), R=(0.42, 0.0, 0.66), RF=(0.26, 0.20, 12, 20, 0.12))),
    (0.44, dict(chest=(4, 12, 0), head=(0, 10, -18), R=(0.36, -0.20, 0.62), L=(0.30, 0.76, 0.28), RF=(0.06, 0.26, 12, 30, 0.16), LF=(0.02, 0.02, 10, 30, 0.02))),
    (0.62, dict(chest=(10, 18, -4), head=(0, 16, -24), R=(0.40, -0.26, 0.58), L=(0.34, 0.36, 0.52), RF=(0.06, 0.30, 12, 30, 0.24), LF=(0.03, 0.12, 10, 36, 0.12))),
    (0.76, dict(chest=(18, 24, -14), hips_r=(0, 8, 0), head=(0, 22, -26), R=(0.44, -0.24, 0.56), L=(0.52, -0.16, 0.42), RF=(0.08, 0.28, 14, 30, 0.34), LF=(0.05, 0.24, 8, 24, 0.30))),
    (0.90, dict(hips=(-0.02, -0.40, -0.02), hips_r=(-6, 18, 4), chest=(20, 38, 6), head=(0, 22, -8), R=(0.48, -0.30, 0.48), L=(0.56, -0.70, 0.10), LE=34, RF=(0.12, -0.02, 20, 30, 0.12), LF=(0.06, 0.28, 6, 0, 0.08))),
    (1.03, dict(hips=(-0.01, -0.43, 0.02), hips_r=(-14, 20, 0), chest=(14, 40, 6), head=(0, 12, 0), R=(0.42, -0.50, 0.44), L=(0.40, -0.76, 0.24), RF=(0.10, -0.28, 30, 42, 0), LF=(0.06, 0.29, 4, 0, 0))),
    (1.14, dict(hips=(0, -0.32, 0.03), chest=(4, 30, 2), L=(0.26, -0.50, 0.46))),
    (1.24, dict(RF=READY["RF"], LF=READY["LF"])),
    (LYING, READY),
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

CLIPS = [Clip("React_" + name, (keys[-1][0],), keys) for name, keys in dict(
    DownBack=DOWN_BACK, DownFront=DOWN_FRONT, DownSide=DOWN_SIDE, Back=BACK, Front=FRONT, Side=SIDE, Parried=PARRIED, ArmLost=ARM, LegLost=LEG, WeaponLost=DISARMED, Draw=DRAW,
    Refused=REFUSED).items()]
