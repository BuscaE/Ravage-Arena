"""The last moment on one's feet: the knees give, the body folds along the blow. Nothing eases out at the end: physics
takes over from the motion the body has there. The keys after the end only keep that motion going."""
from . import Clip, merged
from .stances import READY

T = 0.6
LIMP = dict(R=(0.16, -0.94, 0.08), RE=30, RT=0, L=(0.18, -0.92, 0.06), LE=30, LT=0)

BACK = [
    (0.00, merged(READY, dict(head=(0, 4, 0)))),
    (0.08, dict(chest=(2, -14, 2), hips=(0, -0.10, -0.05), hips_r=(-12, -4, 0), head=(0, 14, 0), R=(0.26, -0.50, 0.56), L=(0.26, -0.46, 0.60))),
    (0.20, dict(chest=(6, -10, 4), hips=(0.0, -0.24, -0.12), hips_r=(-10, -10, 2), head=(4, -18, 4), RF=(0.10, -0.30, 34, 20), LF=(0.08, 0.22, 10, 0))),
    (0.36, dict(chest=(8, -6, 6), hips=(0.01, -0.44, -0.22), hips_r=(-8, -20, 4), head=(8, -26, 8), R=(0.40, -0.56, 0.36), L=(0.44, -0.50, 0.40), RF=(0.12, -0.28, 36, 36))),
    (0.60, dict(chest=(12, -16, 8), hips=(0.02, -0.66, -0.44), hips_r=(-6, -44, 6), head=(12, -52, 12), R=(0.56, -0.40, 0.30), L=(0.62, -0.30, 0.34), LF=(0.12, 0.20, 16, -14))),
    (0.72, dict(chest=(14, -20, 9), hips=(0.02, -0.74, -0.58), hips_r=(-5, -60, 7), head=(14, -72, 14))),
]
FRONT = [
    (0.00, merged(READY, dict(head=(0, -2, 0)))),
    (0.08, dict(chest=(-2, 22, 0), hips=(0, -0.10, 0.04), hips_r=(-10, 8, 0), head=(0, -8, 0), R=(0.30, -0.70, 0.0), L=(0.30, -0.68, 0.04))),
    (0.22, dict(chest=(-4, 30, 3), hips=(0.0, -0.27, 0.08), hips_r=(-6, 6, 0), head=(2, 30, 4), RF=(0.08, -0.25, 24, 44), LF=(0.06, 0.18, 8, 20), **LIMP)),
    (0.38, dict(chest=(-6, 38, 5), hips=(0.0, -0.50, 0.12), hips_r=(-4, 4, 2), head=(4, 52, 8), RF=(0.08, -0.26, 20, 66), LF=(0.08, 0.02, 10, 50))),
    (0.60, dict(chest=(-8, 50, 6), hips=(0.01, -0.62, 0.26), hips_r=(-2, 26, 4), head=(6, 84, 10), R=(0.20, -0.80, 0.42), L=(0.24, -0.78, 0.40), LF=(0.08, -0.10, 10, 62))),
    (0.72, dict(chest=(-9, 54, 6), hips=(0.01, -0.67, 0.38), hips_r=(-1, 44, 5), head=(7, 102, 11))),
]
SIDE = [
    (0.00, merged(READY, dict(head=(0, 2, 2)))),
    (0.08, dict(chest=(8, 6, -14), hips=(-0.05, -0.10, 0), hips_r=(-8, 4, -4), head=(-2, 4, 8), R=(0.40, -0.60, 0.30), L=(0.16, -0.66, 0.36))),
    (0.20, dict(chest=(10, 12, -18), hips=(-0.12, -0.25, 0), hips_r=(-4, 4, -10), head=(4, 16, -18), RF=(0.10, -0.22, 30, 30), LF=(0.08, 0.20, 12, 0), **LIMP)),
    (0.38, dict(chest=(14, 14, -24), hips=(-0.24, -0.46, 0.0), hips_r=(0, 4, -24), head=(10, 20, -48), RF=(0.12, -0.18, 24, 52), LF=(0.10, 0.16, 16, 20))),
    (0.60, dict(chest=(18, 12, -30), hips=(-0.44, -0.64, 0.02), hips_r=(4, 4, -52), head=(16, 20, -92), R=(0.34, -0.70, 0.40), L=(0.52, -0.70, 0.20))),
    (0.72, dict(chest=(20, 11, -32), hips=(-0.56, -0.70, 0.02), hips_r=(6, 4, -70), head=(18, 18, -114))),
]

CLIPS = [Clip("Death_Back", (T,), BACK), Clip("Death_Front", (T,), FRONT), Clip("Death_Side", (T,), SIDE)]
