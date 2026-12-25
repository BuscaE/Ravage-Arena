"""Builds Source/BipedAnim.blend: the runtime skeleton with its controls, the Player as a voxel figure, and one action per
clip of clips/*.py. Then exports it (export_anim.py), so one run brings a change into the game.

  blender --background --factory-startup --python-exit-code 1 --python build_anim.py [-- --only <prefix> --no-save]

Controls (all others follow):
  Pelvis, Torso          turn and move them (Torso only turns)
  Head_ctl               where the head faces; does not follow the torso
  Hand_R_ctl, Hand_L_ctl the fist: -Y runs along the weapon, -X is its edge
  Elbow_R_ctl, ...       what the elbow points at
  Foot_R_ctl, ...        the flat foot on the ground; property "heel" (degrees) rolls it over the ball or the heel
  Pelvis["arc"], ["both"], see animkit.py
Pose markers of an action end its stretches: windup, active window, recovery.
"""
import argparse
import importlib
import math
import os
import pkgutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import animkit as kit  # noqa: E402
import export_anim  # noqa: E402

SOURCE = os.path.join(HERE, "Source", "BipedAnim.blend")
SIDES = (("Right", "R"), ("Left", "L"))


def material(name, rgb):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    linear = [(c / 255 / 12.92 if c / 255 <= 0.04045 else ((c / 255 + 0.055) / 1.055) ** 2.4) for c in rgb]
    m.diffuse_color = (*linear, 1)
    return m


def build_rig(body):
    """Armature in the I-pose. Every control bone lies along +Y with roll 0, so its channels are plain axes."""
    data = bpy.data.armatures.new("Biped")
    rig = bpy.data.objects.new("Biped", data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    at, k = body.kit["at"], body.kit
    middle = Vector((k["size"][0] * k["voxel"] / 2, 0, k["size"][2] * k["voxel"] / 2))
    edit = data.edit_bones

    def place(p):
        return kit.to_blender(p - middle)

    def control(name, p, parent=None, size=0.35):
        b = edit.new(name)
        b.head, b.tail, b.roll = p, p + Vector((0, size, 0)), 0
        b.parent = edit[parent] if parent else None
        b.use_deform = False
        return b

    control("Pelvis", place(at["Pelvis"]))
    control("Torso", place(at["Torso"]), "Pelvis")
    control("Head_ctl", place(at["Head"]))
    ends = {"Neck": at["Head"], "Head": at["Head"] + Vector((0, 1.1, 0))}
    for side, _ in SIDES:
        ends[side + "UpperArm"], ends[side + "Forearm"] = at[side + "Forearm"], k["grips"][side + "Hand"]
        ends[side + "Hand"] = k["grips"][side + "Hand"]
        ends[side + "Thigh"], ends[side + "Shin"] = at[side + "Shin"], at[side + "Foot"]
        ends[side + "Foot"] = at[side + "Foot"] + Vector((0, 0, body.ball))
    for name, parent, p in k["bones"]:
        if name in ("Pelvis", "Torso"):
            continue
        b = edit.new(name)
        b.head, b.tail, b.parent = place(p), place(ends[name]), edit[parent]
    for side, s in SIDES:
        x = kit.SIDE[side]
        control(f"Hand_{s}_ctl", place(at[side + "UpperArm"]), "Torso")
        control(f"Elbow_{s}_ctl", place(at[side + "UpperArm"]), "Torso", 0.15)
        ankle = place(at[side + "Foot"])
        control(f"Foot_{s}_ctl", ankle, None, 0.5)
        flat = ankle * Vector((1, 1, 0))
        control(f"Heel_{s}", flat + Vector((0, body.heel, 0)), f"Foot_{s}_ctl", 0.1)
        control(f"Ball_{s}", flat + Vector((0, body.ball, 0)), f"Heel_{s}", 0.1)
        control(f"Ankle_{s}", ankle, f"Ball_{s}", 0.1)
        control(f"Knee_{s}", place(at[side + "Shin"]) + Vector((0, -2.5, 0)), "Pelvis", 0.1)
        assert x
    bpy.ops.object.mode_set(mode="POSE")
    pose = rig.pose.bones
    for name in ("Pelvis", "Torso", "Head_ctl", "Foot_R_ctl", "Foot_L_ctl"):
        pose[name].rotation_mode = "YXZ"
    pose["Pelvis"]["arc"] = 0.0
    pose["Pelvis"]["both"] = 0.0

    def constrain(bone, kind, target, **options):
        c = pose[bone].constraints.new(kind)
        c.target, c.subtarget = rig, target
        for key, value in options.items():
            setattr(c, key, value)

    # The head's rest axes differ from its control's; "local with offset" would mix them, so world turns are carried over.
    constrain("Head", "CHILD_OF", "Head_ctl", use_location_x=False, use_location_y=False, use_location_z=False,
              use_scale_x=False, use_scale_y=False, use_scale_z=False)
    pose["Head"].constraints[-1].inverse_matrix = (rig.matrix_world @ data.bones["Head_ctl"].matrix_local).inverted()
    for side, s in SIDES:
        constrain(side + "Forearm", "IK", f"Hand_{s}_ctl", chain_count=2, use_stretch=False, pole_target=rig,
                  pole_subtarget=f"Elbow_{s}_ctl", pole_angle=math.radians(90))
        constrain(side + "Shin", "IK", f"Ankle_{s}", chain_count=2, use_stretch=False, pole_target=rig,
                  pole_subtarget=f"Knee_{s}", pole_angle=math.radians(-90))
        constrain(side + "Foot", "CHILD_OF", f"Ankle_{s}", use_location_x=False, use_location_y=False, use_location_z=False,
                  use_scale_x=False, use_scale_y=False, use_scale_z=False)
        pose[side + "Foot"].constraints[-1].inverse_matrix = (rig.matrix_world @ data.bones[f"Ankle_{s}"].matrix_local).inverted()
        foot = pose[f"Foot_{s}_ctl"]
        foot["heel"] = 0.0
        for bone, expression in ((f"Ball_{s}", "max(h, 0) * 0.0174533"), (f"Heel_{s}", "min(h, 0) * 0.0174533")):
            pose[bone].rotation_mode = "XYZ"
            driver = pose[bone].driver_add("rotation_euler", 0).driver
            driver.type = "SCRIPTED"
            v = driver.variables.new()
            v.name = "h"
            v.targets[0].id, v.targets[0].data_path = rig, f'pose.bones["Foot_{s}_ctl"]["heel"]'
            driver.expression = expression
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig, middle


NEAR = ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))


