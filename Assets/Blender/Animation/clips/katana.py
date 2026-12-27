"""Katana: quick, low, exact. Two hands lead the cut, the feet slide, every blow stops dead and is held."""
from . import Clip, merged
from .move import RUN, RUN_KEYS, WALK, WALK_KEYS, carried
from .stances import KATANA as IDLE
from .stances import breathing

# Falling cut from the right shoulder to the left hip: up and away, then the body drops through the cut.
KESA = [
    (0.00, IDLE),
    (0.07, dict(hips=(0.03, -0.24, -0.07), hips_r=(-18, 4, 3), LF=(0.07, -0.35, 18, 8))),
    (0.09, dict(chest=(-30, 2, 7), head=(-3, 4, 0))),
    (0.10, dict(R=(-0.30, 0.50, 0.32), RE=40, RB=(-150, 34, "R"), arc=0, RF=(0.04, 0.30, 2, 0, 0.03))),
    (0.15, dict(RF=(0.04, 0.42, 0, -12, 0.035), arc=0.8, hips_r=(-15, 5, 2))),
    (0.195, dict(RF=(0.04, 0.50, 0, 0, 0), hips=(0.0, -0.22, 0.08), hips_r=(-4, 6, 0), arc=1)),
    (0.20, dict(chest=(-18, 7, 3), R=(-0.36, 0.24, 0.74), RE=24)),
    (0.26, dict(hips=(-0.01, -0.27, 0.16), hips_r=(15, 10, -3), chest=(5, 15, -4), R=(-0.62, -0.10, 0.74), RE=22)),
    (0.32, dict(hips=(-0.03, -0.305, 0.20), hips_r=(27, 13, -5), chest=(20, 22, -8), R=(-0.80, -0.34, 0.40), RE=30, LF=(0.06, -0.26, 12, 42), head=(4, 6, 0))),
    # stopped dead, and held
    (0.365, dict(chest=(24, 25, -9), R=(-0.80, -0.38, 0.34), RE=32, RB=(104, -34, "D"))),
    (0.44, dict(hips=(-0.03, -0.30, 0.20), hips_r=(27, 13, -5), chest=(23, 24, -9))),
    (0.34, dict(arc=1)),
    (0.42, dict(arc=0)),
    (0.37, dict(LF=(0.06, -0.27, 12, 42))),
    (0.42, dict(LF=(0.07, -0.31, 14, 30, 0.04))),
    (0.475, dict(LF=IDLE["LF"], RF=(0.04, 0.50, 0, 0, 0))),
    (0.52, dict(RF=(0.04, 0.38, 1, 0, 0.03))),
    (0.465, dict(R=(-0.76, -0.36, 0.44), RE=26, RB=(70, -14))),
    (0.52, dict(hips=(0.0, -0.20, 0.06), hips_r=(12, 8, 0), chest=(2, 12, -1), R=(-0.56, -0.16, 0.60), RE=30, RB=(12, 30), head=(0, 4, 0))),
    (0.56, dict(R=(-0.34, 0.02, 0.56), RE=44, RB=(-2, 66))),
    (0.57, dict(RF=IDLE["RF"])),
    (0.60, IDLE),
]

