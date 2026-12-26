"""What the exporter has to know about a skeleton. The bone lists are the contract's (docs/asset-contract.md) and the
game's (VoxelCore/Anatomy); a kit without an anatomy is a fighter on the biped's sixteen bones."""

BIPED = (
    ("Pelvis", None), ("Torso", "Pelvis"), ("Neck", "Torso"), ("Head", "Neck"),
    ("LeftUpperArm", "Torso"), ("LeftForearm", "LeftUpperArm"), ("LeftHand", "LeftForearm"),
    ("RightUpperArm", "Torso"), ("RightForearm", "RightUpperArm"), ("RightHand", "RightForearm"),
    ("LeftThigh", "Pelvis"), ("LeftShin", "LeftThigh"), ("LeftFoot", "LeftShin"),
    ("RightThigh", "Pelvis"), ("RightShin", "RightThigh"), ("RightFoot", "RightShin"),
)
SIDES = ("Left", "Right")


def other_side(bone):
    return bone.replace("Left", "Right") if "Left" in bone else bone.replace("Right", "Left")


class Anatomy:
    """bones: (name, parent) in the kit's order. groups: bone -> "core", "head" or the limb it belongs to; only the
    first bone of a group (its root) may touch the core. hinges: bones whose joint gets a core of the upper bone.
    faces, neck: how many faces of flesh hold a limb and the head on. middle: the bone over whose depth the grid is
    centred. fists, paws, jaws: where the grips of the natural weapons and of held ones are."""

    def __init__(self, bones, groups, cell=0.2, hinges=(), middle="LeftThigh", faces=6, neck=6,
                 fists=("LeftHand", "RightHand"), paws=(), jaws=()):
        self.bones, self.groups, self.cell, self.hinges, self.middle = bones, groups, cell, hinges, middle
        self.faces, self.neck, self.fists, self.paws, self.jaws = faces, neck, fists, paws, jaws
        self.names = [b for b, _ in bones]
        self.index = {n: i for i, n in enumerate(self.names)}
        self.parent = dict(bones)
        self.limbs = {}  # group -> its bones, root first
        for bone in self.names:
            if groups[bone] != "core":
                self.limbs.setdefault(groups[bone], []).append(bone)


def _biped(**extra):
    groups = {"Pelvis": "core", "Torso": "core", "Neck": "head", "Head": "head"}
    for side in SIDES:
        groups.update({side + b: side[0].lower() + "arm" for b in ("UpperArm", "Forearm", "Hand")})
        groups.update({side + b: side[0].lower() + "leg" for b in ("Thigh", "Shin", "Foot")})
    return {**groups, **extra}


HINGES = tuple(s + b for b in ("Forearm", "Shin", "Thigh") for s in SIDES)

STALKER = [("Pelvis", None), ("Spine", "Pelvis"), ("Chest", "Spine"), ("Neck", "Chest"), ("Head", "Neck"), ("Jaw", "Head"),
           ("Tail1", "Pelvis"), ("Tail2", "Tail1"), ("Tail3", "Tail2")]
_groups = {"Pelvis": "core", "Spine": "core", "Chest": "core", "Neck": "head", "Head": "head", "Jaw": "head",
           "Tail1": "tail", "Tail2": "tail", "Tail3": "tail"}
for _end, _root in (("Front", "Chest"), ("Back", "Pelvis")):
    for _side in SIDES:
        _leg = _end + _side
        STALKER += [(_leg + "Upper", _root), (_leg + "Lower", _leg + "Upper"), (_leg + "Paw", _leg + "Lower")]
        _groups.update({_leg + b: _leg + "leg" for b in ("Upper", "Lower", "Paw")})

ANATOMIES = {
    "": Anatomy(BIPED, _biped(), hinges=HINGES),
    "Ravager": Anatomy(BIPED + (("Jaw", "Head"), ("LeftFingers", "LeftHand"), ("RightFingers", "RightHand")),
                       _biped(Jaw="head", LeftFingers="larm", RightFingers="rarm"), 0.4, HINGES, faces=9, neck=12),
    "Colossus": Anatomy(BIPED + (("Core", "Torso"),), _biped(Core="core"), 0.5, HINGES, faces=9, neck=12),
    "Stalker": Anatomy(tuple(STALKER), _groups, 0.25,
                       tuple(e + s + "Lower" for e in ("Front", "Back") for s in SIDES), middle=None, faces=9, neck=12,
                       fists=(), paws=("FrontLeftPaw", "FrontRightPaw"), jaws=("Jaw",)),
}