def build_figure(body, rig, middle):
    """The kit's voxels, one mesh per bone."""
    k = body.kit
    v = k["voxel"]
    paints = [material(f"paint{i}", c[:3]) for i, c in enumerate(k["palette"])]
    for number, (name, _, _) in enumerate(k["bones"], 1):
        mine = {c: p for c, (b, p) in k["cells"].items() if b == number}
        verts, faces, slots = [], [], []
        for c, paint in mine.items():
            for d in NEAR:
                if tuple(a + b for a, b in zip(c, d)) in mine:
                    continue
                axis = next(i for i in range(3) if d[i])
                u, w = (axis + 1) % 3, (axis + 2) % 3
                corners = []
                for du, dw in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    p = list(c)
                    p[axis] += d[axis] > 0
                    p[u] += du
                    p[w] += dw
                    corners.append(kit.to_blender(Vector(p) * v - middle))
                if d[axis] < 0:
                    corners.reverse()
                faces.append(range(len(verts), len(verts) + 4))
                verts += corners
                slots.append(paint - 1)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(verts, [], faces)
        for m in paints:
            mesh.materials.append(m)
        mesh.polygons.foreach_set("material_index", slots)
        ob = bpy.data.objects.new("Voxels_" + name, mesh)
        bpy.context.scene.collection.objects.link(ob)
        group = ob.vertex_groups.new(name=name)
        group.add(range(len(verts)), 1, "REPLACE")
        ob.parent = rig
        ob.modifiers.new("Armature", "ARMATURE").object = rig


# --- keys ---------------------------------------------------------------------------------------------------------------

