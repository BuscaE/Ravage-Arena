"""Reads the actions of Source/BipedAnim.blend and writes src/ReplicatedStorage/VoxelCore/Anim/Clips/<Set>.luau.

  blender --background Source/BipedAnim.blend --python-exit-code 1 --python export_anim.py

The controls are read off their curves at 120 Hz and turned into the runtime's channels. Each channel is then described by
as few keys (time, value, slope) as reproduce it within TOLERANCE.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)

import bpy  # noqa: E402
from bpy_extras import anim_utils  # noqa: E402
from mathutils import Euler, Quaternion, Vector  # noqa: E402

import animkit as kit  # noqa: E402

OUT = os.path.join(kit.CORE, "Anim", "Clips")
RATE = 120
ACCEL = 75  # studs/s^2 with which a body gains the speed of its lunge, Locomotion's `brake`
LENGTH, ANGLE = 0.004, math.radians(0.6)  # leg or arm lengths, radians
TOLERANCE = {n: LENGTH if n[-1] in "XYZ" and "Wrist" not in n else ANGLE for n in kit.CHANNELS}
TOLERANCE["Arc"] = TOLERANCE["Both"] = 0.01


class Curves:
    """The curves of an action by bone and property; what has none stays at its rest value."""

    def __init__(self, rig, action):
        slot = action.slots[0]
        bag = anim_utils.action_get_channelbag_for_slot(action, slot)
        self.curves = {(c.data_path, c.array_index): c for c in bag.fcurves}
        assert rig

    def get(self, bone, prop, size, frame, rest=0.0):
        path = f'pose.bones["{bone}"]' + (prop if prop.startswith("[") else "." + prop)
        found = [self.curves.get((path, i)) for i in range(size)]
        values = [c.evaluate(frame) if c else (rest if i == 0 else 0.0) for i, c in enumerate(found)]
        return values if size > 1 else values[0]


def sample(body, curves, frame):
    def turned(bone):
        x, y, z = curves.get(bone, "rotation_euler", 3, frame)
        return [z, -x, y]  # yaw, pitch, roll

    out = list(kit.to_runtime(curves.get("Pelvis", "location", 3, frame)) / body.leg)
    out += turned("Pelvis") + turned("Torso") + turned("Head_ctl")
    for side, s in (("Right", "R"), ("Left", "L")):
        x = kit.SIDE[side]
        hand = kit.to_runtime(curves.get(f"Hand_{s}_ctl", "location", 3, frame)) / body.arm[side]
        elbow = kit.to_runtime(curves.get(f"Elbow_{s}_ctl", "location", 3, frame)) / body.arm[side]
        q = Quaternion(curves.get(f"Hand_{s}_ctl", "rotation_quaternion", 4, frame, 1.0)).normalized()
        swivel = kit.swivel_of(side, hand, elbow)
        frame3 = kit.arm_frame(side, hand, swivel)[2]
        fist = frame3.transposed() @ kit.turn_to_runtime(q.to_matrix())
        out += [hand.x * x, hand.y, hand.z, swivel, *kit.wrist_of(side, fist)]
    for s, x in (("R", 1), ("L", -1)):
        at = kit.to_runtime(curves.get(f"Foot_{s}_ctl", "location", 3, frame)) / body.leg
        yaw = curves.get(f"Foot_{s}_ctl", "rotation_euler", 3, frame)[2]
        heel = curves.get(f"Foot_{s}_ctl", '["heel"]', 1, frame)
        out += [at.x * x, at.y, at.z, math.radians(heel), -yaw * x]
    return out + [curves.get("Pelvis", '["arc"]', 1, frame), curves.get("Pelvis", '["both"]', 1, frame)]


def lunge(body, action, marks, times, rows):
    """The body is carried forward while the blow falls. A standing foot stays behind by as much until it steps, one that
    has stepped already is ahead; the hips stay between them."""
    studs, *steps = action["lunge"]
    if studs == 0:
        return
    start, stop = 0.6 * marks[0], marks[1]  # as in Locomotion.combat
    rise = abs(studs) / (stop - start) / ACCEL

    def ramp(tau):
        return ACCEL * max(0, tau) ** 2 / 2 / abs(studs)
    foot = {side: kit.CHANNELS.index(side + "FootZ") for side in ("Right", "Left")}
    for t, row in zip(times, rows):
        carried = ramp(t - start) - ramp(t - start - rise) - ramp(t - stop) + ramp(t - stop - rise)
        for side, (a, b) in (("Right", steps[:2]), ("Left", steps[2:])):
            u = min(1, max(0, (t - a) / (b - a)))
            ahead = (u * u * (3 - 2 * u) - carried) * studs / body.leg
            row[foot[side]] -= ahead
            row[kit.CHANNELS.index("PelvisZ")] -= 0.4 * ahead


def unwrap(values):
    out = [values[0]]
    for v in values[1:]:
        out.append(v + 2 * math.pi * round((out[-1] - v) / (2 * math.pi)))
    return out


def fit(times, values, marks, tolerance):
    """Fewest-ish keys whose cubic stays within tolerance of the samples."""
    if max(values) - min(values) < tolerance / 2:
        middle = (max(values) + min(values)) / 2
        return [middle]
    n = len(times)

    def slope(i):
        a, b = max(0, i - 1), min(n - 1, i + 1)
        return (values[b] - values[a]) / (times[b] - times[a])

    keys = {0, n - 1} | {min(range(n), key=lambda i: abs(times[i] - m)) for m in marks}
    todo = sorted(keys)
    spans = list(zip(todo, todo[1:]))
    while spans:
        a, b = spans.pop()
        h, ma, mb = times[b] - times[a], slope(a), slope(b)
        worst, where = tolerance, None
        for i in range(a + 1, b):
            u = (times[i] - times[a]) / h
            y = ((2 * u ** 3 - 3 * u * u + 1) * values[a] + (u ** 3 - 2 * u * u + u) * h * ma
                 + (3 * u * u - 2 * u ** 3) * values[b] + (u ** 3 - u * u) * h * mb)
            if abs(y - values[i]) > worst:
                worst, where = abs(y - values[i]), i
        if where:
            keys.add(where)
            spans += [(a, where), (where, b)]
    out = []
    for i in sorted(keys):
        out += [times[i], values[i], slope(i)]
    return out


def number(x):
    text = f"{x:.4f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


def export_action(body, rig, action):
    marks = [action[f"mark{i + 1}"] for i in range(action["marks"])]
    curves = Curves(rig, action)
    count = max(2, math.ceil(marks[-1] * RATE) + 1)
    times = [marks[-1] * i / (count - 1) for i in range(count)]
    rows = [sample(body, curves, t * kit.FPS) for t in times]
    lunge(body, action, marks, times, rows)
    tracks = []
    for c, name in enumerate(kit.CHANNELS):
        values = [r[c] for r in rows]
        if "Twist" in name or "Elbow" in name:
            values = unwrap(values)
            assert max(abs(v) for v in values) < math.radians(230), f"{action.name}: {name} is wound up"
        if action["loop"]:
            assert abs(values[0] - values[-1]) < 0.02, f"{action.name}: {name} does not close its loop"
        keys = fit(times, values, marks[:-1], TOLERANCE[name])
        if len(keys) > 1 or abs(keys[0]) > 1e-4:
            tracks.append((name, keys))
    info = {k[5:]: action[k] for k in action.keys() if k.startswith("info_")}
    return marks, action["loop"], tracks, info


def export(body, rig, only=""):
    sets = {}
    for action in bpy.data.actions:
        if "marks" in action:
            sets.setdefault(action.name.split("_")[0], []).append(action)
    os.makedirs(OUT, exist_ok=True)
    keys = 0
    for name, actions in sorted(sets.items()):
        if only and only != name:
            continue
        lines = ["-- Generated by Assets/Blender/Animation/export_anim.py from BipedAnim.blend. Do not edit by hand.",
                 "-- Per track: one constant, or seconds, value and slope of each key. Units: Posture.luau.", "return {"]
        for action in sorted(actions, key=lambda a: a.name):
            marks, loop, tracks, info = export_action(body, rig, action)
            lines.append(f"\t{action.name} = {{")
            lines.append(f"\t\tmarks = {{ {', '.join(number(m) for m in marks)} }}, loop = {str(bool(loop)).lower()},")
            if info:
                lines.append("\t\tinfo = { " + ", ".join(f"{k} = {number(v)}" for k, v in sorted(info.items())) + " },")
            lines.append("\t\ttracks = {")
            for track, values in tracks:
                keys += max(1, len(values) // 3)
                lines.append(f"\t\t\t{track} = {{ {', '.join(number(v) for v in values)} }},")
            lines += ["\t\t},", "\t},"]
        lines.append("}")
        with open(os.path.join(OUT, name + ".luau"), "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(lines) + "\n")
    print(f"EXPORT_OK {sum(map(len, sets.values()))} clips in {len(sets)} sets, {keys} keys")


if __name__ == "__main__":
    export(kit.Body(kit.read_kit("Player")), bpy.data.objects["Biped"])