# Rising back along the same line, the left foot coming through: from the bottom of a crouch until the back arches.
RISE = [
    (0.00, IDLE),
    (0.07, dict(hips=(-0.03, -0.31, 0.0), hips_r=(26, 13, -5))),
    (0.09, dict(chest=(24, 22, -7), head=(4, 4, 0))),
    (0.04, dict(R=(-0.44, 0.02, 0.62), RE=40, RB=(20, 48))),
    (0.10, dict(R=(-0.80, -0.38, 0.38), RE=32, RB=(122, -34, "D"), arc=0, LF=(0.07, -0.31, 12, 34, 0))),
    (0.15, dict(LF=(0.05, 0.06, 6, 0, 0.045), arc=0.8)),
    (0.195, dict(LF=(0.06, 0.36, 4, 0, 0), hips=(0.0, -0.27, 0.09), hips_r=(13, 9, -1), arc=1)),
    (0.20, dict(chest=(17, 13, -1), R=(-0.80, -0.28, 0.46), RE=30)),
    (0.26, dict(hips=(0.01, -0.15, 0.16), hips_r=(-14, 3, 3), chest=(-6, 1, 4), R=(-0.62, 0.04, 0.76), RE=26, head=(0, 1, 0))),
    (0.32, dict(hips=(0.03, -0.045, 0.20), hips_r=(-30, -5, 5), chest=(-28, -11, 7), R=(-0.40, 0.40, 0.66), RE=34, RF=(0.05, 0.20, 8, 36), head=(-4, -1, 0))),
    (0.365, dict(chest=(-33, -13, 8), R=(-0.34, 0.46, 0.58), RE=36, RB=(-112, 40, "B"))),
    (0.44, dict(hips=(0.03, -0.055, 0.19), hips_r=(-30, -4, 5), chest=(-32, -12, 7))),
    (0.34, dict(arc=1)),
    (0.42, dict(arc=0)),
    (0.38, dict(RF=(0.05, 0.20, 8, 34))),
    (0.43, dict(RF=(0.05, 0.24, 4, 12, 0.045))),
    (0.485, dict(RF=IDLE["RF"], LF=(0.06, 0.36, 4, 0, 0))),
    (0.535, dict(LF=(0.07, 0.0, 10, 12, 0.05))),
    (0.53, dict(hips=(0.01, -0.15, 0.06), hips_r=(-8, 4, 0), chest=(-12, 7, 1), R=(-0.26, 0.26, 0.52), RE=44, RB=(-136, 60, "R"), head=(0, 3, 0))),
    (0.585, dict(LF=IDLE["LF"])),
    (0.62, IDLE),
]

# The finish: one hand, one long low lunge, the other hand drawn to the hip, and a stillness after it.
CROSSCUT = [
    (0.00, IDLE),
    (0.07, dict(hips=(0.04, -0.27, -0.06), hips_r=(-28, 8, 3))),
    (0.08, dict(chest=(-38, 11, 6), head=(-4, 5, 0))),
    (0.09, dict(R=(-0.10, 0.04, 0.62), RE=40, RB=(-130, 14, "R"), arc=0, both=1, RF=(0.04, 0.32, 0, 0, 0.03), LF=(0.07, -0.35, 16, 24))),
    (0.14, dict(RF=(0.04, 0.48, 0, -14, 0.035), arc=0.85, both=1)),
    (0.175, dict(RF=(0.04, 0.60, 0, 0, 0), hips=(0.0, -0.31, 0.12), hips_r=(-8, 8, 0), arc=1)),
    (0.18, dict(chest=(-30, 11, 3), R=(0.42, -0.06, 0.76), RE=24, L=(0.10, -0.30, 0.50), both=0.5)),
    # square to the opponent while the blade is on them; the chest goes on after it
    (0.235, dict(hips=(-0.01, -0.33, 0.17), hips_r=(10, 7, -2), chest=(-6, 8, -2), R=(-0.05, -0.10, 0.97), RE=20)),
    (0.23, dict(both=0)),
    (0.25, dict(L=(0.38, -0.60, 0.18), LE=44)),
    (0.30, dict(L=(0.40, -0.74, -0.10), LE=60)),
    (0.29, dict(hips=(-0.02, -0.355, 0.27), hips_r=(27, 11, -5), chest=(18, 14, -6), R=(-0.62, -0.06, 0.72), RE=28, LF=(0.06, -0.14, 6, 52), head=(6, 5, 0))),
    (0.335, dict(chest=(30, 17, -9), R=(-0.72, 0.02, 0.60), RB=(116, 0, "B"), arc=1, L=(0.38, -0.76, -0.14))),
    (0.46, dict(hips=(-0.02, -0.35, 0.28), hips_r=(33, 12, -5), chest=(29, 17, -9), R=(-0.72, 0.01, 0.59), L=(0.38, -0.76, -0.13), arc=1, both=0)),
    (0.44, dict(LF=(0.06, -0.14, 6, 48))),
    (0.495, dict(LF=(0.07, -0.25, 12, 30, 0.045))),
    (0.55, dict(LF=IDLE["LF"], RF=(0.04, 0.60, 0, 0, 0))),
    (0.59, dict(RF=(0.04, 0.44, 1, 0, 0.04))),
    (0.54, dict(arc=0, L=(0.10, -0.62, 0.20))),
    (0.56, dict(hips=(0.0, -0.24, 0.09), hips_r=(16, 9, 0), chest=(8, 14, -1), R=(-0.60, -0.10, 0.62), RE=24, RB=(30, 16), both=0.5, head=(0, 4, 0))),
    (0.61, dict(R=(-0.38, 0.02, 0.58), RE=42, RB=(4, 58))),
    (0.60, dict(both=1)),
    (0.64, dict(RF=IDLE["RF"])),
    (0.67, IDLE),
]

