"""Shared by build_anim.py and export_anim.py: the reference body, the pose language, and the conversion between the
rig's controls and the channels of the runtime (src/ReplicatedStorage/VoxelCore/Anim/Posture.luau).

All maths here is in the runtime's axes: X right, Y up, -Z forward. `to_blender` / `to_runtime` convert at the border.

Pose language (a dict, every entry optional; a key only holds what it moves):
  hips=(right, up, forward)          leg lengths, from standing straight
  hips_r=(yaw left, lean forward, tilt right)      degrees
  chest=(yaw left, lean forward, tilt right)       degrees, on top of the hips
  head=(yaw left, nod down, tilt right)            degrees, seen from the body, not from the chest
  R=(out, up, forward), L=...        hand from its shoulder, arm lengths, in the chest's frame
  RB=(yaw left, pitch up[, edge])    where the weapon points, seen from the body; edge: a vector or one of D U L R F B
  RE=degrees, LE=...                 elbow turned outward from hanging
  LT=degrees                         twist of a hand that holds nothing (RT likewise)
  RF=(out, forward, toe out, heel up, lift), LF=...  a foot; heel up < 0 stands on the heel
  arc=0..1                           the weapon follows the arc of its move
  both=0..1                          the free hand is on the handle
"""
import math
import os
import re

from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
CORE = os.path.join(REPO, "src", "ReplicatedStorage", "VoxelCore")
FPS = 30

# Order and names as in Posture.luau.
CHANNELS = (
    "PelvisX PelvisY PelvisZ PelvisYaw PelvisPitch PelvisRoll TorsoYaw TorsoPitch TorsoRoll HeadYaw HeadPitch HeadRoll "
    "RightHandX RightHandY RightHandZ RightElbow RightTwist RightWristX RightWristY "
    "LeftHandX LeftHandY LeftHandZ LeftElbow LeftTwist LeftWristX LeftWristY "
    "RightFootX RightFootY RightFootZ RightFootPitch RightFootYaw LeftFootX LeftFootY LeftFootZ LeftFootPitch LeftFootYaw "
    "Arc Both").split()

BORDER = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))  # blender = BORDER @ runtime; its own inverse is its transpose


def to_blender(v):
    return BORDER @ Vector(v)


def to_runtime(v):
    return BORDER.transposed() @ Vector(v)


def turn_to_blender(m):
    return BORDER @ m @ BORDER.transposed()


def turn_to_runtime(m):
    return BORDER.transposed() @ m @ BORDER


def rad(*angles):
    return tuple(math.radians(a) for a in angles)


# --- reference body -------------------------------------------------------------------------------------------------

