"""Katana: quick, low, exact. Two hands lead the cut, the feet slide, every blow stops dead and is held."""
from . import Clip, merged
from .move import RUN, RUN_KEYS, WALK, WALK_KEYS, carried
from .stances import KATANA as IDLE
from .stances import breathing

# Falling cut from the right shoulder to the left hip.
KESA = [
    (0.00, IDLE),
    (0.08, dict(hips=(0.02, -0.12, -0.05), hips_r=(-16, 2, 2), LF=(0.05, -0.28, 16, 6))),
    (0.09, dict(chest=(-24, 0, 4), head=(0, 2, 0))),
    (0.10, dict(R=(-0.34, 0.34, 0.52), RE=30, RB=(-140, 52, "R"), arc=0, RF=(0.03, 0.24, 2, 0, 0.015))),
    (0.16, dict(RF=(0.03, 0.34, 0, -6, 0.02), arc=0.8)),
    (0.195, dict(RF=(0.03, 0.40, 0, 0, 0), hips=(0.0, -0.17, 0.10), hips_r=(-4, 5, 0), arc=1)),
    (0.20, dict(chest=(-16, 6, 2), R=(-0.36, 0.24, 0.74), RE=24)),
    (0.26, dict(hips=(-0.01, -0.21, 0.18), hips_r=(16, 9, -3), chest=(6, 14, -3), R=(-0.62, -0.10, 0.74), RE=22)),
    (0.32, dict(hips=(-0.02, -0.225, 0.20), hips_r=(24, 10, -4), chest=(20, 18, -5), R=(-0.80, -0.36, 0.38), RE=30, LF=(0.05, -0.22, 14, 34), head=(2, 3, 0))),
    # stopped dead, and held
    (0.37, dict(chest=(22, 18, -5), R=(-0.80, -0.40, 0.32), RE=32, RB=(104, -34, "D"))),
    (0.43, dict(hips=(-0.02, -0.22, 0.19), hips_r=(24, 10, -4), chest=(21, 17, -5))),
    (0.34, dict(arc=1)),
    (0.42, dict(arc=0)),
    (0.37, dict(LF=(0.05, -0.23, 14, 34))),
    (0.42, dict(LF=(0.05, -0.26, 14, 26, 0.03))),
    (0.475, dict(LF=IDLE["LF"], RF=(0.03, 0.40, 0, 0, 0))),
    (0.52, dict(RF=(0.03, 0.30, 1, 0, 0.02))),
    (0.52, dict(hips=(0.0, -0.14, 0.06), hips_r=(12, 6, 0), chest=(4, 10, 0), R=(-0.66, -0.38, 0.52), RE=18, RB=(26, 10))),
    (0.57, dict(RF=IDLE["RF"])),
    (0.60, IDLE),
]

# Rising back along the same line, the left foot coming through.
RISE = [
    (0.00, IDLE),
    (0.08, dict(hips=(-0.02, -0.21, 0.0), hips_r=(24, 9, -4))),
    (0.09, dict(chest=(22, 16, -4), head=(0, 1, 0))),
    (0.10, dict(R=(-0.80, -0.42, 0.34), RE=32, RB=(122, -34, "D"), arc=0, LF=(0.05, -0.26, 10, 28, 0))),
    (0.15, dict(LF=(0.04, 0.06, 6, 0, 0.03), arc=0.8)),
    (0.195, dict(LF=(0.05, 0.30, 4, 0, 0), hips=(0.0, -0.18, 0.10), hips_r=(12, 7, 0), arc=1)),
    (0.20, dict(chest=(16, 10, 0), R=(-0.80, -0.28, 0.46), RE=30)),
    (0.26, dict(hips=(0.01, -0.11, 0.17), hips_r=(-14, 2, 3), chest=(-6, 0, 3), R=(-0.62, 0.04, 0.76), RE=26)),
    (0.32, dict(hips=(0.02, -0.055, 0.19), hips_r=(-28, -3, 4), chest=(-28, -8, 5), R=(-0.40, 0.40, 0.66), RE=34, RF=(0.04, 0.18, 6, 26), head=(-3, 0, 0))),
    (0.37, dict(chest=(-31, -9, 5), R=(-0.34, 0.46, 0.58), RE=36, RB=(-112, 40, "U"))),
    (0.43, dict(hips=(0.02, -0.06, 0.18), hips_r=(-28, -2, 4), chest=(-30, -8, 5))),
    (0.34, dict(arc=1)),
    (0.42, dict(arc=0)),
    (0.38, dict(RF=(0.04, 0.18, 6, 24))),
    (0.43, dict(RF=(0.04, 0.20, 4, 8, 0.04))),
    (0.485, dict(RF=IDLE["RF"], LF=(0.05, 0.30, 4, 0, 0))),
    (0.535, dict(LF=(0.05, 0.0, 10, 10, 0.04))),
    (0.53, dict(hips=(0.01, -0.10, 0.06), hips_r=(-8, 2, 0), chest=(-12, 3, 0), R=(-0.52, 0.0, 0.62), RE=22, RB=(-14, 48))),
    (0.585, dict(LF=IDLE["LF"])),
    (0.62, IDLE),
]