class Writer:
    """Writes the pose keys of one clip into an action."""

    def __init__(self, body, rig, clip):
        self.body, self.clip = body, clip
        self.pose = rig.pose.bones
        self.keys = sorted(clip.keys, key=lambda k: k[0])
        self.last = {}

    def at(self, name, t):
        """Value of an entry at a time, from the keys that hold it."""
        before = [k for k in self.keys if name in k[1] and k[0] <= t + 1e-9]
        after = [k for k in self.keys if name in k[1] and k[0] > t + 1e-9]
        if not before or not after:
            return (before[-1] if before else after[0])[1][name] if before or after else (0, 0, 0)
        (t0, a), (t1, b) = before[-1], after[0]
        u = (t - t0) / (t1 - t0)
        u = u * u * (3 - 2 * u)
        return tuple(x + (y - x) * u for x, y in zip(a[name], b[name]))

    def set(self, bone, path, value, t):
        b = self.pose[bone]
        if path.startswith("["):
            b[path[2:-2]] = float(value)
        else:
            setattr(b, path, value)
        b.keyframe_insert(path, frame=t * kit.FPS, group=bone)

    def spin(self, bone, m, t):
        q = kit.turn_to_blender(m).to_quaternion()
        old = self.last.get(bone)
        if old and old.dot(q) < 0:
            q.negate()
        self.last[bone] = q
        self.set(bone, "rotation_quaternion", q, t)

    @staticmethod
    def euler(yaw, lean, tilt):
        return math.radians(lean), -math.radians(tilt), math.radians(yaw)

    def write(self):
        for t, p in self.keys:
            if "hips" in p:
                right, up, forward = p["hips"]
                self.set("Pelvis", "location", kit.to_blender((right, up, -forward)) * self.body.leg, t)
            for entry, bone in (("hips_r", "Pelvis"), ("chest", "Torso"), ("head", "Head_ctl")):
                if entry in p:
                    self.set(bone, "rotation_euler", self.euler(*p[entry]), t)
            chest = kit.turn(*(a * b for a, b in zip(kit.rad(*self.at("hips_r", t)), (1, -1, -1)))) \
                @ kit.turn(*(a * b for a, b in zip(kit.rad(*self.at("chest", t)), (1, -1, -1))))
            for side, s in SIDES:
                x = kit.SIDE[side]
                if s in p or s + "E" in p or s + "T" in p:
                    out, up, forward = self.at(s, t)
                    hand = Vector((out * x, up, -forward))
                    swivel = math.radians(self.at(s + "E", t)[0])
                    elbow, pole, frame = kit.arm_frame(side, hand, swivel)
                    arm = self.body.arm[side]
                    self.set(f"Hand_{s}_ctl", "location", kit.to_blender(hand) * arm, t)
                    self.set(f"Elbow_{s}_ctl", "location", kit.to_blender(elbow + pole * 0.5) * arm, t)
                    if s + "B" not in p and (s + "T" in p or not any(s + "B" in k[1] for k in self.keys)):
                        twist = math.radians(self.at(s + "T", t)[0]) * x
                        self.spin(f"Hand_{s}_ctl", frame @ Matrix.Rotation(twist, 3, "Z"), t)
                if s + "B" in p:
                    self.spin(f"Hand_{s}_ctl", chest.transposed() @ kit.held(*p[s + "B"]), t)
                if s + "F" in p:
                    out, forward, toe, heel, lift = (*p[s + "F"], 0, 0, 0)[:5]
                    self.set(f"Foot_{s}_ctl", "location", kit.to_blender((out * x, lift, -forward)) * self.body.leg, t)
                    self.set(f"Foot_{s}_ctl", "rotation_euler", (0, 0, math.radians(-toe * x)), t)
                    self.set(f"Foot_{s}_ctl", '["heel"]', heel, t)
            for entry in ("arc", "both"):
                if entry in p:
                    self.set("Pelvis", f'["{entry}"]', p[entry], t)


def write_clip(body, rig, clip):
    action = bpy.data.actions.new(clip.name)
    action.use_fake_user = True
    rig.animation_data_create()
    rig.animation_data.action = action
    for b in rig.pose.bones:  # nothing left over from the clip before
        b.matrix_basis = Matrix()
    Writer(body, rig, clip).write()
    for i, t in enumerate(clip.marks):
        marker = action.pose_markers.new(("Windup", "Active", "Recovery")[i] if len(clip.marks) == 3 else f"End{i + 1}")
        marker.frame = round(t * kit.FPS)
        action[f"mark{i + 1}"] = t  # markers hold whole frames only
    action["marks"] = len(clip.marks)
    action["loop"] = clip.loop
    action["lunge"] = [float(x) for x in clip.lunge]
    for key, value in clip.info.items():
        action["info_" + key] = float(value)
    action.use_frame_range = True
    action.frame_start, action.frame_end = 0, clip.marks[-1] * kit.FPS
    action.use_cyclic = clip.loop


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="", help="build and export only this set (Longsword, Move, ...)")
    ap.add_argument("--no-save", action="store_true")
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = kit.FPS
    body = kit.Body(kit.read_kit("Player"))
    rig, middle = build_rig(body)
    build_figure(body, rig, middle)
    import clips
    count = 0
    for info in pkgutil.iter_modules(clips.__path__):
        module = importlib.import_module("clips." + info.name)
        for clip in getattr(module, "CLIPS", ()):
            if args.only in ("", clip.name.split("_")[0]):
                write_clip(body, rig, clip)
                count += 1
    export_anim.export(body, rig, args.only)
    if not args.no_save and not args.only:
        os.makedirs(os.path.dirname(SOURCE), exist_ok=True)
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=SOURCE, compress=True)
    print(f"BUILD_OK {count} clips")


if __name__ == "__main__":
    main()
