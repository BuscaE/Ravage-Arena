"""Player: the skeleton, proportions and trunk of the BaseHumanoid species (Framework/Species/player.json), with
limbs, head and clothing modelled as blocks, exported as a voxel kit.

  blender --background --factory-startup --python-exit-code 1 --python build_player.py
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
FRAMEWORK = os.path.normpath(os.path.join(HERE, "..", "..", "..", "Framework"))
sys.dont_write_bytecode = True
sys.path.insert(0, FRAMEWORK)

import bpy  # noqa: E402
import export_kit  # noqa: E402
from charkit import build, species, voxparts  # noqa: E402

LOOK = {
    "MAT_Skin": ((214, 160, 122), "SmoothPlastic"),
    "MAT_Hair": ((74, 46, 34), "SmoothPlastic"),
    "MAT_Eye": ((28, 34, 48), "SmoothPlastic"),
    "MAT_Suit": ((44, 70, 112), "Fabric"),
    "MAT_Panel": ((168, 178, 192), "Metal"),
    "MAT_Gear": ((112, 72, 44), "Fabric"),
}


def outfit(rig):
    """Parts the ring builder cannot make, in cells (see charkit/voxparts.py), modelled in the I-pose."""
    p = voxparts.Builder.on("Player", rig)
    for name, key in (("skin", "MAT_Skin"), ("hair", "MAT_Hair"), ("eye", "MAT_Eye"), ("coat", "MAT_Suit"),
                      ("steel", "MAT_Panel"), ("leather", "MAT_Gear")):
        p.paint(name, *LOOK[key])
    p.paint("gold", (222, 172, 66), "Metal")
    p.paint("scarf", (178, 46, 52), "Fabric")
    cols = voxparts.cols

    both = dict(mirror=True)

    # Arms are blocks on the species skeleton: a smooth mesh leaves stray voxels at this size, and hands that
    # hold weapons must be solid fists around the grip.
    p.box((5.5, 8.5), (-2, 2), (17, 23), "LeftUpperArm", "coat", layer=1, **both)
    p.box((5.5, 8.5), (-2, 2), (14, 17), "LeftForearm", "leather", layer=1, **both)
    p.box((5.5, 8.5), (-2, 2), (10, 14), "LeftHand", "leather", layer=1, **both)
    p.box((5.5, 9.5), (-2, 2), (21, 23), "LeftUpperArm", "steel", layer=3, **both)
    p.box((5.5, 8.5), (-2, 2), (23, 24), "LeftUpperArm", "steel", layer=3, **both)
    p.box((5.5, 9.5), (-2, 2), (20, 21), "LeftUpperArm", "gold", layer=3, **both)

    # Legs and boots.
    p.box((0.5, 3.5), (-2, 2), (8, 14), "LeftThigh", "coat", layer=1, **both)
    p.box((0.5, 3.5), (-2, 2), (2, 8), "LeftShin", "coat", layer=1, **both)
    p.box((0.5, 3.5), (-3, -2), (7, 9), "LeftShin", "steel", layer=2, **both)
    p.box((0.5, 3.5), (-2, 2), (2, 6), "LeftShin", "leather", layer=2, **both)
    p.box((0.5, 3.5), (-2, 2), (5, 6), "LeftShin", "gold", layer=3, **both)
    p.box((0.5, 3.5), (-4, 2), (0, 2), "LeftFoot", "leather", layer=2, **both)

    # Trunk: a yoke to the shoulders, a full waist, breastplate, belt.
    p.box((2.5, 5.5), (-2, 2), (20, 23), "Torso", "coat", **both)
    p.box(cols(-4, 4), (-3, 3), (18, 23), "Torso", "coat")
    p.box(cols(-3, 3), (-3, 3), (16, 18), "Torso", "coat")
    p.box(cols(-4, 4), (-4, -3), (18, 22), "Torso", "steel", layer=1)
    p.decal(cols(0), (-4, -3), (18, 20), "gold")
    for k in (1, 2):
        p.decal(cols(k), (-4, -3), (18 + k, 20 + k), "gold", mirror=True)
    p.decal(cols(-5, 5), (2, 6), (16, 22), "coat", "Torso")
    p.box(cols(-3, 3), (-3, 3), (22, 23), "Torso", "scarf", layer=2)
    p.box(cols(-4, 4), (-3, 3), (14, 16), "Pelvis", "leather", layer=2)
    p.box(cols(-1, 1), (-4, -3), (14, 16), "Pelvis", "gold", layer=3)
    # Split coat tails follow the legs.
    p.box((0.5, 4.5), (2, 3), (9, 14), "LeftThigh", "coat", layer=2, **both)
    p.box((0.5, 4.5), (2, 3), (9, 10), "LeftThigh", "gold", layer=3, **both)

    # Neck, head, face and hair.
    p.box(cols(-1, 1), (-2, 1), (23, 24), "Neck", "skin", layer=4)
    p.box(cols(-2, 2), (-3, 3), (24, 29), "Head", "skin", layer=2)
    p.box(cols(-2, 2), (-3, 3), (29, 30), "Head", "hair", layer=3)
    p.box(cols(-2, 2), (2, 3), (25, 29), "Head", "hair", layer=3)
    p.decal(cols(2), (0, 3), (27, 29), "hair", "Head", mirror=True)
    p.decal(cols(1), (-3, -2), (26, 27), "eye", "Head", mirror=True)
    p.decal(cols(1, 2), (-3, -2), (27, 28), "hair", "Head", mirror=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    scene = bpy.context.scene
    scene.unit_settings.system = "NONE"
    spec = species.load(os.path.join(FRAMEWORK, "Species", "player.json"))
    ctx = build.build(spec)
    for mat in ctx["mesh"].data.materials:
        rgb, roblox = LOOK[mat.name]
        mat["srgb"], mat["roblox"] = list(rgb), roblox
    scene["kit_name"], scene["kit_budget"] = "Player", 1600
    scene["kit_flesh"] = [255, 92, 36]
    scene["kit_spread_arm"], scene["kit_spread_leg"] = 0.6, 0.1
    scene["kit_hide"] = " ".join(["Neck", "Head"] + [side + bone for side in ("Left", "Right") for bone in
                                  ("UpperArm", "Forearm", "Hand", "Thigh", "Shin", "Foot")])
    outfit(ctx["rig"])
    path = os.path.join(HERE, "Player.blend")
    bpy.ops.wm.save_as_mainfile(filepath=path, compress=True)
    report = os.path.join(HERE, "..", "Documentation", "Kit_Report.json")
    export_kit.export(report_path=report)


main()