def read_kit(name="Player"):
    text = open(os.path.join(CORE, "Kits", name + ".luau"), encoding="utf-8").read()
    voxel = float(re.search(r"voxel = ([\d.]+)", text).group(1))
    size = [int(v) for v in re.search(r"size = \{ (\d+), (\d+), (\d+) \}", text).groups()]
    bones = [(n, p, Vector([float(v) * voxel for v in at])) for n, p, *at in
             re.findall(r'\{ "(\w+)", "(\w*)", ([\d.-]+), ([\d.-]+), ([\d.-]+) \}', text)]
    grips = {n: Vector([float(v) * voxel for v in at]) for n, *at in
             re.findall(r"(\w+Hand) = \{ ([\d.-]+), ([\d.-]+), ([\d.-]+) \}", text)}
    palette = [(int(r), int(g), int(b), m) for r, g, b, m in
               re.findall(r'\{ (\d+), (\d+), (\d+), "(\w+)"[^}]*\}', text)]
    runs = [int(v) for v in re.search(r'cells = "([^"]*)"', text).group(1).split()]
    cells, index = {}, 0
    for count, bone, paint in zip(runs[::3], runs[1::3], runs[2::3]):
        if bone:
            for i in range(index, index + count):
                cells[(i % size[0], i // size[0] % size[1], i // (size[0] * size[1]))] = (bone, paint)
        index += count
    return {"voxel": voxel, "size": size, "bones": bones, "at": {n: at for n, _, at in bones}, "grips": grips,
            "palette": palette, "cells": cells}


class Body:
    """Proportions the controls are laid out for. The exported channels are free of them."""

    def __init__(self, kit):
        self.kit = kit
        at = kit["at"]
        self.leg = at["RightThigh"].y
        self.arm = {s: (at[s + "Forearm"] - at[s + "UpperArm"]).length + (kit["grips"][s + "Hand"] - at[s + "Forearm"]).length
                    for s in ("Right", "Left")}
        self.upper = {s: (at[s + "Forearm"] - at[s + "UpperArm"]).length for s in ("Right", "Left")}
        foot = [i + 1 for i, b in enumerate(kit["bones"]) if b[0] == "RightFoot"][0]
        z = [c[2] for c, v in kit["cells"].items() if v[0] == foot]
        v = kit["voxel"]
        self.sole = at["RightFoot"].y
        self.ball = (min(z) * v - at["RightFoot"].z) * 0.6
        self.heel = (max(z) + 1) * v - at["RightFoot"].z


SIDE = {"Right": 1, "Left": -1}

# --- turns ------------------------------------------------------------------------------------------------------------


def turn(yaw, pitch, roll):
    """CFrame.fromEulerAnglesYXZ(pitch, yaw, roll)"""
    return Matrix.Rotation(yaw, 3, "Y") @ Matrix.Rotation(pitch, 3, "X") @ Matrix.Rotation(roll, 3, "Z")


def angles(m):
    """yaw, pitch, roll of a turn()"""
    return math.atan2(m[0][2], m[2][2]), math.asin(max(-1, min(1, -m[1][2]))), math.atan2(m[1][0], m[1][1])


def axes(x, y, z):
    return Matrix((x, y, z)).transposed()


EDGES = {"D": (0, -1, 0), "U": (0, 1, 0), "L": (-1, 0, 0), "R": (1, 0, 0), "F": (0, 0, -1), "B": (0, 0, 1)}


def held(yaw, pitch, edge="D"):
    """Turn of something held: -Z along (yaw, pitch), X as close to edge as that allows. As SwingPose.frame."""
    yaw, pitch = rad(yaw, pitch)
    z = -Vector((-math.cos(pitch) * math.sin(yaw), math.sin(pitch), -math.cos(pitch) * math.cos(yaw)))
    e = Vector(EDGES[edge] if isinstance(edge, str) else edge)
    x = e - z * e.dot(z)
    assert x.length > 0.05, f"the edge {edge} runs along the weapon at yaw {yaw}, pitch {pitch}"
    x.normalize()
    return axes(x, z.cross(x), z)


# --- arm: the same construction as Skeleton.luau ----------------------------------------------------------------------

ARM_REST = Vector((0.45, -0.25, -0.85)).normalized()
ARM_POLE = (Vector((0, -1, 0)) - ARM_REST * Vector((0, -1, 0)).dot(ARM_REST)).normalized()
UPPER = 0.46  # of the arm: between the kits' proportions
REACH = 0.985


def arm_frame(side, hand, swivel):
    """Elbow (arm lengths from the shoulder), pole and the forearm's frame for a hand in the chest's frame."""
    s = SIDE[side]
    flip = Matrix.Diagonal((s, 1, 1))
    d = hand.length
    way = hand / d if d > 1e-4 else Vector((0, -1, 0))
    d = max(0.25, min(REACH, d))
    rest, pole = flip @ ARM_REST, flip @ ARM_POLE
    pole = (pole - (rest + way) * (way.dot(pole) / max(1e-3, 1 + rest.dot(way)))).normalized()
    a = swivel * s
    pole = pole * math.cos(a) - way.cross(pole) * math.sin(a)
    cos = max(-1, min(1, (UPPER ** 2 + d * d - (1 - UPPER) ** 2) / (2 * UPPER * d)))
    sin = math.sqrt(1 - cos * cos)
    cb, sb = (d - UPPER * cos) / (1 - UPPER), UPPER * sin / (1 - UPPER)
    lower, across = way * cb - pole * sb, pole * cb + way * sb
    return (way * cos + pole * sin) * UPPER, pole, axes(across, pole.cross(way), -lower)


def swivel_of(side, hand, pole_at):
    """The swivel that turns the elbow towards a point."""
    s = SIDE[side]
    way = hand.normalized()
    pole = arm_frame(side, hand, 0)[1]
    p = pole_at - way * pole_at.dot(way)
    if p.length < 1e-5:
        return 0.0
    p.normalize()
    return s * math.atan2(-way.cross(pole).dot(p), pole.dot(p))


def wrist_of(side, relative):
    """Twist about the forearm and the two bends of the wrist."""
    s = SIDE[side]
    q = relative.to_quaternion()
    if q.w < 0:
        q.negate()
    twist = 2 * math.atan2(q.z, q.w)
    c, n = math.cos(twist / 2), math.sin(twist / 2)
    x, y = c * q.x + n * q.y, c * q.y - n * q.x
    size = math.hypot(x, y)
    bend = 2 * math.atan2(size, math.hypot(q.z, q.w)) / size if size > 1e-6 else 2
    return twist * s, x * bend * s, y * bend
