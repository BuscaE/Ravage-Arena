"""Pictures of a skin or a weapon look as the game shows it: read from the generated modules, in the poses of the game's own animation.

  . <toolchain>/env.sh; ./blender.sh dressviews.py -- --out <folder or .jpg> [--views camera,turn,far,line,cut] Player+IronVanguard:Longsword[+Daybreak]

camera  what its owner sees for the whole match: the game's camera behind the left shoulder, standing, running, on guard, striking
turn    from the front, the side, behind and behind above, standing
front   what others see and pay for: from 8 studs on guard and running, at the angle and in the size of a tile in the shop
nod     numbers: how deep what stands on trunk and shoulders gets into the head and its ornaments, over the scenes that bend the neck
far     as others see it from 40 studs, from the front and from behind, beside the plain body with the plain weapon
line    beside all opponents, front and back
cut     what is left of it after typical losses, as an arm, a leg, the head, blows on crest, shoulder, back and breast; beside it what came off, its glow gone dark
kick    a kick from behind and from the side, begun, at its longest and drawn back: what hangs on a leg moves most there
outline every skin and every opponent in black from behind, as from 30 studs, and how far apart the outlines of the closest ones are
hilt    a weapon alone: both flats, the edge, hilt and point near by
guards  numbers: how much of the own blade and of an opponent at 8 studs guard, grip and pommel hide, for the plain weapon and all its looks
arms    the weapon and all its looks in black, flat and on edge, four times as large as from 30 studs, and how far apart their handles are
hides   no picture: how much of the own blade and of an opponent the ornaments take from the player's view, beyond what the body hides anyway

--quick, for drafts: coarse pictures, and the poses of the last run with --quick (kept in the temporary folder; delete them when the animation changed).
A .jpg takes all views on one sheet, a folder a .png for each. It needs LUNE, because the poses are played by the game's modules. Always the software
renderer (charkit/soft.py), with the light of an arena: --arena Colosseum (default), Underground, Nexus, Wasteland.
"""
import argparse
import hashlib
import math
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path[:0] = [HERE, os.path.normpath(os.path.join(HERE, "..", "Animation", "preview")), os.path.normpath(os.path.join(HERE, "..", "Arena"))]
os.environ["REVIEW"] = "fast"

import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402
import measure_wounds  # noqa: E402
import moods  # noqa: E402
import preview  # noqa: E402
import render_kit  # noqa: E402
import scenes  # noqa: E402
import stance  # noqa: E402
from charkit import render, soft  # noqa: E402

SWAP4 = stance.SWAP.to_4x4()
BEHIND, ABOVE, ASIDE, DOWN, FIELD = 11.0, 6.7, -1.75, 20, 70  # VoxelNet/Shoulder: studs behind, up, to the right; degrees
EYE = Vector((-ASIDE, BEHIND * math.cos(math.radians(DOWN)), ABOVE + BEHIND * math.sin(math.radians(DOWN))))
OPPONENTS = ("Raider:Katana", "Gladiator:Gladius", "Assassin:TwinBlades*2", "Sentinel:Spear", "Champion:Longsword", "Executioner:Cleaver", "Brute:Hammer")
QUICK = "--quick" in sys.argv
NOD = ("idle", "run", "chop", "rise", "smash", "airslash", "guard_longsword", "flinch_front", "flinch_back", "hit_front", "hit_back", "down_front", "down_back", "death_front",
       "death_back", "land")  # the scenes that bend the neck and the trunk most: each takes a while
RUN, GUARD, BLOW = {"z": 12}, "GuardUp", {"Longsword": "Slash", "Katana": "Kesa", "Hammer": "Swing"}


def shine(rgb):
    """Neon as it comes out on the screen in Roblox, which is not the colour in the file. The renderer takes what glows 1.4 times."""
    linear = (((c + 0.055) / 1.055) ** 2.4 if c > 0.04045 else c / 12.92 for c in measure_wounds.neon(rgb))
    return tuple(255 * (1.055 * (c / 1.4) ** (1 / 2.4) - 0.055 if c > 0.0044 else c / 1.4 * 12.92) for c in linear)


render_kit.SHINE = shine