# The dash: the blade goes to the hip as if into its sheath, he sinks behind it and looks up; then he is somewhere else, stretched
# out, the blade open like a wing, and stays there for a moment with his back to what he has done.
FLASH_DASH = [
    (0.00, IDLE),
    (0.06, dict(hips=(0.0, -0.20, 0.0), hips_r=(8, 8, -1), R=(-0.34, 0.0, 0.52), RE=48, RB=(35, 60, "F"), both=1)),
    (0.08, dict(both=0)),
    (0.10, dict(chest=(8, 12, 0), LF=(0.08, -0.34, 22, 30, 0.03))),
    (0.12, dict(R=(-0.58, -0.32, 0.42), RE=46, RB=(98, 16, "F"), L=(-0.02, -0.52, 0.34), LE=52)),
    (0.15, dict(LF=(0.09, -0.48, 28, 34, 0))),
    (0.18, dict(hips=(0.02, -0.36, -0.05), hips_r=(28, 18, -3), chest=(30, 20, -6), head=(6, 0, 0), arc=0)),
    (0.19, dict(R=(-0.64, -0.54, 0.16), RE=50, RB=(156, -8, "L"), L=(0.02, -0.62, 0.26), LE=56)),
    (0.29, dict(hips=(0.02, -0.40, -0.08), hips_r=(31, 20, -3), chest=(33, 22, -6), head=(7, -2, 0), R=(-0.64, -0.56, 0.14), RB=(158, -9, "L"), L=(0.02, -0.62, 0.26), both=0, arc=0)),
    (0.31, dict(RF=(0.05, 0.28, 2, 0, 0))),
    (0.36, dict(hips=(0.01, -0.36, 0.10), hips_r=(8, 24, -1), RF=(0.05, 0.56, -4, -14, 0.06), LF=(0.08, -0.56, 26, 62, 0.02))),
    (0.37, dict(chest=(18, 20, -3), R=(-0.40, -0.22, 0.72), RE=34, RB=(96, -2, "F"))),
    (0.41, dict(hips=(0.0, -0.36, 0.16), hips_r=(-14, 25, 2), chest=(-8, 16, 3), R=(0.12, -0.06, 0.95), RE=22, RB=(20, 0, "R"), head=(0, 0, 0))),
    (0.46, dict(hips=(0.0, -0.37, 0.18), hips_r=(-28, 24, 3), chest=(-24, 12, 6), R=(0.80, -0.04, 0.52), RE=18, RB=(-72, 1, "B"))),
    (0.51, dict(RF=(0.05, 0.60, 0, 0, 0), LF=(0.08, -0.52, 24, 56, 0))),
    (0.53, dict(chest=(-32, 10, 8), R=(0.96, 0.02, -0.06), RE=14, RB=(-124, 4, "B"), L=(0.06, -0.62, 0.22), LE=58, head=(-6, 2, 0), both=0)),
    # the slide ends in the knees, nothing else moves
    (0.58, dict(hips=(0.0, -0.44, 0.20), hips_r=(-32, 24, 4), chest=(-33, 12, 8))),
    (0.74, dict(hips=(0.0, -0.42, 0.19), hips_r=(-31, 22, 4), chest=(-32, 11, 8), R=(0.96, -0.01, -0.07), RB=(-127, 1, "B"), L=(0.06, -0.62, 0.22), RF=(0.05, 0.60, 0, 0, 0), LF=(0.08, -0.52, 24, 50, 0))),
    (0.79, dict(LF=(0.08, -0.42, 22, 32, 0.04))),
    (0.84, dict(LF=IDLE["LF"], hips=(0.0, -0.28, 0.12), hips_r=(-18, 14, 2), chest=(-24, 8, 5), R=(0.72, -0.04, 0.12), RE=34, RB=(-142, 28, "B"), head=(0, 3, 0))),
    (0.88, dict(RF=(0.05, 0.44, 2, 0, 0.035))),
    (0.91, dict(R=(0.16, 0.06, 0.36), RE=50, RB=(-160, 58), L=(-0.20, -0.30, 0.44), LE=38, both=0.4)),
    (0.94, dict(RF=IDLE["RF"], both=1)),
    (0.98, IDLE),
]

