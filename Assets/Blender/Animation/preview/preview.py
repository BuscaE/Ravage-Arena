"""Film strips of the game's own animation: plays a scene with the runtime modules under Lune, then draws it in Blender.

  python preview.py <scene> [<scene> ...] [--kit Player|Raider|Brute] [--out DIR] [--shots 12] [--from s] [--to s] [--views player,side|camera|foe] [--against DIR]
  python preview.py --list

Environment: LUNE = path of lune, BLENDER = path of blender. Scenes are in scenes.py. Nothing is written into the repository.
"""
import argparse
import json
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", "..", "..", ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)
import scenes  # noqa: E402

BLENDER = os.environ.get("BLENDER", r"C:\Program Files\Blender Foundation\Blender 5.3\blender.exe")


def lua(v):
    if isinstance(v, bool):
        return str(v).lower()
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, str):
        return json.dumps(v)
    if isinstance(v, dict):
        return "{ " + ", ".join(f"{k} = {lua(x)}" for k, x in v.items() if x is not None) + " }"
    return "{ " + ", ".join(lua(x) for x in v) + " }"


def play(scene, kit, tmp, repo=REPO, tag=""):
    request = {"kit": kit, "weapon": scene.weapon, "events": scene.events, "times": scene.times, "accel": scene.accel}
    path = os.path.join(tmp, f"{scene.name}_{kit}{tag}.luau")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(f"local REQUEST = {lua(request)}\n" + open(os.path.join(HERE, "play.luau"), encoding="utf-8").read())
    lune = os.environ["LUNE"]
    if lune.startswith("/c/"):
        lune = "C:" + lune[2:]
    done = subprocess.run([lune, "run", "tools/localtest.luau", "--script", path], cwd=repo, capture_output=True, text=True)
    if done.returncode:
        sys.exit(done.stdout[-3000:] + done.stderr[-3000:])
    for line in done.stdout.splitlines():
        if line.startswith("#"):
            print(scene.name, line)
    out = path[:-5] + ".txt"
    with open(out, "w", encoding="utf-8") as f:
        f.write(done.stdout)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("scenes", nargs="*")
    ap.add_argument("--kit", default="Player")
    ap.add_argument("--out", default=os.path.join(tempfile.gettempdir(), "strips"))
    ap.add_argument("--shots", type=int)
    ap.add_argument("--from", dest="start", type=float)
    ap.add_argument("--to", dest="stop", type=float)
    ap.add_argument("--views", default="front,side", help="of front, side, left, player; or camera: what the player sees; or foe: an opponent as the player sees them")
    ap.add_argument("--against", help="another checkout: its row above this one's, both as the player sees them")
    ap.add_argument("--foe", type=float, help="how far the opponent of --views foe stands, studs; more than 8: a wide picture")
    ap.add_argument("--list", action="store_true")
    args = ap.parse_args()
    if args.list:
        print("\n".join(scenes.ALL))
        return
    os.makedirs(args.out, exist_ok=True)
    jobs = []
    for name in args.scenes:
        scene = scenes.ALL[name].cut(args.shots, args.start, args.stop)
        dump = play(scene, args.kit, args.out)
        if args.against:
            dump = play(scene, args.kit, args.out, args.against, "_before") + "|" + dump
        jobs += [dump, args.kit, os.path.join(args.out, f"{name}_{args.kit}.png")]
    done = subprocess.run([BLENDER, "--background", "--factory-startup", "--python-exit-code", "1", "--python",
                           os.path.join(HERE, "draw_strip.py"), "--", *jobs], capture_output=True, text=True, env={**os.environ, "VIEWS": args.views, "FOE": str(args.foe or "")})
    lines = [x for x in done.stdout.splitlines() if x.startswith("STRIP")]
    print("\n".join(lines))
    if done.returncode or not lines:
        sys.exit(done.stdout[-3000:] + done.stderr[-3000:])


if __name__ == "__main__":
    main()
