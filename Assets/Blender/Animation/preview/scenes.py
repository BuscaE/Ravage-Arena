"""What preview.py can play."""
import copy


class Scene:
    def __init__(self, name, weapon, events, start, stop, shots=12, accel=70):
        self.name, self.weapon, self.accel = name, weapon, accel
        self.events = sorted((dict(zip(("at", "kind", "move"), e[:3]), **(e[3] if len(e) > 3 else {})) for e in events),
                             key=lambda e: e["at"])
        self.start, self.stop, self.shots = start, stop, shots

    @property
    def times(self):
        step = (self.stop - self.start) / (self.shots - 1)
        return [round(self.start + step * i, 5) for i in range(self.shots)]

    def cut(self, shots, start, stop):
        s = copy.copy(self)
        s.shots = shots or s.shots
        s.start = s.start if start is None else start
        s.stop = s.stop if stop is None else stop
        return s


ALL = {}


def scene(name, *args, **options):
    ALL[name] = Scene(name, *args, **options)


W = "Longsword"
scene("idle", W, [], 0, 3.2, 6)
scene("idle_none", None, [], 0, 3.2, 4)
scene("walk", W, [(0, "Move", None, {"z": 5})], 1.0, 1.95, 10)
scene("run", W, [(0, "Move", None, {"z": 12})], 1.0, 1.62, 10)
scene("run_none", None, [(0, "Move", None, {"z": 12})], 1.0, 1.62, 10)
scene("back", W, [(0, "Move", None, {"z": -8})], 1.0, 1.7, 10)
scene("right", W, [(0, "Move", None, {"x": 8})], 1.0, 1.6, 10)
scene("left", W, [(0, "Move", None, {"x": -8})], 1.0, 1.6, 10)
scene("diagonal", W, [(0, "Move", None, {"x": 7, "z": 7})], 1.0, 1.6, 10)
scene("start_stop", W, [(0.1, "Move", None, {"z": 12}), (0.9, "Move", None, {})], 0.0, 1.5, 14)
scene("turn", W, [(0, "Move", None, {"turn": 4})], 0.5, 1.4, 10)
scene("slash", W, [(0.1, "Attack", "Slash")], 0.10, 0.88, 12)
scene("backslash", W, [(0.1, "Attack", "Backslash")], 0.10, 0.80, 14)
scene("chop", W, [(0.1, "Attack", "Chop")], 0.10, 0.92, 14)
scene("chain", W, [(0.1, "Attack", "Slash"), (0.45, "Attack", "Backslash"), (0.9, "Attack", "Chop")], 0.3, 1.55, 21)
scene("kesa", "Katana", [(0.1, "Attack", "Kesa")], 0.10, 0.68, 14)
scene("rise", "Katana", [(0.1, "Attack", "Rise")], 0.10, 0.70, 14)
scene("crosscut", "Katana", [(0.1, "Attack", "Crosscut")], 0.10, 0.75, 14)
scene("katana_chain", "Katana", [(0.1, "Attack", "Kesa"), (0.35, "Attack", "Rise"), (0.70, "Attack", "Crosscut")], 0.1, 1.45, 21)
scene("swing", "Hammer", [(0.1, "Attack", "Swing")], 0.10, 1.45, 21)
scene("smash", "Hammer", [(0.1, "Attack", "Smash")], 0.10, 1.68, 21)
scene("airslash", W, [(0.1, "Attack", "AirSlash")], 0.10, 1.25, 16)
scene("flashdash", "Katana", [(0.1, "Attack", "FlashDash")], 0.10, 1.15, 16)
scene("titan", "Hammer", [(0.1, "Attack", "Titan")], 0.10, 1.6, 16)
scene("titan_idle", "Hammer", [(0.1, "Attack", "Titan")], 1.6, 3.2, 4)
scene("titan_walk", "Hammer", [(0.1, "Attack", "Titan"), (1.2, "Move", None, {"z": 5})], 1.8, 2.7, 8)
scene("titan_swing", "Hammer", [(0.1, "Attack", "Titan"), (1.6, "Attack", "Swing", {"pitch": -0.3})], 1.6, 3.0, 16)
scene("titan_smash", "Hammer", [(0.1, "Attack", "Titan"), (1.6, "Attack", "Smash", {"pitch": -0.3})], 1.6, 3.2, 16)
scene("spear_idle", "Spear", [], 0, 3, 4)
scene("spear_walk", "Spear", [(0, "Move", None, {"z": 5})], 1.0, 1.95, 8)
scene("spear_guard", "Spear", [(0.1, "GuardUp", "Left"), (0.9, "GuardUp", "High"), (1.6, "GuardUp", "Left"), (2.3, "GuardDown")], 0.1, 2.6, 12)
scene("shield_walk", "Spear", [(0, "GuardUp", "Left"), (0, "Move", None, {"z": 4}), (1.6, "Move", None, {"x": 4})], 0.8, 2.6, 12)
scene("shield_open", "Spear", [(0.1, "GuardUp", "Left"), (0.7, "Hit", None, {"duration": 0.75})], 0.7, 1.55, 10)
scene("bash", "Spear", [(0.1, "Attack", "Bash")], 0.1, 1.0, 12)
scene("thrust", "Spear", [(0.1, "Attack", "Thrust")], 0.1, 1.05, 12)
scene("sweep", "Spear", [(0.1, "Attack", "Sweep")], 0.1, 1.35, 12)
scene("gladius_idle", "Gladius", [], 0, 3, 4)
scene("gladius_walk", "Gladius", [(0, "Move", None, {"z": 5})], 1.0, 1.95, 8)
scene("gladius_run", "Gladius", [(0, "Move", None, {"z": 12})], 1.0, 1.55, 8)
scene("cut", "Gladius", [(0.1, "Attack", "Cut")], 0.1, 0.85, 14)
scene("gladius_cleave", "Gladius", [(0.1, "Attack", "Cleave")], 0.1, 0.95, 14)
scene("stab", "Gladius", [(0.1, "Attack", "Stab")], 0.1, 0.9, 14)
scene("gladius_chain", "Gladius", [(0.1, "Attack", "Cut"), (0.45, "Attack", "Stab"), (0.85, "Attack", "Cut")], 0.3, 1.5, 14)
scene("twins_idle", "TwinBlades", [], 0, 2.4, 4)
scene("twins_walk", "TwinBlades", [(0, "Move", None, {"z": 5})], 1.0, 1.95, 7)
scene("twins_run", "TwinBlades", [(0, "Move", None, {"z": 12})], 1.0, 1.55, 7)
scene("right_cut", "TwinBlades", [(0.1, "Attack", "RightCut")], 0.1, 0.66, 14)
scene("twins_chain", "TwinBlades", [(0.1, "Attack", "RightCut"), (0.32, "Attack", "LeftCut"), (0.6, "Attack", "RightCut")], 0.3, 1.2, 14)
scene("cross", "TwinBlades", [(0.1, "Attack", "Cross")], 0.1, 0.92, 14)
scene("dart", "TwinBlades", [(0.1, "Attack", "Dart")], 0.1, 0.95, 14)
scene("execute", "Cleaver", [(0.1, "Attack", "Execute")], 0.10, 2.05, 18)
scene("reap", "Cleaver", [(0.1, "Attack", "Reap")], 0.10, 1.82, 18)
scene("cleave", "Cleaver", [(0.1, "Attack", "Cleave")], 0.10, 1.85, 18)
scene("idle_cleaver", "Cleaver", [], 0, 4, 2)
scene("walk_cleaver", "Cleaver", [(0, "Move", None, {"z": 4})], 1.0, 2.1, 12)
# monsters: natural weapons, seen best with --kit Ravager --views foe --foe 13
scene("beast_idle", None, [], 0, 3, 4)
scene("beast_walk", None, [(0, "Move", None, {"z": 6})], 1.0, 2.1, 12)
scene("beast_run", None, [(0, "Move", None, {"z": 12})], 1.0, 1.9, 12)
scene("beast_turn", None, [(0, "Move", None, {"turn": 2})], 0.5, 1.7, 8)
scene("maul", None, [(0.1, "Attack", "Maul")], 0.1, 1.8, 16)
scene("slam", None, [(0.1, "Attack", "Slam")], 0.1, 2.2, 16)
scene("beast_hit", None, [(0.1, "Hit", None, {"duration": 0.6}), (0.1, "Turn", None, {"yaw": 0})], 0.1, 0.8, 8)
scene("fall", W, [(0, "Move", None, {"z": 10}), (0.5, "Stagger", "Falling", {"duration": 8})], 0.4, 2.0, 14)
scene("fall_none", None, [(0.1, "Stagger", "Falling", {"duration": 8, "yaw": 0})], 0.1, 1.5, 12)
for move, live, over in (("Smash", 0.64, 0.84), ("Swing", 0.52, 0.74)):
    scene("cling_" + move.lower(), "Hammer", [(0.1, "Attack", move), (live - 0.1, "Cling", "LeftArm"), (over + 0.1, "LetGo", None, {"duration": 0.7})], 0.45, 1.7, 18)
