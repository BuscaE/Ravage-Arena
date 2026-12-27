"""Skins: the cells of a kit in other paint, and ornaments on them that only the screens draw (docs/ravage-shop-plan.md, part 2).

A skin is a script Characters/<Kit>/Skins/<Id>/build.py that makes a Skin, paints its cells, hangs ornaments on it and calls finish():

  ../../../../blender.sh build.py                       (from the folder of the skin; `-- --draft` writes the module and nothing else)

finish() checks the rules, saves Source/<Id>.blend beside the script, writes VoxelCore/Looks/<Id>.luau and Documentation/Skin_Report.json. What breaks a
rule is not written. Pictures: dressviews.py.

Everything is in cells of the kit's grid, in the axes of the game: x = 0 is the character's left, y = 0 the sole, z = 0 the front. The Player is
19 x 30 x 7: arms x 1..4 and 15..18, trunk 5..14, head 7..12 x 24..30, back at z = 7. mirror=True makes the other side as well.
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path[:0] = [HERE, os.path.normpath(os.path.join(HERE, "..", "Arena"))]

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
import export_kit  # noqa: E402
import measure_wounds  # noqa: E402
import render_kit  # noqa: E402
import stance  # noqa: E402

LOOKS = os.path.join(stance.CORE, "Looks")
BOXES = 160  # that the repainted body is drawn with
BUDGET = {"Basic": 30, "Epic": 60}  # ornaments
GLOWS = {"Basic": 0, "Epic": 12}  # of them Neon
MOST = 16  # cells under one ornament: more, and one blow would strip a whole chest
TOUCH, RIM = 0.35, 0.3  # cells: so near an ornament lies on a cell; its rim does not count, or it would hang on cells it hardly covers
FAR = 20  # CIEDE2000 from an open wound, for what light falls on
FAR_NEON, FAR_SIGN = 40, 10  # CIE 1976 on the screen, for Neon: from a wound, and from the signal yellow of the traps
PALE, BRIGHT = 60, 210  # Neon whose weakest channel is above the first, or its strongest above the second, stands there white in Roblox
CHIN, CROWN, KNEE = 25, 28, 8  # heights of the Player in cells: nothing on a shoulder above the first, a crest from the second on
FLICKER = 0.02  # cells: faces that lie closer than this and look the same way fight for the pixel
TRUNK = ("Pelvis", "Torso", "Neck")
SIDES = (("Left", "Right"), ("Right", "Left"))


class SkinError(RuntimeError):
    pass


def away(p, c):
    """Cells between a point and the cell c."""
    return math.sqrt(sum(max(c[i] - p[i], 0, p[i] - c[i] - 1) ** 2 for i in range(3)))


def turn(axis, degrees):
    """A rotation in the axes of the game."""
    return Matrix.Rotation(math.radians(degrees), 3, axis)


def other(name):
    for a, b in SIDES:
        if a in name:
            return name.replace(a, b)
    return name


def limb(bone):
    """What an ornament on that bone may be measured against: the bones that are one shape with it."""
    if bone in TRUNK:
        return (*TRUNK, "LeftUpperArm", "RightUpperArm")
    if bone == "Head":
        return ("Head", "Neck")
    side = "Left" if bone.startswith("Left") else "Right"
    return (*(side + b for b in (("UpperArm", "Forearm", "Hand") if "Arm" in bone or "arm" in bone or "Hand" in bone else ("Thigh", "Shin", "Foot"))),
            *(() if "arm" in bone or "Arm" in bone or "Hand" in bone else ("Pelvis",)))


class Ornament:
    def __init__(self, name, bone, shape, size, at, paint, rotation, over, kind, near):
        self.name, self.bone, self.shape, self.paint, self.over, self.kind, self.near = name, bone, shape, paint, over, kind, near
        self.size, self.at, self.rotation = [float(v) for v in size], Vector(at), rotation or Matrix.Identity(3)
        self.on = []

    def mirrored(self, width, name):
        flip = Matrix(((-1, 0, 0), (0, 1, 0), (0, 0, 1)))
        return Ornament(name, other(self.bone), self.shape, self.size, (width - self.at.x, self.at.y, self.at.z), self.paint,
                        flip @ self.rotation @ flip, other(self.over) if self.over else None, self.kind, self.near)

    def corners(self):
        x, y, z = (v / 2 for v in self.size)
        if self.shape == "Wedge":
            local = [(-x, -y, -z), (x, -y, -z), (-x, -y, z), (x, -y, z), (-x, y, z), (x, y, z)]
        elif self.shape == "Cylinder":
            local = [(e, y * math.cos(k * math.pi / 8), y * math.sin(k * math.pi / 8)) for e in (-x, x) for k in range(16)]
        else:
            local = [(i * x, j * y, k * z) for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)]
        return [self.at + self.rotation @ Vector(p) for p in local]

    def faces(self):
        """Flat faces as (normal, corners)."""
        c = self.corners()
        rings = {"Block": ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)),
                 "Wedge": ((0, 1, 3, 2), (2, 3, 5, 4), (0, 4, 5, 1), (0, 2, 4), (1, 5, 3)),
                 "Cylinder": (tuple(range(16)), tuple(range(16, 32)))}[self.shape]
        middle = sum(c, Vector()) / len(c)
        for ring in rings:
            points = [c[i] for i in ring]
            normal = (points[1] - points[0]).cross(points[2] - points[1]).normalized()
            yield (normal if normal @ (points[0] - middle) > 0 else -normal), points

    def holds(self, p):
        q = self.rotation.transposed() @ (Vector(p) - self.at)
        x, y, z = (v / 2 for v in self.size)
        if abs(q.x) > x + 1e-6 or abs(q.y) > y + 1e-6 or abs(q.z) > z + 1e-6:
            return False
        if self.shape == "Cylinder":
            return q.y ** 2 + q.z ** 2 <= y * y + 1e-6
        return self.shape != "Wedge" or q.y / y <= q.z / z + 1e-6

    def samples(self, step=0.4):
        """Points all through it, without its rim."""
        size = [max(v - RIM, v * 0.5) for v in self.size]
        n = [max(1, math.ceil(v / step)) for v in size]
        for i in range(n[0] + 1):
            for j in range(n[1] + 1):
                for k in range(n[2] + 1):
                    p = self.at + self.rotation @ Vector([(c / m - 0.5) * v for c, m, v in zip((i, j, k), n, size)])
                    if self.shape == "Block" or self.holds(p):
                        yield p


class Skin:
    def __init__(self, name, tier="Basic", kit="Player"):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.context.preferences.filepaths.save_version = 0
        self.name, self.tier, self.kit_name = name, tier, kit
        self.kit = render_kit.read_kit(os.path.join(stance.CORE, "Kits", kit + ".luau"))
        self.size, self.cells = self.kit["size"], self.kit["cells"]
        self.bones = self.kit["bones"]
        self.paints, self.worn, self.ornaments = {}, {}, []
        self.draft = "--draft" in sys.argv

    # The look ---------------------------------------------------------------------------------------------------
    def paint(self, name, rgb, roblox="SmoothPlastic"):
        self.paints[name] = (*rgb, roblox)

    def fill(self, paint, bones="*", x=(0, 99), y=(0, 99), z=(0, 99), mirror=False):
        """Paints the cells of these bones (one, several, * = all) in a box; the last one that paints a cell counts."""
        assert paint in self.paints, f"no paint {paint}"
        for name in (bones,) if isinstance(bones, str) else bones:
            assert name == "*" or name in self.bones, f"no bone {name}"
            for flip in (False, True) if mirror else (False,):
                bone = other(name) if flip else name
                low, high = (self.size[0] - x[1], self.size[0] - x[0]) if flip else x
                hit = [c for c, (b, _) in self.cells.items() if (name == "*" or self.bones[b - 1] == bone)
                       and low <= c[0] < high and y[0] <= c[1] < y[1] and z[0] <= c[2] < z[1]]
                assert hit, f"{paint} on {bone}, x {low}..{high}, y {y}, z {z}: no cell there"
                for c in hit:
                    self.worn[c] = paint

    def _add(self, name, bone, shape, size, at, paint, turn, mirror, over, kind, near):
        assert paint in self.paints, f"no paint {paint}"
        one = Ornament(("Left" if mirror else "") + name, bone, shape, size, at, paint, turn, over, kind, near)
        assert not mirror or at[0] <= self.size[0] / 2, f"{name}: give the left side (low x) of what is mirrored"
        self.ornaments.append(one)
        if mirror:
            self.ornaments.append(one.mirrored(self.size[0], "Right" + name))

    def block(self, name, bone, size, at, paint, turn=None, mirror=False, over=None, kind=None, near=TOUCH):
        """An ornament, `at` its middle. over: the ornament it sits on, whose cells it takes over. kind: "crest" on the head, "cloth" for what hangs
        or is carried behind, "sign": the one great thing of an Epic. near: how many cells off it still covers one; more for a plate that stands off, as it must not
        hide a wound."""
        self._add(name, bone, "Block", size, at, paint, turn, mirror, over, kind, near)

    def wedge(self, name, bone, size, at, paint, turn=None, mirror=False, over=None, kind=None, near=TOUCH):
        """Slopes from the lower front edge (-z) to the upper back edge (+z)."""
        self._add(name, bone, "Wedge", size, at, paint, turn, mirror, over, kind, near)

    def cylinder(self, name, bone, length, diameter, at, paint, turn=None, mirror=False, over=None, kind=None, near=TOUCH):
        """Its axis along x."""
        self._add(name, bone, "Cylinder", (length, diameter, diameter), at, paint, turn, mirror, over, kind, near)

    # The rules ---------------------------------------------------------------------------------------------------
    def _settle(self):
        """Which cells every ornament lies on."""
        broken, named = [], {}
        open_cells = {c for c in self.cells if any(n not in self.cells for n in export_kit.neighbours(c))}
        for o in self.ornaments:
            if o.name in named:
                broken.append(f"{o.name}: two ornaments of that name")
            named[o.name] = o
            if o.over:
                if o.over not in named:
                    broken.append(f"{o.name} sits on {o.over}, which has to come first")
                    continue
                if named[o.over].bone != o.bone:
                    broken.append(f"{o.name} and {o.over} hang on different bones")
                o.on = list(named[o.over].on)
                continue
            mine = [c for c in open_cells if self.bones[self.cells[c][0] - 1] == o.bone]
            touched = set()
            for p in o.samples():
                gap, c = min((away(p, c), c) for c in mine)
                if gap <= o.near:
                    touched.add(c)
            o.on = sorted(touched, key=self._index)
        return broken

    def _index(self, c):
        return c[0] + self.size[0] * (c[1] + self.size[1] * c[2])

    def _reach(self, o, p):
        """Cells that a point of an ornament may be away from the body."""
        if o.kind == "sign" or o.kind == "crest" and p.y >= CROWN - 1e-6:
            return 4
        if o.kind == "cloth":
            return 2
        if "Forearm" in o.bone or "Hand" in o.bone:
            return 0.5
        return 2 if "UpperArm" in o.bone and p.y >= 19.9 else 1

    def _gap(self, o, p):
        bones = range(99) if o.kind == "cloth" else [self.bones.index(b) + 1 for b in limb(o.bone)]
        return min(away(p, c) for c, (b, _) in self.cells.items() if b in bones)

    def _check(self):
        broken = self._settle()
        missing = [c for c in self.cells if c not in self.worn]
        if missing:
            broken.append(f"{len(missing)} cells have no paint, e.g. {missing[0]} ({self.bones[self.cells[missing[0]][0] - 1]})")
        report = {"skin": self.name, "tier": self.tier, "kit": self.kit_name}
        report["boxes"] = export_kit.count_parts({c: (b, self.worn.get(c)) for c, (b, _) in self.cells.items()})
        report["ornaments"], report["glowing"] = len(self.ornaments), sum(self.paints[o.paint][3] == "Neon" for o in self.ornaments)
        for what, most in (("boxes", BOXES), ("ornaments", BUDGET[self.tier]), ("glowing", GLOWS[self.tier])):
            if report[what] > most:
                broken.append(f"{report[what]} {what}, allowed are {most}")
        if any(self.paints[p][3] == "Neon" for p in self.worn.values()):
            broken.append("cells of Neon: only small ornaments glow")
        if sum(o.kind == "sign" for o in self.ornaments) and self.tier != "Epic":
            broken.append("only an Epic has a sign that stands out so far")

        width, report["parts"] = self.size[0], {}
        for o in self.ornaments:
            if not 1 <= len(o.on) <= MOST:
                broken.append(f"{o.name} lies on {len(o.on)} cells of {o.bone}, allowed are 1 to {MOST}")
            corners, out = o.corners(), 0.0
            # The game's own test (V_Dress_Test): from its middle to the nearest of its cells it is no farther than half its diagonal and one cell.
            middle, reach = Vector(o.at), Vector(o.size).length / 2 + 1
            near = min(((middle - Vector(c) - Vector((0.5, 0.5, 0.5))).length for c in o.on), default=reach)
            if near > reach:
                broken.append(f"{o.name} hangs in the air: its middle is {near:.2f} cells from the cells that hold it, allowed are {reach:.2f}")
            for p in corners:
                gap = self._gap(o, p)
                out = max(out, gap)
                if gap > self._reach(o, p) + 0.01:
                    broken.append(f"{o.name} stands out {gap:.2f} cells at ({p.x:.1f}, {p.y:.1f}, {p.z:.1f}), allowed are {self._reach(o, p)}")
                    break
            top, low = max(p.y for p in corners), min(p.y for p in corners)
            wide = (min(p.x for p in corners), max(p.x for p in corners))
            if "UpperArm" in o.bone and top > CHIN:
                broken.append(f"{o.name} reaches up to {top:.1f}, the chin is at {CHIN}")
            if o.kind == "crest" and (o.bone != "Head" or top > self.size[1] + 4):
                broken.append(f"{o.name}: a crest stands on the head and at most 4 above it, not {top - self.size[1]:.1f}")
            if o.kind == "cloth" and (low < KNEE or top > CHIN or wide[0] < 0 or wide[1] > width or min(p.z for p in corners) < self.size[2] - 1.5):
                broken.append(f"{o.name}: cloth hangs behind, not below the knee ({low:.1f}), above the chin ({top:.1f}) or beyond the shoulders ({wide[0]:.1f} to {wide[1]:.1f})")
            if o.kind == "sign" and min(p.z for p in corners) < 4:
                broken.append(f"{o.name}: a sign stays behind the line of the shoulders")
            report["parts"][o.name] = {"bone": o.bone, "cells": len(o.on), "out": round(out, 2)}
        broken += self._flicker()

        report["wound"], report["paints"] = {}, {}
        for name, paint in self.paints.items():
            users = sum(p == name for p in self.worn.values()), sum(o.paint == name for o in self.ornaments)
            if not any(users):
                broken.append(f"nothing wears the paint {name}")
                continue
            distance, where = nearest(paint)
            report["paints"][name], report["wound"][name] = {"rgb": paint[:3], "material": paint[3], "cells": users[0], "ornaments": users[1]}, round(distance, 1)
            least = FAR_NEON if paint[3] == "Neon" else FAR
            if like_a_sign(paint):
                broken.append(f"{name} {like_a_sign(paint)}")
            if distance < least:
                broken.append(f"{name} {paint[:3]} is {distance:.1f} from a wound ({where}), needed are {least}")
        report["broken"] = broken
        return report

    def _flicker(self):
        """Faces in one plane that look the same way and overlap."""
        out, whole = [], [(o, n, points) for o in self.ornaments for n, points in o.faces()]
        for o, n, points in whole:
            axis = max(range(3), key=lambda i: abs(n[i]))
            level = points[0][axis]
            if abs(n[axis]) > 0.9999 and abs(level - round(level)) < FLICKER:
                step = 1 if n[axis] > 0 else -1
                for q in spread(points):
                    c = [math.floor(v) for v in q]
                    c[axis] = round(level) - (step > 0)
                    beyond = list(c)
                    beyond[axis] += step
                    if tuple(c) in self.cells and tuple(beyond) not in self.cells:
                        out.append(f"{o.name} lies in one plane with the cell {tuple(c)}: it flickers")
                        break
        for i, (o, n, points) in enumerate(whole):
            for p, m, others in whole[i + 1:]:
                if o is p or n @ m < 0.9999 or abs((others[0] - points[0]) @ n) > FLICKER:
                    continue
                a, b = (points, m), (others, n)
                if any(within(q, others, n) for q in spread(points)) or any(within(q, points, n) for q in spread(others)):
                    out.append(f"{o.name} and {p.name} have faces in one plane: they flicker")
        return sorted(set(out))

    # The files ---------------------------------------------------------------------------------------------------
    def finish(self):
        folder = os.path.dirname(os.path.abspath(sys.argv[sys.argv.index("--python") + 1]))
        report = self._check()
        for line in report["broken"]:
            print("SKIN_BROKEN", line)
        for line in filter(None, map(burns_out, self.paints.values())):
            print("SKIN_NOTE", line)
        if self.draft:
            if [b for b in report["broken"] if "no paint" in b or "has to come first" in b]:
                raise SkinError("not even a draft")
        elif report["broken"]:
            raise SkinError(f"{self.name}: {len(report['broken'])} rules are broken")
        self._module(os.path.join(LOOKS, self.name + ".luau"))
        far = max(report["parts"].values(), key=lambda p: p["out"], default={"out": 0})["out"]
        closest = min(report["wound"], key=report["wound"].get)
        print(f"SKIN_OK {self.name}: {report['boxes']} boxes, {report['ornaments']} ornaments on {min((p['cells'] for p in report['parts'].values()), default=0)} to "
              f"{max((p['cells'] for p in report['parts'].values()), default=0)} cells, out at most {far} cells; nearest to a wound: {closest} {report['wound'][closest]}")
        if self.draft:
            return
        os.makedirs(os.path.join(folder, "Documentation"), exist_ok=True)
        with open(os.path.join(folder, "Documentation", "Skin_Report.json"), "w", encoding="utf-8", newline="\n") as f:
            f.write("{\n" + ",\n".join(f" {json.dumps(k)}: {rows(v)}" for k, v in report.items()) + "\n}\n")
        os.makedirs(os.path.join(folder, "Source"), exist_ok=True)
        self._blend(os.path.join(folder, "Source", self.name + ".blend"))

    def _module(self, path):
        used = [n for n in self.paints if n in self.worn.values()]
        runs = []
        for c in sorted(self.cells, key=self._index):
            number = used.index(self.worn[c]) + 1
            if runs and runs[-1][1] == number:
                runs[-1][0] += 1
            else:
                runs.append([1, number])
        s, lines = self.kit["voxel"], []
        for o in self.ornaments:
            r, g, b, material = self.paints[o.paint]
            cf = [*(o.at * s), *(v for row in o.rotation for v in row)]
            on = []
            for i in map(self._index, o.on):
                if on and on[-2] + on[-1] == i:
                    on[-1] += 1
                else:
                    on += [i, 1]
            lines.append(f'\t\t{{ name = "{o.name}", bone = "{o.bone}", shape = "{o.shape}", size = {{ {numbers(v * s for v in o.size)} }}, cf = {{ {numbers(cf)} }}, '
                         f'color = {{ {r}, {g}, {b} }}, material = "{material}", on = {{ {numbers(on)} }} }},')
        text = ["-- Generated by Assets/Blender/Framework/dresskit.py. Do not edit by hand.",
                "-- paint: count, paint, ... over the filled cells of the kit in its order (x, then y, then z). dress: studs, from the corner of the kit's grid;",
                "-- cf as in CFrame.new(x, y, z, R00..R22); on: the cells it lies on, as first cell, count, ... with cell = x + sizeX * (y + sizeY * z), from 0.",
                "return {", f'\tid = "{self.name}", kit = "{self.kit_name}",', "\tpalette = {",
                *(f'\t\t{{ {r}, {g}, {b}, "{m}" }}, -- {n}' for n in used for r, g, b, m in (self.paints[n],)), "\t},",
                f"\tpaint = {{ {', '.join(f'{n}, {p}' for n, p in runs)} }},", "\tdress = {", *lines, "\t},", "}", ""]
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write("\n".join(text))

    def _blend(self, path):
        """The skin as it was built, standing about the middle of its grid as every kit does: one object for each bone and for each ornament."""
        palette = list(self.paints)
        kit = {**self.kit, "palette": [self.paints[n] for n in palette], "cells": {c: (b, palette.index(self.worn[c]) + 1) for c, (b, _) in self.cells.items()}}
        for name in self.bones:
            render_kit.kit_object(kit, name, hide=tuple(b for b in self.bones if b != name), ember=False)
        s, middle = self.kit["voxel"], Matrix.Translation((self.size[0] / 2 * self.kit["voxel"], -self.size[2] / 2 * self.kit["voxel"], 0))
        for o in self.ornaments:
            ob = stance.part_object(o.name, o.shape, [v * s for v in o.size], [*(o.at * s), *(v for row in o.rotation for v in row)], self.paints[o.paint], middle)
            ob["bone"], ob["paint"], ob["cells"] = o.bone, o.paint, len(o.on)
        bpy.ops.wm.save_as_mainfile(filepath=path, compress=True)


def rows(value):
    """One line for each part and paint: a report is read by people and compared by git."""
    if isinstance(value, dict) and any(isinstance(v, dict) for v in value.values()):
        return "{\n" + ",\n".join(f"  {json.dumps(k)}: {json.dumps(v)}" for k, v in value.items()) + "\n }"
    return json.dumps(value)


def numbers(values):
    out = []
    for v in values:
        text = f"{v:.5f}".rstrip("0").rstrip(".") if isinstance(v, float) else str(v)
        out.append("0" if text in ("", "-0") else text)
    return ", ".join(out)


def spread(points, inset=0.12, step=0.45):
    """Points all over a flat face, a little inside its rim."""
    middle = sum(points, Vector()) / len(points)
    inner = [middle + (p - middle) * (1 - inset) for p in points]
    for a, b in zip(inner, inner[1:] + inner[:1]):
        n = max(1, math.ceil(max((a - middle).length, (b - middle).length) / step))
        for i in range(n + 1):
            for j in range(n + 1 - i):
                yield middle + (a - middle) * (i / n) + (b - middle) * (j / n)


def within(p, points, normal):
    sign = 0
    for a, b in zip(points, points[1:] + points[:1]):
        side = (b - a).cross(p - a) @ normal
        if abs(side) > 1e-6:
            if sign and side * sign < 0:
                return False
            sign = side
    return True


def burns_out(paint):
    """What to say of a Neon colour that Roblox shows white (README, "Colours that glow"); None: it keeps its hue."""
    if paint[3] == "Neon" and (min(paint[:3]) > PALE or max(paint[:3]) > BRIGHT):
        return f"Neon {tuple(paint[:3])} burns out to white in Roblox; weakest channel near 0, strongest 170 to 200 keeps the hue"
    return None


_light = {}


def like_a_sign(paint):
    """What to say of a Neon colour that is on the screen the yellow of the signs before a trap; None: it is not."""
    if paint[3] == "Neon" and measure_wounds.apart(measure_wounds.neon(paint[:3]), measure_wounds.SIGN) < FAR_SIGN:
        return f"Neon {tuple(paint[:3])} is on the screen the yellow of the trap signs"
    return None


def nearest(paint):
    """The distance of a paint from an open wound in the worst light of all four arenas (CIEDE2000), and where that is. Of Neon: that of the two colours
    on the screen (CIE 1976), because Neon does not show the colour in the file."""
    if paint[3] == "Neon":
        screen = measure_wounds.neon(paint[:3])
        return measure_wounds.apart(screen, measure_wounds.neon(measure_wounds.paints("colosseum", ())[1])), "on the screen %d,%d,%d" % tuple(round(c * 255) for c in screen)
    if not _light:
        for arena, (name, kit, looks) in measure_wounds.ARENAS.items():
            _light[arena] = measure_wounds.light(name)
        _light["wound"] = measure_wounds.paints("colosseum", ())[1]
    best = (math.inf, "")
    for arena in measure_wounds.ARENAS:
        l = _light[arena]
        wound = measure_wounds.lab(measure_wounds.graded([c / 255 for c in _light["wound"]], l))
        for place, faces in measure_wounds.PLACES.items():
            for sun, fire in faces:
                for linear in (True, False):
                    seen = measure_wounds.lab(measure_wounds.shown(paint[:3], l, sun, fire, linear))
                    best = min(best, (measure_wounds.ciede2000(seen, wound), f"{arena}, {place}"))
    return best


if __name__ == "__main__":  # dresskit.py -- 58,40,34 92,60,46:Neon ...   what a colour is worth before a skin is built with it
    for text in sys.argv[sys.argv.index("--") + 1:]:
        rgb, _, material = text.partition(":")
        one = (*(int(v) for v in rgb.split(",")), material or "Metal")
        print("%-16s %s  %s" % (text, "%.1f  %s" % nearest(one), burns_out(one) or like_a_sign(one) or ""))
