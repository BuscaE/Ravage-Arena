"""Traditional (Katana, Basic): a sword of the old court, black, white and silver. A guard like a leaf of clover, a grip of bare white ray skin that
bends back between two caps of black lacquer, and in the grey steel one pale line that rises and falls along the edge."""
import os
import sys

HERE = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
sys.path[:0] = [os.path.normpath(os.path.join(HERE, "..", "..")), os.path.normpath(os.path.join(HERE, "..", "..", ".."))]
from curve import BODY, OFFSET, TIP, segment  # noqa: E402
from weaponkit import AXIS_Z, Weapon, axes, point_along_blade, turn, v  # noqa: E402

STEEL, EDGE, LINE = (92, 98, 108), (150, 155, 162), (212, 211, 207)
LACQUER, SKIN, SILVER, GOLD = (28, 27, 32), (214, 208, 192), (158, 162, 168), (178, 140, 72)
PARTS, WAVES = 3, 8

w = Weapon("Traditional")

# The blade: dark behind, brighter at the edge, and the line of the hardened steel between them in long low waves
for i in range(PARTS):
    mid, rot, length, right = segment(BODY * i / PARTS, BODY * (i + 1) / PARTS)
    w.block(f"Blade{i + 1}", (0.22, 0.16, length + 0.02), mid - right * 0.06, STEEL, "Metal", rot)
    w.block(f"Edge{i + 1}", (0.13, 0.09, length + 0.02), mid + right * 0.108, EDGE, "Metal", rot)
for i in range(WAVES):
    mid, rot, length, right = segment(BODY * i / WAVES, BODY * (i + 1) / WAVES)
    w.block(f"Line{i + 1}", (0.045, 0.172 + 0.004 * (i % 2), length + 0.01), mid + right * 0.05, LINE, "Metal", rot @ turn("Y", 5 if i % 2 else -5))
for name, width, thickness, shift, length, color in (("Point", 0.343, 0.09, 0.0015, TIP, EDGE), ("PointSpine", 0.22, 0.16, -0.06, TIP * 0.7, STEEL)):
    mid, rot, chord, right = segment(BODY, BODY + length)
    w.wedge(name, (thickness, width, chord), mid + right * shift, color, "Metal", rot @ point_along_blade(1))

# The guard: four round leaves, a plate of silver on either side
w.block("Collar", (0.40, 0.22, 0.2), (OFFSET, 0, -0.6), SILVER)
for name, x, y, thick in (("Right", 0.3, 0, 0.1), ("Left", -0.3, 0, 0.1), ("Up", 0, 0.3, 0.11), ("Down", 0, -0.3, 0.11)):
    w.cylinder(f"Guard{name}", thick, 0.62, (x, y, -0.44), LACQUER, "SmoothPlastic", AXIS_Z)
w.block("GuardPlate", (0.42, 0.42, 0.2), (0, 0, -0.44), SILVER, "Metal", turn("Z", 45))


def grip(z):
    """The grip bends back behind the hand, as the blade does before it."""
    return v(-0.24 * max(0, (z + 0.1) / 1.4) ** 2, 0, z)


def along(z0, z1):
    a, b = grip(z0), grip(z1)
    back = (b - a).normalized()
    return (a + b) / 2, axes(right=v(0, 1, 0).cross(back), up=(0, 1, 0)), (b - a).length


for name, z0, z1, wide, thick, color, material in (
        ("CapFront", -0.38, -0.12, 0.32, 0.29, LACQUER, "SmoothPlastic"), ("Grip1", -0.14, 0.38, 0.27, 0.24, SKIN, "Fabric"),
        ("Grip2", 0.36, 0.86, 0.27, 0.24, SKIN, "Fabric"), ("CapRear", 0.84, 1.32, 0.33, 0.30, LACQUER, "SmoothPlastic"),
        ("Ring", 0.34, 0.4, 0.31, 0.28, LACQUER, "SmoothPlastic"), ("RingRear", 1.22, 1.38, 0.4, 0.36, SILVER, "Metal")):
    mid, rot, length = along(z0, z1)
    w.block(name, (wide, thick, length), mid, color, material, rot)
mid, rot, _ = along(0.55, 0.69)
w.block("Ornament", (0.12, 0.28, 0.24), mid, GOLD, "Metal", rot)

w.save()