def poses(kit, weapon, moments):
    """[{bone name: matrix, "grip": matrix}] in the axes of the game, one for each (events, seconds)."""
    out, kept = [], os.path.join(tempfile.gettempdir(), "dressviews_poses")
    for i, (events, at) in enumerate(moments):
        dump = os.path.join(kept, hashlib.md5(repr((kit, weapon, events, at)).encode()).hexdigest() + ".txt")
        if not (QUICK and os.path.exists(dump)):
            fresh = preview.play(scenes.Scene(f"dress{i}", weapon, events, at - 0.05, at, 2), kit, tempfile.gettempdir(), tag=str(os.getpid()))
            os.makedirs(kept, exist_ok=True)
            os.replace(fresh, dump)
        out.append(played(dump)[-1])
    return out


def played(dump):
    """All moments that a dump of preview.play has."""
    out = []
    for line in open(dump, encoding="utf-8"):
        kind, *rest = line.split() or ("",)
        if kind == "S":
            out.append({"bones": {}, "at": float(rest[0])})
        elif kind in "GWB" and kind and out:
            bone = int(rest.pop(0)) if kind == "B" else kind
            x, y, z, *r = (float(v) for v in rest)
            m = Matrix((r[0:3], r[3:6], r[6:9])).to_4x4()
            m.translation = (x, y, z)
            out[-1]["bones"][bone] = m
    for moment in out:
        ground = moment["bones"].pop("G").inverted()
        moment["grip"] = ground @ moment["bones"].pop("W")
        moment["bones"] = {b: ground @ m for b, m in moment["bones"].items()}
    return out


def dressed(who):
    """The kit of "Player+IronVanguard", with its ornaments."""
    name, _, skin = who.partition("+")
    kit = render_kit.read_kit(os.path.join(stance.CORE, "Kits", name + ".luau"))
    return stance.wear(kit, skin) if skin else kit


def actor(kit, weapon, moment, at=Matrix(), gone=None, blow=()):
    """Stands it in a moment of the animation. gone: bones that were cut off. blow: cells that were struck out; what lay on them falls."""
    s, (sx, _, sz) = kit["voxel"], kit["size"]
    middle = Matrix.Translation((-sx / 2 * s, sz / 2 * s, 0))
    cells = {c: v for c, v in kit["cells"].items() if kit["bones"][v[0] - 1] not in (gone or ()) and c not in blow}
    world, made = {}, []
    for number, name in enumerate(kit["bones"], 1):
        if name in (gone or ()) or number not in moment["bones"]:
            continue
        world[name] = at @ SWAP4 @ moment["bones"][number] @ SWAP4 @ middle
        ob = body(kit, cells, number, name)
        ob.matrix_world = world[name]
        made.append(ob)
    made += stance.dress_objects(kit, world, set(kit["cells"]) - set(cells))
    if weapon:
        made += stance.weapon_objects(weapon, at @ SWAP4 @ moment["grip"] @ SWAP4)
    return made


def body(kit, cells, number, name):
    """The faces of one bone; where a cell is gone the flesh glows."""
    mine = {c: v for c, v in cells.items() if v[0] == number}
    lost = {c for c in kit["cells"] if c not in cells}
    part = {**kit, "cells": {**mine, **{c: (0, 0) for c in lost}}, "bones": kit["bones"]}
    # kit_object paints a face Neon where its neighbour is a cell that is hidden: the lost ones carry a bone of their own.
    part["bones"] = [*kit["bones"], "Lost"]
    part["cells"] = {**mine, **{c: (len(part["bones"]), 1) for c in lost}}
    return render_kit.kit_object(part, name, hide=("Lost",), ember=True)


def look(eye, way, width, height, path, field=FIELD, scale=None, window=None):
    cam = bpy.context.scene.camera
    data = cam.data
    if scale:
        data.type, data.sensor_fit, data.ortho_scale = "ORTHO", "AUTO", scale
    else:
        data.type, data.sensor_fit, data.angle = "PERSP", "VERTICAL", math.radians(field)
    cam.location = eye
    cam.rotation_euler = Vector(way).to_track_quat("-Z", "Y").to_euler()
    bpy.context.view_layer.update()
    soft.render(path, width, height, window)


