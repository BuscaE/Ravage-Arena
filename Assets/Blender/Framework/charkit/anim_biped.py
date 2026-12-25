"""Animation foundation for species whose animation_set is "biped".

Clips are parameter curves solved onto the current skeleton, not stored bone transforms: angles are
absolute, distances are fractions of leg length, and feet are solved with IK. The same clips
therefore regenerate for other biped proportions. Other anatomies get their own animation set module.

Policy: in-place clips, Root is never keyed, only LowerTorso translates.
"""
import math
import bpy
from mathutils import Matrix, Vector
from .posing import Pose, reset

FPS = 30
FIST = {"HandFingers1": (0, -82), "HandFingers2": (0, -88), "HandThumb1": (-52, -30, 0, 0)}

# "RightArm" = hand position in arm lengths from the shoulder, blade direction, elbow direction (character axes:
# -X is the character's right, -Y forward, +Z up). "<Side>Leg" = x out, y, lift (leg lengths), pitch, toe-out.
GUARD = {
    "pelvis": (0, 0.0, -0.085), "LowerTorso": (6, 0, -14), "Spine": (5, 0, -4), "UpperTorso": (4, 0, -4),
    "Neck": (-5, 0, 6), "Head": (-6, 0, 12), "RightClavicle": (4, 0),
    "RightArm": (-0.02, -0.55, -0.42, 0.12, -0.40, 1.0, -0.55, 0.35, -1.0),
    "LeftClavicle": (4, 0), "LeftUpperArm": (40, -26, 0, 0), "LeftLowerArm": (92, 0),
    "LeftLeg": (0.055, -0.20, 0, 0, 8), "RightLeg": (0.075, 0.17, 0, 10, 26),
}
WINDUP = {
    **GUARD, "pelvis": (-0.02, 0.05, -0.10), "LowerTorso": (2, 0, -24), "Spine": (0, -3, -14), "UpperTorso": (-4, -4, -16),
    "Neck": (0, 0, 18), "Head": (0, 0, 26), "RightClavicle": (-4, 16),
    "RightArm": (-0.42, -0.02, 0.38, -0.10, 0.72, 0.70, -1.0, 0.35, -0.45),
    "LeftUpperArm": (56, -14, 0, -4), "LeftLowerArm": (62, 0),
}
DROP = {
    **GUARD, "pelvis": (-0.01, -0.02, -0.11), "LowerTorso": (6, 0, -10), "Spine": (4, 0, -3), "UpperTorso": (4, 0, -2),
    "Neck": (-4, 0, 6), "Head": (-6, 0, 8), "RightClavicle": (4, 12),
    "RightArm": (-0.32, -0.66, 0.34, -0.35, -0.10, 0.95, -1.0, 0.25, -0.60),
    "LeftUpperArm": (30, -18, 0, 0), "LeftLowerArm": (74, 0), "RightLeg": (0.075, 0.17, 0, 18, 20),
}
CONTACT = {
    **GUARD, "pelvis": (0.0, -0.05, -0.12), "LowerTorso": (9, 0, 0), "Spine": (7, 0, 5), "UpperTorso": (8, 2, 9),
    "Neck": (-6, 0, -2), "Head": (-8, 0, -6), "RightClavicle": (12, 4),
    "RightArm": (0.10, -0.90, -0.04, 0.10, -0.90, 0.42, -0.85, 0.20, -0.70),
    "LeftUpperArm": (6, -18, 0, 0), "LeftLowerArm": (80, 0), "RightLeg": (0.075, 0.17, 0, 26, 13),
}
FOLLOW = {
    **GUARD, "pelvis": (0.02, -0.08, -0.15), "LowerTorso": (12, 0, 10), "Spine": (10, 2, 12), "UpperTorso": (10, 4, 16),
    "Neck": (-8, 0, -12), "Head": (-10, 0, -20), "RightClavicle": (14, -4),
    "RightArm": (0.50, -0.62, -0.50, 0.85, -0.30, -0.45, -0.60, -0.10, -0.80),
    "LeftUpperArm": (-22, -14, 0, 0), "LeftLowerArm": (64, 0), "RightLeg": (0.075, 0.17, 0, 34, 8),
}