scene("held", W, [(0.1, "Held", None, {"z": 4})], 0.1, 1.7, 14)
scene("thrown", W, [(0.1, "Held", None, {"z": 4}), (0.8, "Release", "Thrown", {"yaw": 3.14159})], 0.75, 2.0, 14)
scene("dropped", None, [(0.1, "Held", None, {"z": 4}), (0.8, "Release", "Dropped")], 0.7, 1.5, 12)
scene("land", W, [(0.1, "Stagger", "Landing", {"duration": 0.8})], 0.1, 1.0, 10)
scene("beast_death", None, [(0.1, "Action", None, {"action": "Death", "yaw": 0})], 0.1, 1.25, 8)
scene("kick", W, [(0.1, "Attack", "Kick")], 0.10, 0.90, 14)
scene("idle_katana", "Katana", [], 0, 2.8, 4)
scene("idle_hammer", "Hammer", [], 0, 4, 4)
scene("rest_hammer", "Hammer", [(0, "Alone")], 1.2, 3.4, 12)
scene("rest_smash", "Hammer", [(0, "Alone"), (3.2, "Attack", "Smash")], 3.0, 4.2, 12)
scene("run_katana", "Katana", [(0, "Move", None, {"z": 12})], 1.0, 1.62, 7)
scene("run_hammer", "Hammer", [(0, "Move", None, {"z": 12})], 1.0, 1.62, 7)
scene("walk_hammer", "Hammer", [(0, "Move", None, {"z": 5})], 1.0, 1.9, 7)
for weapon in ("Longsword", "Katana", "Hammer", "Gladius", "TwinBlades"):
    scene("guard_" + weapon.lower(), weapon, [(0.1, "GuardUp", "Left"), (0.6, "GuardUp", "High"), (1.1, "GuardUp", "Right"), (1.6, "GuardDown")],
          0.1, 1.9, 14)
    scene("lines_" + weapon.lower(), weapon, [(0.1, "GuardUp", "Left"), (0.6, "GuardUp", "Diagonal"), (1.1, "GuardUp", "High"), (1.6, "GuardUp", "Right")],
          0.5, 2.0, 4)
    scene("guard_walk_" + weapon.lower(), weapon, [(0, "Move", None, {"z": 6}), (0.3, "GuardUp", "Left"), (1.2, "GuardUp", "High"), (2.1, "GuardUp", "Right")],
          0.8, 2.7, 12)
