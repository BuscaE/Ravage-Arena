"""The line of the Katana's blade, for the plain weapon and for its looks: whoever is attacked has to see the same curve."""
from weaponkit import axes, v

START, BODY, TIP = 0.62, 2.7, 0.52  # blade begins at z = -START; BODY studs of segments, then the point
OFFSET, BEND = 0.07, 0.40  # the centre line starts OFFSET towards the edge and the tip falls back by BEND


def centre(s):
    return v(OFFSET - BEND * (s / (BODY + TIP)) ** 2, 0, -START - s)


def segment(s0, s1):
    """Middle, rotation and length of the chord of the curve from s0 to s1, and where the edge is."""
    a, b = centre(s0), centre(s1)
    back = (a - b).normalized()
    right = v(0, 1, 0).cross(back)
    return (a + b) / 2, axes(right=right, up=(0, 1, 0)), (a - b).length, right