GUARD = merged(IDLE, dict(hips=(0.0, -0.22, -0.02), hips_r=(4, 6, 0), chest=(-4, 9, 0), head=(0, 5, 0),
                          RF=(0.06, 0.26, 4), LF=(0.09, -0.36, 20, 14)))

CLIPS = [
    Clip("Katana_Idle", (3.0,), breathing(IDLE, 3.0, 2.6, 0.012, shift=0.022, point=3), loop=True),
    # the feet slide under a trunk that stays level: a fold in the knees, no bounce
    carried("Katana_Walk", WALK, WALK_KEYS, IDLE, [
        (0.05, dict(R=(-0.18, 0.06, 0.46), RE=52, RB=(-172, 69, "F"), L=IDLE["L"], LE=IDLE["LE"], both=1, hips=(0.020, -0.13, 0.02), hips_r=(3, 5, -1), chest=(-20, 7, 3))),
        (0.30, dict(R=(-0.18, 0.09, 0.46), RE=52, RB=(-172, 74, "F"), hips=(0.014, -0.115, 0.02))),
        (0.55, dict(R=(-0.18, 0.06, 0.46), RE=52, RB=(-172, 69, "F"), hips=(-0.020, -0.13, 0.02), hips_r=(-9, 5, 1), chest=(-10, 7, 1))),
        (0.80, dict(R=(-0.18, 0.09, 0.46), RE=52, RB=(-172, 74, "F"), hips=(-0.014, -0.115, 0.02))),
    ]),
    # low and leaning, drawn back beside the hip, the blade trailing level behind, the other hand on the scabbard
    carried("Katana_Run", RUN, RUN_KEYS, IDLE, [
        (0.04, dict(R=(0.20, -0.64, -0.16), RE=30, RB=(-146, 10, "D"), both=0, L=(-0.02, -0.66, 0.26), LE=52)),
        (0.24, dict(R=(0.17, -0.70, 0.00), RE=30, RB=(-140, 18, "D"))),
        (0.54, dict(R=(0.13, -0.64, 0.16), RE=30, RB=(-130, 12, "D"), L=(0.06, -0.70, 0.06), LE=58)),
        (0.74, dict(R=(0.17, -0.70, 0.00), RE=30, RB=(-140, 18, "D"))),
    ], hips=(0, -0.035, 0.02), hips_r=(0, 4, 0), chest=(0, 7, 0), head=(0, 3, 0)),
    Clip("Katana_Guard", (2.4,), breathing(GUARD, 2.4, 1.4, 0.008), loop=True),
    Clip("Katana_Kesa", (0.20, 0.32, 0.60), KESA, lunge=1.2, right=(0.09, 0.19), left=(0.37, 0.475)),
    Clip("Katana_Rise", (0.20, 0.32, 0.62), RISE, lunge=1.1, left=(0.10, 0.19), right=(0.38, 0.485)),
    Clip("Katana_FlashDash", (0.34, 0.52, 0.98), FLASH_DASH),
    Clip("Katana_Crosscut", (0.18, 0.29, 0.67), CROSSCUT, lunge=1.5, right=(0.08, 0.17), left=(0.44, 0.55)),
]