def clear(objects):
    for ob in objects:
        mesh = ob.data
        bpy.data.objects.remove(ob)
        bpy.data.meshes.remove(mesh)


def camera(fighter, weapon, kit, shot):
    """The game's camera. The middle of the screen, as large as on one 1080 high."""
    name = weapon.partition("+")[0] if weapon else None
    blow = BLOW.get(name or "", "Slash")
    moments = [([], 1.0), ([(0, "Move", None, RUN)], 1.3), ([(0, GUARD, "Left")], 0.6), ([(0.1, "Attack", blow)], 0.4)]
    for i, moment in enumerate(poses(fighter, name, moments if name else moments[:2])):
        made = actor(kit, weapon, moment)
        tilt = math.radians(DOWN)
        way = Vector((0, -math.cos(tilt), -math.sin(tilt)))  # it looks along -Z of the game: -Y here
        look(Vector((-ASIDE, 0, ABOVE)) - way * BEHIND, way, 700, 640, shot(f"camera{i}"), window=(1080, 1080, 320, 69))
        clear(made)


def tree(objects):
    points, faces = [], []
    for ob in objects:
        at = len(points)
        points += [ob.matrix_world @ v.co for v in ob.data.vertices]
        faces += [[at + i for i in p.vertices] for p in ob.data.polygons]
    return BVHTree.FromPolygons(points, faces)


def hides(fighter, weapon, kit, shot):
    name, eye, todo = weapon.partition("+")[0], EYE, stages(weapon.partition("+")[0])
    marks = [Vector((x, 0, -0.8 - 0.1 * i)) for i in range(31) for x in (-0.2, 0, 0.2)]
    for (label, _, _), moment in zip(todo, poses(fighter, name, [(e, t) for _, e, t in todo]), strict=True):
        made = actor(kit, None, moment)
        body, worn = (tree([o for o in made if o.name.startswith("Dress") == w]) for w in (False, True))
        single = [(o.name[5:].partition(".")[0], tree([o])) for o in made if o.name.startswith("Dress")]
        clouds = {"blade": [stance.SWAP @ (moment["grip"] @ m) for m in marks]}
        for ahead in (8, 16, 32):
            clouds[f"opponent at {ahead}"] = opponent(ahead)
        line = []
        for what, points in clouds.items():
            by, whose = [0, 0], {}
            for p in points:
                way = p - eye
                hit = [t.ray_cast(eye, way.normalized(), way.length - 0.05)[0] is not None for t in (body, worn)]
                by[0] += hit[0]
                by[1] += hit[1] and not hit[0]
                if hit[1] and not hit[0] and ("blade" in what or what.endswith(" 8")):
                    for one, t in single:
                        if t.ray_cast(eye, way.normalized(), way.length - 0.05)[0] is not None:
                            whose[one] = whose.get(one, 0) + 1
            most = ", ".join(f"{one} {100 * n / len(points):.0f}" for one, n in sorted(whose.items(), key=lambda w: -w[1])[:4])
            line.append(f"{what}: body {100 * by[0] / len(points):.0f} %, ornaments {100 * by[1] / len(points):.0f} %" + (f" ({most})" if most else ""))
        print(f"HIDES {label:12} " + "; ".join(line))
        clear(made)


STUD = 52  # pixels; from 30 studs a screen 1080 high shows a stud with 26: the sheet is twice as large


def mask(objects, azimuth, width=7.6, height=7.3):
    """What a figure at the origin covers, seen from there at the height of its chest: rows from below."""
    a, w, h = math.radians(azimuth), round(width * STUD), round(height * STUD)
    eye, right = Vector((math.sin(a), -math.cos(a), 0)) * 30 + Vector((0, 0, 4)), Vector((math.cos(a), math.sin(a), 0))
    way, polygons = -Vector((math.sin(a), -math.cos(a), 0)), []
    for ob in objects:
        q = [ob.matrix_world @ v.co - eye for v in ob.data.vertices]
        q = [(p @ right, p.z, p @ way) for p in q]
        spots = [(w / 2 + x * 30 / d * STUD, (z * 30 / d + 4 + 0.3) * STUD, 1 / d) for x, z, d in q]
        polygons += [np.array([spots[i] for i in p.vertices]) for p in ob.data.polygons]
    return soft._raster(polygons, w, h)[0] >= 0


