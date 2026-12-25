"""The clips as pose keys (pose language: animkit.py). One module per set."""


class Clip:
    """keys: (seconds, pose) pairs; a pose only names what it moves, so hips, chest and hands can be offset in time.
    marks: seconds at which windup, active window and recovery end, or just the end.
    lunge: studs the game moves the body forward during the blow (Weapons, move.lunge). Keys are written as if it stood
    still; right and left are the seconds in which each foot takes the step that makes up for it."""

    def __init__(self, name, marks, keys, loop=False, lunge=0, right=(0, 0), left=(0, 0), **info):
        self.name, self.marks, self.loop, self.info = name, marks, loop, info
        self.lunge = (lunge, *right, *left)
        self.keys = [(t, dict(p)) for t, p in keys]
        for _, p in self.keys:
            for entry in ("RE", "LE", "RT", "LT"):
                if entry in p and not isinstance(p[entry], tuple):
                    p[entry] = (p[entry],)
        if loop:  # the neighbours over the seam, so that curves run through it
            length = marks[-1]
            held = [(t, p) for t, p in self.keys if t < length - 1e-6]
            self.keys = [(t + shift, p) for shift in (-length, 0, length) for t, p in held]


def merged(*poses):
    out = {}
    for p in poses:
        out.update(p)
    return out


def shifted(keys, by, length):
    """Keys of a cycle moved along it."""
    return [((t + by) % length, p) for t, p in keys]


def mirrored(pose):
    """Left and right exchanged; only for poses without a weapon."""
    out = {}
    for name, v in pose.items():
        if name[0] in "RL" and name not in ("arc", "both"):
            out[("L" if name[0] == "R" else "R") + name[1:]] = v
        elif name == "hips":
            out[name] = (-v[0], v[1], v[2])
        elif name in ("hips_r", "chest", "head"):
            out[name] = (-v[0], v[1], -v[2])
        else:
            out[name] = v
    return out
