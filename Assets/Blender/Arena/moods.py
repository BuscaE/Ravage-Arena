"""The light of the four arenas for the software renderer (Framework/charkit/soft.py), as near as it gets to ArenaLight."""
from mathutils import Matrix, Vector

from charkit import soft

SWAP = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))  # Blender <-> Roblox
# Direction to the sun (from ClockTime and GeographicLatitude), its colour, the shade, the haze (colour, share per stud, studs from
# which on), the sky (horizon, overhead).
MOODS = {
    "Colosseum": ((-0.51, 0.70, -0.40), (1.0, 0.93, 0.84), (146, 148, 168), ((206, 184, 160), 0.003, 60), ((214, 192, 168), (120, 138, 164))),
    "Underground": ((-0.13, 0.99, 0.10), (0.42, 0.44, 0.45), (105, 112, 124), ((62, 70, 74), 0.006, 50), ((24, 28, 32), (14, 16, 18))),
    "Nexus": ((-0.13, 0.98, 0.16), (0.70, 0.70, 0.67), (118, 119, 124), ((40, 41, 44), 0.004, 70), ((24, 25, 28), (12, 12, 14))),
    "Wasteland": ((-0.76, 0.59, -0.26), (1.0, 0.92, 0.80), (146, 142, 156), ((198, 166, 138), 0.005, 45), ((206, 174, 144), (134, 118, 116))),
}


def linear(rgb, by=1.0):
    return tuple((c / 255) ** 2.2 * by for c in rgb)


def set(arena, rooms=(), lamps=(), hazy=True, fine=False):
    """fine: for a few figures instead of a whole arena."""
    sun, warm, shade, haze, sky = MOODS[arena]
    soft.SCENE.update(rooms=rooms, lamps=lamps, fine=fine, sun=tuple(SWAP @ Vector(sun)), warm=warm, shade=linear(shade),
                      haze=(linear(haze[0]), haze[1] if hazy else 0, haze[2]), sky=tuple(map(linear, sky)))