def outline(fighter, weapon, kit, shot):
    """Both sides stand without weapons and in the pose in which they wait."""
    skins = sorted(f[:-5] for f in os.listdir(os.path.join(stance.CORE, "Looks")) if f.endswith(".luau") and f != "Sample.luau")
    figures = {fighter: fighter, **{n: f"{fighter}+{n}" for n in skins}}
    [moment] = poses(fighter, "Longsword", [([], 1.0)])
    cast = {}
    for name, who in figures.items():
        cast[name] = actor(dressed(who), None, moment)
    for other in OPPONENTS:
        who, _, arm = other.partition(":")
        [stood] = poses(who, arm.replace("*2", ""), [([], 1.0)])
        cast[who] = actor(dressed(who), None, stood)
    behind = {name: mask(made, 180) for name, made in cast.items()}
    aside = {name: mask(made, 145) for name, made in cast.items()}
    for made in cast.values():
        clear(made)
    # All skins share a body and its pose, so the whole figure tells little about two of them: also only what is above the plain body's chin.
    chin = [int(np.nonzero(m[fighter].any(1))[0].max() - 1.2 * STUD) for m in (behind, aside)]
    names, close = list(cast), []
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            if a in skins or b in skins:
                share = [(m[a] ^ m[b]).sum() / (m[a] | m[b]).sum() for m in (behind, aside)]
                above = [(m[a][c:] ^ m[b][c:]).sum() / (m[a][c:] | m[b][c:]).sum() for m, c in zip((behind, aside), chin)]
                close.append((sum(share) / 2, sum(above) / 2, a, b))
    first = sorted(close)[:12]
    for share, above, a, b in first + [c for c in sorted(close, key=lambda c: c[1])[:12] if c not in first]:
        print(f"OUTLINE {a} and {b} differ in {100 * share:.0f} % of what they cover, above the chin in {100 * above:.0f} %")
    rows = [np.concatenate([m[n] for n in names[i:i + 7]] + [np.zeros_like(behind[names[0]])] * max(0, 7 - len(names[i:i + 7])), axis=1)
            for i in range(0, len(names), 7) for m in (behind, aside)]
    sheet = np.concatenate(rows[::-1], axis=0)
    out = bpy.data.images.new("outlines", sheet.shape[1], sheet.shape[0])
    out.pixels.foreach_set(np.dstack([np.where(sheet, 0.02, 0.62)] * 3 + [np.ones(sheet.shape)]).astype(np.float32).ravel())
    out.filepath_raw, out.file_format = shot("line_outline"), "PNG"
    out.save()
    print("OUTLINE from the left:", ", ".join(names))


def turned(fighter, weapon, kit, shot):
    [moment] = poses(fighter, weapon.partition("+")[0] if weapon else None, [([], 1.0)])
    made = actor(kit, weapon, moment)
    for name, azimuth, up in (("front", 25, 8), ("side", 90, 8), ("behind", 200, 8), ("above", 165, 35)):
        a, e = math.radians(azimuth), math.radians(up)
        way = -Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))
        look(Vector((0, 0, 3.4)) - way * 40, way, 520, 640, shot("turn_" + name), scale=9.2)
    clear(made)