# The finish: one hand, one long low lunge, and a stillness after it.
CROSSCUT = [
    (0.00, IDLE),
    (0.07, dict(hips=(0.03, -0.17, -0.04), hips_r=(-24, 4, 2))),
    (0.08, dict(chest=(-36, 6, 4), head=(-2, 2, 0))),
    (0.09, dict(R=(-0.10, 0.02, 0.62), RE=40, RB=(-130, 14, "R"), arc=0, both=1, RF=(0.03, 0.26, 0, 0, 0.02), LF=(0.05, -0.28, 14, 20))),
    (0.14, dict(RF=(0.03, 0.40, 0, -10, 0.025), arc=0.85, both=1)),
    (0.175, dict(RF=(0.03, 0.50, 0, 0, 0), hips=(0.0, -0.24, 0.135), hips_r=(-6, 7.5, 0), arc=1)),
    (0.18, dict(chest=(-28, 9, 2), R=(0.42, -0.06, 0.76), RE=24, L=(0.10, -0.30, 0.50), both=0.5)),
    # square to the opponent while the blade is on them; the chest goes on after it
    (0.235, dict(hips=(-0.01, -0.27, 0.21), hips_r=(10, 7, -2), chest=(-4, 6.5, -2), R=(-0.05, -0.12, 0.97), RE=20)),
    (0.23, dict(both=0)),
    (0.25, dict(L=(0.56, -0.34, 0.10), LE=34)),
    (0.30, dict(L=(0.74, -0.28, -0.34), LE=40)),
    (0.29, dict(hips=(-0.02, -0.275, 0.265), hips_r=(28, 10.5, -4), chest=(22, 11, -5), R=(-0.62, -0.08, 0.72), RE=28, LF=(0.05, -0.12, 8, 44), head=(5, 2, 0))),
    (0.33, dict(chest=(39, 12, -6), R=(-0.72, -0.02, 0.60), RB=(116, 0, "B"), arc=1, L=(0.76, -0.26, -0.38))),
    (0.45, dict(hips=(-0.02, -0.27, 0.28), hips_r=(36, 11, -4), chest=(38, 12, -6), R=(-0.72, -0.03, 0.59), L=(0.75, -0.28, -0.36), arc=1, both=0)),
    (0.44, dict(LF=(0.05, -0.12, 8, 40))),
    (0.495, dict(LF=(0.05, -0.20, 12, 24, 0.035))),
    (0.55, dict(LF=IDLE["LF"], RF=(0.03, 0.50, 0, 0, 0))),
    (0.59, dict(RF=(0.03, 0.36, 1, 0, 0.03))),
    (0.54, dict(arc=0, L=(0.10, -0.50, 0.24))),
    (0.56, dict(hips=(0.0, -0.15, 0.08), hips_r=(16, 6, 0), chest=(8, 9, 0), R=(-0.62, -0.30, 0.58), RE=16, RB=(30, 16), both=0.5)),
    (0.60, dict(both=1)),
    (0.64, dict(RF=IDLE["RF"])),
    (0.67, IDLE),
]

GUARD = merged(IDLE, dict(hips=(0.0, -0.18, -0.03), hips_r=(4, 3, 0), chest=(-4, 5, 0), head=(0, 4, 0),
                          RF=(0.05, 0.20, 4), LF=(0.07, -0.30, 18, 10)))

CLIPS = [
    Clip("Katana_Idle", (2.8,), breathing(IDLE, 2.8, 1.4, 0.008), loop=True),
    carried("Katana_Walk", WALK, WALK_KEYS, IDLE, [
        (0.05, dict(R=(-0.55, -0.19, 0.76), RE=14, RB=(-7, 30), L=IDLE["L"], LE=IDLE["LE"], both=1, chest=(-4, 7, 0), hips_r=(4, 3, 0))),
        (0.30, dict(R=(-0.56, -0.16, 0.77), RE=14, RB=(-7, 34))),
        (0.55, dict(R=(-0.57, -0.19, 0.77), RE=14, RB=(-7, 30), chest=(3, 7, 0), hips_r=(-4, 3, 0))),
        (0.80, dict(R=(-0.56, -0.16, 0.77), RE=14, RB=(-7, 34))),
    ]),
    # drawn back beside the hip, blade trailing level behind
    carried("Katana_Run", RUN, RUN_KEYS, IDLE, [
        (0.04, dict(R=(0.16, -0.66, -0.12), RE=30, RB=(-140, 6, "D"), both=0)),
        (0.24, dict(R=(0.15, -0.71, 0.00), RE=30, RB=(-138, 12, "D"))),
        (0.54, dict(R=(0.13, -0.67, 0.12), RE=30, RB=(-134, 8, "D"))),
        (0.74, dict(R=(0.15, -0.71, 0.00), RE=30, RB=(-138, 12, "D"))),
    ]),
    Clip("Katana_Guard", (2.4,), breathing(GUARD, 2.4, 1.4, 0.008), loop=True),
    Clip("Katana_Kesa", (0.20, 0.32, 0.60), KESA, lunge=1.2, right=(0.09, 0.19), left=(0.37, 0.475)),
    Clip("Katana_Rise", (0.20, 0.32, 0.62), RISE, lunge=1.1, left=(0.10, 0.19), right=(0.38, 0.485)),
    Clip("Katana_Crosscut", (0.18, 0.29, 0.67), CROSSCUT, lunge=1.5, right=(0.08, 0.17), left=(0.44, 0.55)),
]