def _smooth(x):
    return x * x * (3 - 2 * x)


def _ease_in(x):
    return x * x


def _linear(x):
    return x


def _ease_out(x):
    return 1 - (1 - x) * (1 - x)


def _mix(a, b, w):
    out = {}
    for k in a.keys() | b.keys():
        u, v = a.get(k, ()), b.get(k, ())
        n = max(len(u), len(v))
        u, v = tuple(u) + (0,) * (n - len(u)), tuple(v) + (0,) * (n - len(v))
        out[k] = tuple(p + (q - p) * w for p, q in zip(u, v))
    return out


def _track(keys):
    def sample(t):
        for (t0, a, _), (t1, b, ease) in zip(keys, keys[1:]):
            if t <= t1:
                return _mix(a, b, ease((t - t0) / (t1 - t0)))
        return keys[-1][1]
    return sample


def _idle(t):
    s, c = math.sin(2 * math.pi * t), math.cos(2 * math.pi * t)
    p = dict(GUARD)
    add = lambda k, *d: p.__setitem__(k, tuple(a + b for a, b in zip(tuple(p[k]) + (0,) * (len(d) - len(p[k])), d)))
    add("pelvis", 0, 0, -0.008 * (1 - c))
    add("UpperTorso", 1.6 * s, 0, 0)
    add("Head", -1.2 * s, 0, 0)
    add("RightArm", 0, 0, 0.012 * s, 0, 0.03 * s, 0, 0, 0, 0)
    add("LeftUpperArm", 2 * s, 0.8 * s, 0, 0)
    add("LeftLowerArm", -2.5 * s, 0)
    return p


def _gait(duty, travel, lift, lean, sway, bob, arm, elbow, twist, width, crouch, toe_off, heel_strike):
    def foot(phase):
        phase %= 1.0
        if phase < duty:
            u = phase / duty
            y = -travel / 2 + travel * u
            pitch = -heel_strike * max(0, 1 - u / 0.2) + toe_off * max(0, (u - 0.6) / 0.4) ** 1.5
            return y, 0.0, pitch
        u = (phase - duty) / (1 - duty)
        y = travel / 2 - travel * _smooth(u)
        pitch = toe_off * (1 - u) ** 1.5 - heel_strike * max(0, (u - 0.6) / 0.4)
        return y, lift * math.sin(math.pi * u) ** 1.2, pitch

    def sample(t):
        s = math.cos(2 * math.pi * (t - duty / 2 + 0.25))
        two = math.cos(4 * math.pi * (t - duty / 2))
        pose = {"pelvis": (sway * math.cos(2 * math.pi * (t - duty / 2)), 0, -crouch + bob * two),
                "LowerTorso": (lean * 0.4, 0, -twist * 0.5 * s), "Spine": (lean * 0.3, 0, twist * 0.5 * s),
                "UpperTorso": (lean * 0.3, 0, twist * s), "Neck": (-lean * 0.4, 0, -twist * 0.4 * s),
                "Head": (-lean * 0.5, 0, -twist * 0.6 * s)}
        for side, phase, sign in (("Left", t, 1), ("Right", t + 0.5, -1)):
            y, z, pitch = foot(phase)
            pose[side + "Leg"] = (width, y, z, pitch, 4)
            swing = -sign * s
            pose[side + "UpperArm"] = (arm * swing + arm * 0.1, -31, 0, 0)
            pose[side + "LowerArm"] = (elbow + 0.35 * arm * swing, 0)
        return pose
    return sample