def nod(fighter, weapon, kit, shot):
    """How deep what stands on the trunk gets into the head and into what stands on it, in cells, over the scenes that bend the neck."""
    own = [scenes.ALL[name] for name in NOD]
    cells, bones = kit["voxel"], {b: i for i, b in enumerate(kit["bones"], 1)}
    head = [c for c, (b, _) in kit["cells"].items() if b == bones["Head"]]
    low, high = [min(c[i] for c in head) for i in range(3)], [max(c[i] for c in head) + 1 for i in range(3)]

    def frame(d):
        m = Matrix((d["cf"][3:6], d["cf"][6:9], d["cf"][9:12])).to_4x4()
        m.translation = d["cf"][:3]
        return m
    points = [(d["name"], [frame(d) @ Vector([(k / 6 - 0.5) * v for k, v in zip(at, d["size"])]) for at in ((i, j, k) for i in range(7) for j in range(7) for k in range(7))])
              for d in kit["dress"] if d["bone"] in ("Torso", "LeftUpperArm", "RightUpperArm")]
    boxes = [(d["name"], frame(d).inverted(), [v / 2 for v in d["size"]]) for d in kit["dress"] if d["bone"] == "Head"]
    of = {d["name"]: bones[d["bone"]] for d in kit["dress"]}
    worst = {}
    for scene in own:
        for moment in played(preview.play(scene, fighter, tempfile.gettempdir(), tag="nod" + str(os.getpid()))):
            if bones["Head"] not in moment["bones"]:
                continue
            into = moment["bones"][bones["Head"]].inverted()
            for name, own_points in points:
                if of[name] not in moment["bones"]:
                    continue
                way = into @ moment["bones"][of[name]]
                for p in own_points:
                    q = way @ p
                    c = [v / cells for v in q]
                    deep, what = min(min(c[i] - low[i], high[i] - c[i]) for i in range(3)), "Head"
                    for other, back, half in boxes:
                        b = back @ q
                        d = min(h - abs(v) for h, v in zip(half, b)) / cells
                        if d > deep:
                            deep, what = d, other
                    if deep > worst.get((name, what), (0,))[0]:
                        worst[name, what] = (deep, scene.name, moment["at"])
    for (name, what), (deep, scene, at) in sorted(worst.items(), key=lambda w: -w[1][0])[:14]:
        print(f"NOD {name} gets {deep:.2f} cells into {what}, in {scene} at {at:.2f}")
    print(f"NOD of {len(own)} scenes; nothing else touches the head")


def front(fighter, weapon, kit, shot):
    ready, run = poses(fighter, weapon.partition("+")[0] if weapon else None, [([], 1.0), ([(0, "Move", None, RUN)], 1.3)])
    for name, moment, azimuth, away, wide, high in (("near", ready, 0, 8, 620, 640), ("near_side", ready, -32, 8, 620, 640), ("run", run, -18, 8, 620, 640), ("tile", ready, -20, 12.4, 400, 440)):
        made = actor(kit, weapon, moment)
        a, e = math.radians(azimuth), math.radians(6)
        way = -Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))
        look(Vector((0, 0, 3.2)) - way * away, way, wide, high, shot("front_" + name), field=48 if name != "tile" else 40)
        clear(made)


def kick(fighter, weapon, kit, shot):
    for i, moment in enumerate(poses(fighter, weapon.partition("+")[0] if weapon else None, [([(0.1, "Attack", "Kick")], t) for t in (0.3, 0.45, 0.7)])):
        made = actor(kit, weapon, moment)
        for name, azimuth, up in (("behind", 195, 20), ("side", 270, 8)):
            a, e = math.radians(azimuth), math.radians(up)
            way = -Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))
            look(Vector((0, 0, 3.2)) - way * 40, way, 400, 480, shot(f"kick_{name}{i}"), scale=9.2)
        clear(made)


def far(fighter, weapon, kit, shot):
    [moment] = poses(fighter, weapon.partition("+")[0] if weapon else None, [([], 1.0)])
    plain = dressed(fighter)
    for name, spin in (("front", math.radians(20)), ("back", math.radians(200))):
        made = []
        for k, (dress, arm) in enumerate(((kit, weapon), (plain, weapon and weapon.partition("+")[0]))):
            made += actor(dress, arm, moment, Matrix.Translation((4 - 8 * k, 0, 0)) @ Matrix.Rotation(spin, 4, "Z"))
        way = Vector((0, 1, -0.12)).normalized()
        look(Vector((0, 0, 3)) - way * 40, way, 780, 300, shot("far_" + name), window=(1920, 1080, 570, 390))
        clear(made)


