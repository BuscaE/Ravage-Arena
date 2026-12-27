"""The kick, with a leg to stand on and without. Written for the right leg."""
from . import Clip
from .stances import BALANCE, BALANCE_UNARMED, READY

KICK = [
    (0.00, READY),
    (0.10, dict(hips=(-0.07, -0.12, 0.03), hips_r=(-14, 6, -3), chest=(-6, 12, 0), RF=(0.06, -0.24, 20, 34, 0))),
    # knee up, sole towards the opponent
    (0.20, dict(RF=(0.0, 0.20, 0, -30, 0.40), hips=(-0.09, -0.06, 0.06), hips_r=(4, -4, -4))),
    (0.22, dict(chest=(4, 0, 2), head=(0, 2, 0), R=(0.10, -0.42, 0.42), L=(0.10, -0.24, 0.52), LF=(0.03, 0.22, 16))),
    (0.30, dict(RF=(-0.02, 0.34, 0, -55, 0.50), arc=1, hips=(-0.09, -0.07, 0.10), hips_r=(16, -10, -5), chest=(6, -8, 3))),
    (0.36, dict(RF=(-0.04, 1.02, 0, -72, 0.74), hips=(-0.08, -0.05, 0.20), hips_r=(30, -22, -6))),
    (0.38, dict(chest=(4, -18, 5), R=(0.50, -0.55, -0.10), L=(0.36, -0.30, 0.34), LF=(0.03, 0.22, 26, 10), head=(0, 6, 0))),
    (0.42, dict(RF=(-0.04, 1.12, 0, -74, 0.86), hips=(-0.08, -0.05, 0.23), hips_r=(32, -25, -6), arc=1)),
    # snap back, then the foot comes down heavy in front
    (0.52, dict(RF=(0.0, 0.46, 0, -40, 0.44), arc=0, hips=(-0.07, -0.08, 0.14), hips_r=(16, -6, -4), chest=(2, 0, 2))),
    (0.62, dict(RF=(0.07, 0.0, 14, 0, 0), hips=(-0.03, -0.14, 0.05), hips_r=(-4, 6, 0), chest=(-4, 13, 0), LF=(0.04, 0.22, 20, 10))),
    (0.68, dict(LF=(0.05, 0.23, 10, 0, 0.04), RF=(0.07, 0.0, 16, 0, 0), hips=(0.0, -0.12, 0.01))),
    (0.735, dict(LF=READY["LF"], RF=(0.07, 0.0, 16, 0, 0))),
    (0.77, dict(RF=(0.08, -0.14, 26, 0, 0.03))),
    (0.81, dict(RF=READY["RF"])),
    (0.82, READY),
]

LEAP = [
    (0.00, BALANCE),
    (0.12, dict(hips=(0.08, -0.24, 0.0), hips_r=(0, 12, 2), chest=(0, 20, -4), R=(0.40, -0.80, -0.30), L=(0.50, -0.76, -0.30), RF=(-0.045, 0, 6, 0, 0))),
    (0.20, dict(hips=(0.05, 0.03, 0.02), hips_r=(0, 0, 0), chest=(0, 6, 0), RF=(-0.045, 0, 6, 48, 0.0), R=(0.50, -0.10, 0.40), L=(0.60, 0.10, 0.36))),
    (0.30, dict(hips=(0.03, 0.22, 0.05), hips_r=(6, -14, 0), chest=(4, -4, 0), RF=(0.0, 0.34, 0, -45, 0.62), arc=1)),
    (0.36, dict(hips=(0.02, 0.27, 0.10), hips_r=(12, -26, 0), chest=(4, -8, 0), RF=(0.0, 0.98, 0, -72, 0.96))),
    (0.42, dict(hips=(0.02, 0.25, 0.11), hips_r=(12, -26, 0), RF=(0.0, 1.08, 0, -74, 1.04), arc=1, R=(0.66, -0.20, 0.10), L=(0.72, -0.05, 0.10))),
    (0.53, dict(hips=(0.05, 0.06, 0.06), hips_r=(4, -4, 0), chest=(0, 6, 0), RF=(-0.03, 0.22, 4, -10, 0.16), arc=0)),
    (0.59, dict(hips=(0.09, -0.12, 0.02), RF=(-0.045, 0.02, 6, 0, 0))),
    (0.65, dict(hips=(0.10, -0.24, 0.0), hips_r=(0, 12, 3), chest=(0, 20, -6), R=(0.60, -0.55, 0.20), L=(0.72, -0.40, 0.20))),
    (0.82, BALANCE),
]