CLIPS = {
    "Idle": {"frames": 60, "loop": True, "priority": "Idle", "sample": _idle, "markers": {}},
    "Walk": {"frames": 26, "loop": True, "priority": "Movement", "duty": 0.6, "travel": 0.72, "markers": {"LeftPlant": 0, "RightPlant": 13},
             "sample": _gait(0.6, 0.72, 0.085, 5, 0.012, 0.010, 24, 16, 6, 0.0, 0.042, 32, 14)},
    "Run": {"frames": 18, "loop": True, "priority": "Movement", "duty": 0.38, "travel": 0.80, "markers": {"LeftPlant": 0, "RightPlant": 9},
            "sample": _gait(0.38, 0.80, 0.24, 17, 0.006, -0.028, 46, 78, 11, -0.03, 0.072, 42, 6)},
    "Attack_Slash": {"frames": 24, "loop": False, "priority": "Action", "markers": {"WindupEnd": 9, "ActiveStart": 10, "ActiveEnd": 16},
                     "sample": _track([(0, GUARD, None), (9 / 24, WINDUP, _smooth), (11.5 / 24, DROP, _ease_in),
                                       (13.5 / 24, CONTACT, _linear), (17 / 24, FOLLOW, _ease_out), (1, _mix(FOLLOW, GUARD, 0.06), _smooth)])},
    "Attack_Recover": {"frames": 18, "loop": False, "priority": "Action", "markers": {},
                       "sample": _track([(0, _mix(FOLLOW, GUARD, 0.06), None), (1, GUARD, _smooth)])},
}


def solve(bones, params):
    """Parameters -> Pose. Returns (pose, worst IK over-reach in studs)."""
    pose = Pose(bones)
    leg = sum((bones[a]["head"] - bones[b]["head"]).length
              for a, b in (("LeftUpperLeg", "LeftLowerLeg"), ("LeftLowerLeg", "LeftFoot")))
    pose.offset["LowerTorso"] = Vector(params.get("pelvis", (0, 0, 0))) * leg
    for name, angles in params.items():
        if name in bones:
            pose.rotate(name, *angles)
    for side in ("Left", "Right"):
        for part, angles in FIST.items():
            if side + part in bones:
                pose.rotate(side + part, *angles)
    reach = 0.0
    for side in ("Left", "Right"):
        if side + "Arm" in params:
            v = params[side + "Arm"]
            reach = pose.aim_weapon_arm(side, Vector(v[0:3]), Vector(v[3:6]).normalized(), Vector(v[6:9]))
    for side, sign in (("Left", 1), ("Right", -1)):
        dx, dy, dz, pitch, toe_out = params.get(side + "Leg", (0, 0, 0, 0, 0))
        ankle, ball = bones[side + "Foot"]["head"], bones[side + "ToeBase"]["head"]
        yaw = Matrix.Rotation(math.radians(sign * toe_out), 3, "Z")
        tilt = yaw @ Matrix.Rotation(math.radians(pitch), 3, "X")
        # Pivot on the toe joint when the heel lifts and on the heel when the toe lifts, so the sole stays on the floor.
        pivot = ball.copy() if pitch >= 0 else Vector((ankle.x, ankle.y + 0.62 * (ankle.y - ball.y), 0))
        shift = Vector((sign * dx, dy, dz)) * leg
        target = pivot + shift + tilt @ (ankle - pivot)
        g, _ = pose.world("LowerTorso")
        pole = (g @ Vector((0, -1, 0)) + yaw @ Vector((0, -1, 0))).normalized()
        reach = max(reach, pose.two_bone_ik(side + "UpperLeg", side + "LowerLeg", side + "Foot", target, tilt, pole))
        pose.local[side + "ToeBase"] = Matrix.Rotation(math.radians(-max(pitch, 0)), 3, "X")
    return pose, reach