def line(fighter, weapon, kit, shot):
    [moment] = poses(fighter, weapon.partition("+")[0] if weapon else None, [([], 1.0)])
    for name, spin in (("front", 25), ("back", 205)):
        turn, made = Matrix.Rotation(math.radians(spin), 4, "Z"), []
        made += actor(kit, weapon, moment, turn)
        for i, other in enumerate(OPPONENTS, 1):
            who, _, arm = other.partition(":")
            _, new = stance.stand(os.path.join(stance.CORE, "Kits", who + ".luau"), arm.replace("*2", ""), arm.endswith("*2"))
            for ob in new:
                ob.matrix_world = Matrix.Translation((-6.6 * i, 0, 0)) @ turn @ ob.matrix_world
            made += new
        way = Vector((0, 1, -0.14)).normalized()
        look(Vector((-6.6 * len(OPPONENTS) / 2, 0, 3.6)) - way * 60, way, 1560, 330, shot("line_" + name), scale=6.6 * (len(OPPONENTS) + 1) + 1)
        clear(made)


LOSSES = (  # what is off, and where a blow went in: middle in cells, radius
    ("arm", ("RightForearm", "RightHand"), ()), ("leg", ("LeftShin", "LeftFoot"), (((3, 22.5, 6), 2.1),)), ("crest", (), (((10.5, 30, 3.5), 1.6),)),
    ("back", ("Head",), (((11.5, 18.5, 7), 2.2), ((7.3, 11, 6.5), 1.4))), ("breast", (), (((6.5, 18, 0), 2.0), ((12.5, 21.5, 0.5), 1.5), ((11, 13, 2), 1.6))),
)


COLD = (46, 45, 50, "Slate")  # what glowed on a skin, on whatever has come off


def cut(fighter, weapon, kit, shot):
    dark = {**kit, "dress": [{**d, "look": COLD} if d["look"][3] == "Neon" else d for d in kit.get("dress", ())]}
    [moment] = poses(fighter, weapon.partition("+")[0] if weapon else None, [([], 1.0)])
    for name, gone, blows in LOSSES:
        struck = {c for c in kit["cells"] for m, r in blows if sum((a + 0.5 - b) ** 2 for a, b in zip(c, m)) < r * r}
        made = actor(kit, None if name == "arm" else weapon, moment, gone=gone, blow=struck)
        a, e = math.radians({"back": 205, "breast": -20}.get(name, 160)), math.radians(8 if name == "breast" else 20)
        if gone:
            aside = Vector((math.cos(a), math.sin(a), 0)) * (1.5 if "Right" in gone[0] else -1.7 if "Left" in gone[0] else -2.4)
            made += actor(dark, None, moment, at=Matrix.Translation(aside - Vector((0, 0, 0.6))), gone=[b for b in kit["bones"] if b not in gone])
        way = -Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))
        look(Vector((0, 0, 3.4)) - way * 40, way, 520, 640, shot("cut_" + name), scale=8.6)
        clear(made)


def hilt(weapon, shot):
    made = stance.weapon_objects(weapon, Matrix())
    points = [ob.matrix_world @ v.co for ob in made for v in ob.data.vertices]
    low, high = (Vector([f(p[i] for p in points) for i in range(3)]) for f in (min, max))
    middle, long = (low + high) / 2, high.y - low.y
    turns = Matrix.Rotation(math.radians(90), 4, "Z")  # the point to the right
    for ob in made:
        ob.matrix_world = turns @ Matrix.Translation(-middle) @ ob.matrix_world
    look(Vector((0, 0, 40)), (0, 0.0001, -1), 1560, max(660, round(1560 * (high.x - low.x) / long)), shot("hilt_flat"), scale=long * 1.06)
    look(Vector((0, -40, 0)), (0, 1, 0), 1560, max(200, round(1560 * (high.z - low.z) / long)), shot("hilt_edge"), scale=long * 1.06)
    grip = turns @ Vector((0, -middle.y - 0.45, -middle.z))
    for name, at, wide in (("near", grip, 2.6), ("blade", Vector((long * 0.12, 0, 0)), 2.6), ("point", Vector((long / 2 - 0.9, 0, 0)), max(2.6, 1.15 * (high.x - low.x)))):
        way = Vector((0.25, 0.5, -0.85)).normalized()
        look(at - way * 40, way, 520, 460, shot("hilt_" + name), scale=wide)
    clear(made)


