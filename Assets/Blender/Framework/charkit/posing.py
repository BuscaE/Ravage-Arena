"""Rest-relative posing in character axes, independent of bone roll.

Angles (degrees), relative to each bone's rest direction d, front f and outward o:
  flex  d swings toward the character's front   (spine: lean forward; elbow: bend; thigh: lift)
  abd   d swings outward                        (arms/legs: away from the body; spine: lean left; fingers: negative = curl)
  twist roll about d                            (spine: positive = turn left)
  yaw   about world up, applied last            (limbs: positive = outward)
Left and right limbs use the same signs.
"""
import math
from mathutils import Matrix, Quaternion, Vector
from .species import FRONT, limb_axes


def _rot(axis, deg):
    return Matrix.Rotation(math.radians(deg), 3, axis)


def local_rotation(bone, flex=0, abd=0, twist=0, yaw=0):
    side = bone["side"]
    d, f, o = limb_axes(bone["tail"] - bone["head"], side)
    return (_rot(Vector((0, 0, side)), yaw) @ _rot(d.cross(o), abd) @ _rot(d.cross(f), flex) @ _rot(d * side, twist))


def _basis(direction, front):
    x = direction.normalized()
    y = (front - x * front.dot(x)).normalized()
    return Matrix((x, y, x.cross(y))).transposed()


class Pose:
    def __init__(self, bones):
        self.bones = bones
        self.local = {n: Matrix.Identity(3) for n in bones}
        self.offset = {}

    def rotate(self, name, *angles):
        self.local[name] = local_rotation(self.bones[name], *angles)

    def world(self, name):
        """Rest-to-posed rotation and posed head position of a bone."""
        b = self.bones[name]
        if b["parent"] is None:
            return self.local[name].copy(), b["head"] + self.offset.get(name, Vector())
        g, p = self.world(b["parent"])
        head = p + g @ (b["head"] - self.bones[b["parent"]]["head"]) + self.offset.get(name, Vector())
        return g @ self.local[name], head

    def two_bone_ik(self, upper, lower, end, target, end_rotation, pole, rest_bend=FRONT):
        """Analytic hinge IK. Returns the unreachable distance (0 when the target was met).

        end_rotation is the posed rotation of the end bone, or a function of the solved lower-bone
        rotation. rest_bend is the way the middle joint points in the rest pose.
        """
        b = self.bones
        l1 = (b[lower]["head"] - b[upper]["head"]).length
        l2 = (b[end]["head"] - b[lower]["head"]).length
        gp, _ = self.world(b[upper]["parent"])
        _, hip = self.world(upper)
        line = target - hip
        dist = min(line.length, (l1 + l2) * 0.9995)
        axis = line.normalized()
        a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
        bend = (pole - axis * pole.dot(axis)).normalized()
        knee = hip + axis * a + bend * math.sqrt(max(l1 * l1 - a * a, 0))
        ankle = hip + axis * dist
        rest_u, rest_l = b[lower]["head"] - b[upper]["head"], b[end]["head"] - b[lower]["head"]
        gu = _basis(knee - hip, bend) @ _basis(rest_u, rest_bend).transposed()
        gl = _basis(ankle - knee, bend) @ _basis(rest_l, rest_bend).transposed()
        self.local[upper] = gp.transposed() @ gu
        self.local[lower] = gu.transposed() @ gl
        ge = end_rotation(gl) if callable(end_rotation) else end_rotation
        self.local[end] = gl.transposed() @ ge
        return max(line.length - dist, 0)

    def aim_weapon_arm(self, side, target, blade, pole):
        """Place a hand (arm lengths from the posed shoulder) with the grip axis along `blade`."""
        b = self.bones
        names = [side + n for n in ("UpperArm", "LowerArm", "Hand")]
        length = sum((b[y]["head"] - b[x]["head"]).length for x, y in zip(names, names[1:]))
        _, shoulder = self.world(names[0])
        rest_hand = b[names[2]]["tail"] - b[names[2]]["head"]
        rest_arm = b[names[2]]["head"] - b[names[1]]["head"]

        def hand(g_lower):
            return _basis(blade, g_lower @ rest_arm) @ _basis(FRONT, rest_hand).transposed()

        reach = self.two_bone_ik(*names, shoulder + target * length, hand, pole.normalized(), -FRONT)
        # Share the wrist roll with the forearm: linear skinning collapses if one joint takes all of it.
        q = self.local[names[2]].to_quaternion()
        axis = rest_hand.normalized()
        roll = 2 * math.atan2(Vector((q.x, q.y, q.z)).dot(axis), q.w)
        roll = (roll + math.pi) % (2 * math.pi) - math.pi
        half = Matrix.Rotation(roll * 0.5, 3, rest_arm.normalized())
        self.local[names[1]] = self.local[names[1]] @ half
        self.local[names[2]] = half.transposed() @ self.local[names[2]]
        return reach

    def apply(self, rig, frame=None, previous=None):
        for name, b in self.bones.items():
            if not b["deform"]:
                continue
            pb = rig.pose.bones[name]
            m = pb.bone.matrix_local.to_3x3()
            q = (m.transposed() @ self.local[name] @ m).to_quaternion()
            if previous is not None:
                if name in previous and previous[name].dot(q) < 0:
                    q.negate()
                previous[name] = q.copy()
            pb.rotation_quaternion = q
            moved = name in self.offset
            if moved:
                pb.location = m.transposed() @ self.offset[name]
            if frame is not None:
                pb.keyframe_insert("rotation_quaternion", frame=frame, group=name)
                if moved:
                    pb.keyframe_insert("location", frame=frame, group=name)


def reset(rig):
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = (0, 0, 0)
        pb.scale = (1, 1, 1)
