"""Life on one leg; written for the right one. Hop_Cycle: landing, bending and pushing off, flight."""
from . import Clip
from .stances import BALANCE, BALANCE_UNARMED, breathing

LANDED = dict(hips=(0.11, -0.10, -0.02), hips_r=(0, 6, 3), chest=(0, 10, -6), head=(0, 2, 0), RF=(-0.045, 0, 6, -4, 0),
              LF=(0.02, 0.22, 6, 0, 0.46), R=(0.60, -0.45, 0.10), RE=44, L=(0.74, -0.28, 0.12), LE=50)
SUNK = dict(hips=(0.11, -0.19, -0.01), hips_r=(0, 11, 5), chest=(0, 19, -9), head=(0, -1, 0), RF=(-0.045, 0, 6, 0, 0),
            LF=(0.02, 0.08, 6, 0, 0.36), R=(0.56, -0.66, -0.06), RE=42, L=(0.66, -0.58, -0.06), LE=46)
LOADED = dict(hips=(0.11, -0.25, 0.0), hips_r=(0, 15, 4), chest=(0, 22, -8), head=(0, 0, 0), RF=(-0.045, 0, 6, 0, 0),
              LF=(0.02, -0.02, 6, 0, 0.40), R=(0.42, -0.80, -0.32), RE=40, L=(0.50, -0.78, -0.34), LE=42)
OFF = dict(hips=(0.10, 0.02, 0.05), hips_r=(0, 4, 1), chest=(0, 6, -3), head=(0, 3, 0), RF=(-0.045, 0, 6, 52, 0),
           LF=(0.02, 0.36, 6, 0, 0.66), R=(0.42, -0.10, 0.68), RE=36, L=(0.44, 0.16, 0.74), LE=36)
TOP = dict(hips=(0.10, -0.02, 0.02), hips_r=(0, 7, 2), chest=(0, 12, -4), head=(0, 4, 0), RF=(-0.045, 0, 6, 24, 0.14),
           LF=(0.02, 0.34, 6, 0, 0.70), R=(0.74, 0.22, 0.30), RE=44, L=(0.80, 0.42, 0.26), LE=48)

CLIPS = [
    Clip("Hop_Unarmed", (2.0,), breathing(BALANCE_UNARMED, 2.0, 3.5, 0.016), loop=True),
    Clip("Hop_Idle", (2.2,), breathing(BALANCE, 2.2, 2.5, 0.012) + [
        (0.5, dict(R=(0.50, -0.58, 0.14), RE=40)), (1.6, dict(L=(0.62, -0.36, 0.10), LE=46))], loop=True),
    Clip("Hop_Cycle", (0.10, 0.24, 0.56), [
        (0.0, LANDED), (0.10, SUNK), (0.165, LOADED), (0.225, dict(RF=(-0.045, 0, 6, 38, 0))), (0.24, OFF), (0.39, TOP),
        (0.56, LANDED)], loop=True),
]