def armoury(weapon):
    """Its name as the game knows it and with every look it has; its hit boxes, and the z at which blade or head begins."""
    sys.path.insert(0, os.path.join(HERE, "..", "Weapons"))
    import export_weapon  # noqa: PLC0415

    folder, boxes = os.path.join(stance.CORE, "WeaponLooks"), export_weapon.hit_boxes(weapon)
    looks = [f[:-5] for f in sorted(os.listdir(folder)) if f.endswith(".luau") and not f.startswith("Sample")
             and f'weapon = "{weapon}"' in open(os.path.join(folder, f), encoding="utf-8").read()]
    return (weapon, *looks), boxes, export_weapon.blade_begins(boxes)


def stages(name):
    """(label, events, seconds): what a player does most, and the usual blow."""
    blow = BLOW.get(name, "Slash")
    return [("standing", [], 1.0), ("running", [(0, "Move", None, RUN)], 1.3), ("guard left", [(0, GUARD, "Left")], 0.6),
            ("guard right", [(0, GUARD, "Right")], 0.6), ("guard high", [(0, GUARD, "High")], 0.6),
            *((f"{blow} {t:.2f}", [(0, "Attack", blow)], t) for t in (0.1, 0.2, 0.3, 0.4, 0.5))]


def opponent(ahead):
    """Points of somebody straight ahead, as wide and high as a player."""
    return [Vector((0.2 * i - 1.5, -ahead, 0.25 * j)) for i in range(16) for j in range(1, 24)]


def guards(fighter, weapon, kit, shot):
    """What guard, grip and end hide of the own blade or head and of an opponent, and what the whole weapon hides of the opponent. Only what the
    body does not hide anyway. Whether it is blade or hand is told by the place where the line of sight goes in."""
    weapon = weapon.partition("+")[0]
    names, boxes, begin = armoury(weapon)
    marks = [place @ Vector([(t - 0.5) * s for s, t in zip(size, (i / 4, 0.5, k / 12))]) for size, place in boxes for i in range(5) for k in range(13)]
    hand = begin + (0.4 if max(m.z for m in marks) > begin + 1 else 0)  # a head also reaches a little towards the hand
    marks = [m for m in marks if m.z <= begin]
    todo = stages(weapon)
    most = {name: [0, 0, 0] for name in names}
    for (label, _, _), moment in zip(todo, poses(fighter, weapon, [(e, t) for _, e, t in todo]), strict=True):
        made, line = actor(kit, None, moment), []
        body, space = tree(made), SWAP4 @ moment["grip"] @ SWAP4
        home = space.inverted()
        blade, other = ([p for p in points if body.ray_cast(EYE, (p - EYE).normalized(), (p - EYE).length - 0.05)[0] is None]
                        for points in ([stance.SWAP @ (moment["grip"] @ m) for m in marks], opponent(8)))
        for name in names:
            parts = stance.weapon_objects(weapon if name == weapon else f"{weapon}+{name}", space)
            whole = tree(parts)

            def hidden(p, by_hand):
                way, at = (p - EYE).normalized(), EYE
                while (p - at).length > 0.05:
                    spot = whole.ray_cast(at, way, (p - at).length - 0.05)[0]
                    if spot is None:
                        return False
                    if not by_hand or (stance.SWAP @ (home @ spot)).z > hand:
                        return True
                    at = spot + way * 0.002
                return False
            share = [100 * sum(hidden(p, True) for p in blade) / len(marks), *(100 * sum(hidden(p, h) for p in other) / len(opponent(8)) for h in (True, False))]
            most[name] = [max(m, s) for m, s in zip(most[name], share)]
            line.append(f"{name} " + "/".join(f"{s:.0f}" for s in share))
            clear(parts)
        print(f"GUARDS {label:12} hand hides own blade / opponent at 8 / whole weapon hides opponent, %: " + "; ".join(line))
        clear(made)
    print("GUARDS most         " + "; ".join(f"{n} " + "/".join(f"{s:.0f}" for s in share) for n, share in most.items()))