scene("clash", W, [(0.1, "Attack", "Slash"), (0.44, "Clash", None, {"duration": 0.42})], 0.36, 0.90, 14)
scene("parried", W, [(0.1, "Attack", "Slash"), (0.44, "Parried", None, {"duration": 0.75})], 0.40, 1.2, 14)
scene("feint", W, [(0.1, "Attack", "Slash"), (0.24, "Feint")], 0.1, 0.45, 7)
for name, yaw in (("back", 0), ("front", 3.14159), ("left", 1.5708), ("right", -1.5708)):
    scene("hit_" + name, W, [(0.1, "Hit", None, {"duration": 0.6}), (0.1, "Turn", None, {"yaw": yaw})], 0.1, 0.72, 14)
    scene("death_" + name, None, [(0.1, "Action", None, {"action": "Death", "yaw": yaw})], 0.1, 0.70, 7)
    scene("down_" + name, W, [(0.1, "Stagger", "Knockdown", {"duration": 1.3, "yaw": yaw})], 0.1, 1.45, 21)
    scene("flinch_" + name, W, [(0.1, "Flinch", None, {"yaw": yaw, "power": 0.8})], 0.1, 0.5, 7)
scene("hop", W, [(0.0, "Lose", "LeftLeg"), (0.1, "Move", None, {"z": 12})], 1.0, 1.62, 14)
scene("hop_stop", W, [(0.0, "Lose", "RightLeg"), (0.1, "Move", None, {"z": 12}), (0.9, "Move", None, {})], 0.6, 1.7, 14)
scene("lose_arm", W, [(0.1, "Lose", "RightArm")], 0.1, 0.75, 14)
scene("lose_leg", W, [(0.1, "Lose", "LeftLeg")], 0.1, 0.75, 14)
scene("disarmed", W, [(0.1, "Disarm"), (0.1, "Stagger", "WeaponLost", {"duration": 0.5})], 0.1, 0.65, 7)
scene("draw", W, [(0.1, "Stagger", "Draw", {"duration": 0.6})], 0.1, 0.75, 14)
scene("refused", None, [(0.0, "Lose", "RightArm"), (0.1, "Stagger", "Refused", {"duration": 0.6})], 0.1, 0.75, 7)
scene("kick_leap", W, [(0.0, "Lose", "LeftLeg"), (0.3, "Attack", "Kick")], 0.3, 1.15, 14)
scene("run_slash", W, [(0, "Move", None, {"z": 12}), (1.0, "Attack", "Slash"), (1.0, "Move", None, {"z": 5}), (1.7, "Move", None, {"z": 12})], 0.95, 1.85, 14)
scene("slash_low", W, [(0.1, "Attack", "Slash", {"pitch": -0.6})], 0.10, 0.80, 14)
scene("slash_high", W, [(0.1, "Attack", "Slash", {"pitch": 0.4})], 0.10, 0.80, 14)
NO_ARMS = [(0.0, "Lose", "RightArm"), (0.0, "Lose", "LeftArm")]
scene("idle_one", None, NO_ARMS[:1], 0.5, 2.5, 4)
scene("idle_other", None, NO_ARMS[1:], 0.5, 2.5, 4)
scene("idle_armless", None, NO_ARMS, 0.5, 2.9, 4)
scene("walk_none", None, [(0, "Move", None, {"z": 5})], 1.0, 1.95, 7)
scene("walk_one", None, NO_ARMS[:1] + [(0, "Move", None, {"z": 5})], 1.0, 1.95, 7)
scene("run_one", None, NO_ARMS[:1] + [(0, "Move", None, {"z": 12})], 1.0, 1.62, 7)
scene("run_armless", None, NO_ARMS + [(0, "Move", None, {"z": 12})], 1.0, 1.62, 7)
scene("hop_none", None, [(0.0, "Lose", "LeftLeg")], 0.5, 2.3, 4)
scene("kick_one", None, NO_ARMS[:1] + [(0.6, "Attack", "Kick")], 0.6, 1.4, 14)
scene("kick_armless", None, NO_ARMS + [(0.6, "Attack", "Kick")], 0.6, 1.4, 14)
scene("drive_armless", None, NO_ARMS + [(0.6, "Attack", "Drive")], 0.6, 1.56, 14)
scene("drive_leap", None, NO_ARMS + [(0.0, "Lose", "LeftLeg"), (0.6, "Attack", "Drive")], 0.6, 1.56, 14)
scene("kick_none", None, [(0.1, "Attack", "Kick")], 0.10, 0.90, 14)
for name, yaw in (("ahead", 3.14159), ("back", 0), ("left", 1.5708), ("right", -1.5708)):
    scene("roll_" + name, W, [(0.1, "Roll", None, {"yaw": yaw})], 0.1, 0.75, 14)
scene("roll_katana", "Katana", [(0.1, "Roll", None, {"yaw": 3.14159})], 0.1, 0.75, 14)
scene("roll_hammer", "Hammer", [(0.1, "Roll", None, {"yaw": 3.14159})], 0.1, 0.75, 14)
scene("roll_run", W, [(0, "Move", None, {"z": 12}), (0.6, "Roll")], 0.55, 1.4, 14)
# the way back alone, close together
for name in ("Slash", "Backslash", "Chop"):
    start = 0.48 if name == "Chop" else 0.42
    scene(f"back_{name.lower()}", W, [(0, "Attack", name)], start, start + (0.46 if name == "Chop" else 0.39), 14)