def create(rig, bones):
    scene = bpy.context.scene
    scene.render.fps = FPS
    rig.animation_data_create()
    report = {}
    for name, clip in CLIPS.items():
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        rig.animation_data.action = action
        reset(rig)
        previous, worst = {}, 0.0
        for i in range(clip["frames"] + 1):
            pose, reach = solve(bones, clip["sample"](i / clip["frames"]))
            pose.apply(rig, frame=i, previous=previous)
            worst = max(worst, reach)
        for bag in action.layers[0].strips[0].channelbags:
            for fc in bag.fcurves:
                for k in fc.keyframe_points:
                    k.interpolation = "LINEAR"
        action.use_frame_range = True
        action.frame_start, action.frame_end = 0, clip["frames"]
        action.use_cyclic = clip["loop"]
        for marker, frame in clip["markers"].items():
            action.pose_markers.new(marker).frame = frame
        info = {"frames": [0, clip["frames"]], "seconds": round(clip["frames"] / FPS, 3), "loop": clip["loop"],
                "priority": clip["priority"], "markers": clip["markers"], "ik_overreach": round(worst, 4)}
        if "travel" in clip:
            leg = sum((bones[a]["head"] - bones[b]["head"]).length
                      for a, b in (("LeftUpperLeg", "LeftLowerLeg"), ("LeftLowerLeg", "LeftFoot")))
            info["authored_speed_studs_per_s"] = round(clip["travel"] * leg / (clip["duty"] * clip["frames"] / FPS), 2)
        report[name] = info
    rig.animation_data.action = None
    reset(rig)
    return report


def activate(rig, name):
    """Assign a clip and its slot, and set the scene range to it."""
    action = bpy.data.actions[name]
    rig.animation_data.action = action
    rig.animation_data.action_slot = action.slots[0]
    scene = bpy.context.scene
    scene.frame_start, scene.frame_end = int(action.frame_start), int(action.frame_end)
    return action


# (label, {bone: (flex, abd, twist, yaw)}, joint whose section is measured)
JOINT_TESTS = [
    ("Neck_Forward35", {"Neck": (20,), "Head": (15,)}, "Neck"),
    ("Neck_Turn60", {"Neck": (0, 0, 25), "Head": (0, 0, 35)}, "Neck"),
    ("Spine_Forward50", {"Spine": (25,), "UpperTorso": (25,)}, "UpperTorso"),
    ("Spine_Turn50", {"Spine": (0, 0, 25), "UpperTorso": (0, 0, 25)}, "UpperTorso"),
    ("Pelvis_Tilt20", {"LowerTorso": (0, 20)}, "Spine"),
    ("Shoulder_Down", {"LeftUpperArm": (0, -35), "RightUpperArm": (0, -35)}, "LeftUpperArm"),
    ("Shoulder_Side90", {"LeftUpperArm": (0, 40), "LeftClavicle": (0, 6), "RightUpperArm": (0, 40), "RightClavicle": (0, 6)}, "LeftUpperArm"),
    ("Shoulder_Overhead", {"LeftUpperArm": (0, 85), "LeftClavicle": (0, 28), "RightUpperArm": (0, 85), "RightClavicle": (0, 28)}, "LeftUpperArm"),
    ("Shoulder_Forward90", {"LeftUpperArm": (80, -25), "LeftClavicle": (12,), "RightUpperArm": (80, -25), "RightClavicle": (12,)}, "LeftUpperArm"),
    ("Elbow_90", {"LeftLowerArm": (90,), "RightLowerArm": (90,)}, "LeftLowerArm"),
    ("Elbow_130", {"LeftLowerArm": (130,), "RightLowerArm": (130,)}, "LeftLowerArm"),
    ("Wrist_45", {"LeftHand": (0, 45), "RightHand": (0, -45)}, "LeftHand"),
    ("Fist", {s + b: a for s in ("Left", "Right") for b, a in FIST.items()}, "LeftHandFingers1"),
    ("Hip_Forward90", {"LeftUpperLeg": (90,), "LeftLowerLeg": (-90,)}, "LeftUpperLeg"),
    ("Hip_Side45", {"LeftUpperLeg": (0, 45)}, "LeftUpperLeg"),
    ("Hip_Back30", {"LeftUpperLeg": (-30,)}, "LeftUpperLeg"),
    ("Knee_90", {"LeftLowerLeg": (-90,), "RightLowerLeg": (-90,)}, "LeftLowerLeg"),
    ("Knee_130", {"LeftLowerLeg": (-130,), "RightLowerLeg": (-130,)}, "LeftLowerLeg"),
    ("Ankle_Point40", {"LeftFoot": (-40,), "RightFoot": (25,)}, "LeftFoot"),
    ("Toe_Bend45", {"LeftToeBase": (45,), "RightToeBase": (45,)}, "LeftToeBase"),
]
