"""Standing poses the clips start and end in."""
# Empty hands that still want to fight: low, weight on the front foot, fists before the chin, the left one leading.
UNARMED = dict(
    hips=(0.0, -0.14, 0.03), hips_r=(-16, 7, 0), chest=(-8, 13, 0), head=(0, 3, 0),
    R=(-0.22, 0.12, 0.46), RE=20, RT=0, L=(-0.24, 0.20, 0.60), LE=18, LT=0,
    RF=(0.08, -0.28, 36, 14), LF=(0.05, 0.25, 6), arc=0, both=0)

# The right arm is gone: that side turned away and guarded, the good shoulder and its hand towards the opponent.
ONE_ARM = dict(
    hips=(0.01, -0.17, 0.02), hips_r=(-26, 9, 2), chest=(-16, 18, 3), head=(0, 5, 0),
    R=(0.06, -0.95, 0.02), RE=10, RT=0, L=(-0.22, 0.24, 0.58), LE=20, LT=0,
    RF=(0.10, -0.31, 44, 12), LF=(0.05, 0.27, 4), arc=0, both=0)

# Nothing left but the legs: wide and low, the trunk leans in and balances what the arms no longer can.
ARMLESS = dict(
    hips=(0.0, -0.19, 0.03), hips_r=(-10, 12, 0), chest=(-4, 25, 0), head=(0, 6, 0),
    R=(0.16, -0.95, -0.06), RE=15, RT=0, L=(0.16, -0.95, -0.06), LE=15, LT=0,
    RF=(0.14, -0.25, 34, 12), LF=(0.12, 0.25, 12), arc=0, both=0)

# Left foot leads, weight between the feet, blade in front of the body and ready to go anywhere.
LONGSWORD = dict(
    hips=(0.01, -0.09, -0.01), hips_r=(-22, 3, 0), chest=(-10, 7, 0), head=(0, 2, 0),
    R=(0.02, -0.52, 0.48), RE=32, RB=(8, 42), L=(-0.06, -0.42, 0.52), LE=22, LT=0,
    RF=(0.09, -0.27, 38), LF=(0.05, 0.24, 4), arc=0, both=0)


# Both hands on the hilt well in front of the belly, elbows out so that the arms go around it, tip at the opponent's throat, right foot ahead, back heel off the ground.
KATANA = dict(
    hips=(0.0, -0.12, 0.02), hips_r=(8, 4, 0), chest=(-1, 8, 0), head=(0, 1, 0),
    R=(-0.56, -0.17, 0.77), RE=14, RB=(-7, 33), L=(-0.40, -0.55, 0.35), LE=62, LT=0,
    RF=(0.03, 0.22, 2), LF=(0.05, -0.28, 14, 16), arc=0, both=1)

# Low and wide, the hammer held across the body with its head over the right shoulder.
HAMMER = dict(
    hips=(0.02, -0.13, -0.02), hips_r=(-24, 6, 0), chest=(-6, 12, 2), head=(0, 4, 0),
    R=(-0.51, -0.01, 0.69), RE=18, RB=(-60, 47, "F"), L=(-0.40, -0.55, 0.40), LE=55, LT=0,
    RF=(0.15, -0.26, 42), LF=(0.12, 0.26, 10), arc=0, both=1)

# On the right leg alone.
BALANCE = dict(
    hips=(0.11, -0.07, 0.0), hips_r=(0, 4, 3), chest=(0, 8, -7), head=(0, 3, 0),
    R=(0.52, -0.62, 0.10), RE=40, RT=0, L=(0.66, -0.42, 0.16), LE=46, LT=0,
    RF=(-0.045, 0.0, 6), LF=(0.02, 0.12, 6, 0, 0.42), arc=0, both=0)

# The same without a weapon: lower, the hands up and still wide enough to balance with.
BALANCE_UNARMED = dict(
    hips=(0.11, -0.13, 0.01), hips_r=(0, 8, 3), chest=(0, 15, -7), head=(0, 5, 0),
    R=(0.10, 0.02, 0.52), RE=30, RT=0, L=(0.24, 0.12, 0.54), LE=34, LT=0,
    RF=(-0.045, 0.0, 6), LF=(0.02, 0.06, 6, 0, 0.40), arc=0, both=0)

# Hands up without a weapon: where reactions end when nothing else is known.
READY = dict(
    hips=(0.0, -0.09, 0.0), hips_r=(-16, 4, 0), chest=(-6, 10, 0), head=(0, 2, 0),
    R=(-0.05, -0.36, 0.50), RE=26, RT=0, L=(-0.05, -0.30, 0.56), LE=24, LT=0,
    RF=(0.08, -0.25, 34), LF=(0.05, 0.24, 6), arc=0, both=0)


def breathing(stance, length, chest=2.0, rise=0.010):
    """A stance that lives: the chest fills, the weight shifts a little, the hands follow late."""
    def add(name, *d):
        return tuple(a + b for a, b in zip(stance[name], d))
    half = length / 2
    keys = [(0, stance), (length, stance)]
    keys += [
        (half, dict(hips=add("hips", 0.012, -rise, 0.012), hips_r=add("hips_r", 1.5, 0.5, 0.8))),
        (half * 0.9, dict(chest=add("chest", -1, -chest, -0.6))),
        (half * 0.95, dict(head=add("head", 0, 0.6, 0))),
        (half * 1.1, dict(R=add("R", 0.008, 0.022, 0.0), L=add("L", 0.012, 0.026, 0.0))),
    ]
    if "RB" in stance:
        yaw, pitch, *edge = stance["RB"]
        keys.append((half * 1.2, dict(RB=(yaw + 1.5, pitch + 3, *edge))))
    return keys