def arms(weapon, shot):
    weapon, fine = weapon.partition("+")[0], 2 * STUD
    names, _, begin = armoury(weapon)
    low, high, wide = (-4.7, 2.5, 3.9) if weapon == "Hammer" else (-4.7, 1.9, 2.9)
    drawn = {}
    for name in names:
        made = stance.weapon_objects(weapon if name == weapon else f"{weapon}+{name}", Matrix())
        views = []
        for axis, room in ((0, wide), (2, 1.3)):  # the flat side, the edge; along the weapon runs Y
            polygons = []
            for ob in made:
                spots = [ob.matrix_world @ v.co for v in ob.data.vertices]
                polygons += [np.array([((high - spots[i].y) * fine, (room / 2 + spots[i][axis]) * fine, 1.0) for i in p.vertices]) for p in ob.data.polygons]
            views.append(soft._raster(polygons, round((high - low) * fine), round(room * fine))[0] >= 0)
        drawn[name] = views
        clear(made)
    hand = round((high - begin) * fine)
    for i, a in enumerate(names):
        for b in names[i + 1:]:
            p, q = drawn[a][0][:, :hand], drawn[b][0][:, :hand]
            p2, q2 = drawn[a][0][:, hand:], drawn[b][0][:, hand:]
            print(f"ARMS {a} and {b}: handle and guard differ in {100 * (p ^ q).sum() / (p | q).sum():.0f} % of what they cover, blade or head in {100 * (p2 ^ q2).sum() / (p2 | q2).sum():.0f} %")
    plain = drawn[weapon][0]
    for name in names[1:]:
        flat = drawn[name][0]
        print(f"ARMS {name} covers {100 * flat[:, hand:].sum() / plain[:, hand:].sum():.0f} % of what the plain blade or head covers, all of it {100 * flat.sum() / plain.sum():.0f} %")
    sheet = np.concatenate([np.concatenate(drawn[n][::-1], axis=0) for n in names[::-1]], axis=0)
    out = bpy.data.images.new("arms", sheet.shape[1], sheet.shape[0])
    out.pixels.foreach_set(np.dstack([np.where(sheet, 0.02, 0.62)] * 3 + [np.ones(sheet.shape)]).astype(np.float32).ravel())
    out.filepath_raw, out.file_format = shot("line_arms"), "PNG"
    out.save()
    print("ARMS from the top:", ", ".join(names))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--views", default="camera,turn,far,line,cut")
    ap.add_argument("--arena", default="Colosseum", choices=moods.MOODS)
    ap.add_argument("--quick", action="store_true")
    ap.add_argument("fighter")
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:])
    who, _, weapon = args.fighter.partition(":")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    col = bpy.data.collections.new("Review")
    bpy.context.scene.collection.children.link(col)
    render.setup({"Reference": col}, 60)
    moods.set(args.arena, fine=True)
    if QUICK:
        soft.OVER = 1
    folder = tempfile.mkdtemp() if args.out.endswith(".jpg") else args.out
    os.makedirs(folder, exist_ok=True)
    views, strips = {}, []
    kit, name = dressed(who), who.partition("+")[0]
    for view in args.views.split(","):
        views[view] = []

        def shot(label, view=view):
            views[view].append(os.path.join(os.path.abspath(folder), label + ".png"))
            return views[view][-1]
        if view == "hilt":
            bpy.data.objects["Review_Floor"].hide_render = True
            hilt(weapon, shot)
            bpy.data.objects["Review_Floor"].hide_render = False
        elif view == "arms":
            arms(weapon, shot)
        else:
            {"camera": camera, "turn": turned, "front": front, "nod": nod, "kick": kick, "far": far, "line": line, "cut": cut, "hides": hides, "guards": guards, "outline": outline}[view](name, weapon or None, kit, shot)
        if args.out.endswith(".jpg"):
            wide = [p for p in views[view] if "line_" in p or "hilt_flat" in p or "hilt_edge" in p or "front_tile" in p]
            strips += wide
            rest = [p for p in views[view] if p not in wide]
            if rest:
                strips.append(os.path.join(folder, "row_" + view + ".png"))
                render_kit.beside(rest, strips[-1])
    if strips:
        os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
        render_kit.stack(strips, os.path.abspath(args.out))
    print("VIEWS_OK", args.out)


main()