# What is left to somebody without arms. The foot goes the way of the ordinary kick, the body does not: the knee comes up to
# the chest while the trunk leans away and waits there, then everything goes after the foot and lands on it.
DRIVE = [
    (0.00, READY),
    (0.12, dict(hips=(-0.07, -0.19, 0.03), hips_r=(-20, 12, -3), chest=(-10, 20, 0), head=(0, -4, 0), RF=(0.06, -0.26, 20, 40, 0))),
    (0.24, dict(RF=(0.02, 0.06, 0, -6, 0.44), hips=(-0.10, -0.09, 0.01), hips_r=(-2, -10, -5), LF=(0.03, 0.22, 14))),
    (0.27, dict(chest=(0, -10, 2), head=(0, 12, 0))),
    (0.35, dict(RF=(0.0, 0.16, 0, -34, 0.70), hips=(-0.11, -0.07, -0.05), hips_r=(8, -24, -6), chest=(4, -16, 3), head=(0, 20, 0))),
    (0.39, dict(RF=(-0.01, 0.20, 0, -44, 0.66), hips=(-0.11, -0.08, -0.04), hips_r=(10, -25, -6), chest=(6, -16, 3))),
    (0.42, dict(RF=(-0.02, 0.34, 0, -55, 0.50), arc=1, hips=(-0.10, -0.08, 0.05), hips_r=(16, -20, -5))),
    (0.48, dict(RF=(-0.04, 1.02, 0, -72, 0.74), hips=(-0.08, -0.03, 0.25), hips_r=(32, -21, -6), chest=(6, 2, 4), LF=(0.03, 0.22, 28, 14))),
    (0.54, dict(RF=(-0.04, 1.12, 0, -74, 0.86), hips=(-0.08, -0.04, 0.31), hips_r=(36, -20, -6), chest=(4, 14, 5), head=(0, 10, 0), arc=1)),
    # the weight is past the foot it stood on: it falls onto the other
    (0.62, dict(RF=(0.0, 0.62, 0, -30, 0.34), arc=0, hips=(-0.05, -0.08, 0.28), hips_r=(16, 0, -3), chest=(0, 22, 2))),
    (0.70, dict(RF=(0.07, 0.24, 12, 0, 0), hips=(0.0, -0.21, 0.20), hips_r=(-4, 14, 0), chest=(-6, 26, 0), head=(0, -4, 0), LF=(0.04, 0.20, 22, 24))),
    (0.77, dict(hips=(0.02, -0.20, 0.13), hips_r=(-8, 13, 0), LF=(0.05, 0.22, 14, 6, 0.05), RF=(0.07, 0.20, 14, 0, 0))),
    (0.83, dict(LF=READY["LF"], hips=(0.0, -0.15, 0.06), chest=(-8, 18, 0), RF=(0.07, 0.18, 18, 4, 0))),
    (0.89, dict(RF=(0.08, -0.06, 28, 6, 0.05))),
    (0.94, dict(RF=READY["RF"])),
    (0.96, READY),
]

# On its only leg it goes down further and jumps with it, the knee at the chest at the top.
DRIVE_LEAP = [
    (0.00, BALANCE_UNARMED),
    (0.18, dict(hips=(0.08, -0.33, 0.0), hips_r=(0, 18, 2), chest=(0, 28, -4), head=(0, -10, 0), RF=(-0.045, 0, 6, 0, 0))),
    (0.28, dict(hips=(0.05, 0.03, -0.02), hips_r=(0, -6, 0), chest=(0, 0, 0), head=(0, 6, 0), RF=(-0.045, 0, 6, 48, 0.0))),
    (0.36, dict(hips=(0.03, 0.22, -0.02), hips_r=(4, -26, 0), chest=(4, -14, 0), head=(0, 18, 0), RF=(0.0, 0.20, 0, -40, 0.80))),
    (0.42, dict(hips=(0.03, 0.26, 0.04), hips_r=(8, -24, 0), RF=(0.0, 0.34, 0, -45, 0.66), arc=1)),
    (0.48, dict(hips=(0.02, 0.27, 0.12), hips_r=(12, -28, 0), chest=(4, 0, 0), RF=(0.0, 0.98, 0, -72, 0.96))),
    (0.54, dict(hips=(0.02, 0.23, 0.15), hips_r=(12, -26, 0), chest=(4, 10, 0), RF=(0.0, 1.08, 0, -74, 1.04), arc=1)),
    (0.64, dict(hips=(0.05, 0.04, 0.10), hips_r=(4, -2, 0), chest=(0, 16, 0), RF=(-0.03, 0.22, 4, -10, 0.14), arc=0)),
    (0.69, dict(hips=(0.09, -0.16, 0.05), RF=(-0.045, 0.02, 6, 0, 0))),
    (0.76, dict(hips=(0.10, -0.32, 0.02), hips_r=(0, 16, 3), chest=(0, 28, -6), head=(0, -8, 0))),
    (0.96, BALANCE_UNARMED),
]

CLIPS = [Clip("Kick_Drive", (0.42, 0.54, 0.96), DRIVE, lunge=1.2, right=(0.12, 0.42), left=(0.71, 0.83)),
         Clip("Kick_DriveLeap", (0.42, 0.54, 0.96), DRIVE_LEAP),
         Clip("Kick_Kick", (0.30, 0.42, 0.82), KICK, lunge=0.9, right=(0.10, 0.30), left=(0.62, 0.735)), Clip("Kick_Leap", (0.30, 0.42, 0.82), LEAP)]
