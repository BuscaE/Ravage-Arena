# Fits the guard poses in Weapons.luau to the strikes of the kit characters. Run from anywhere; LUNE=path to lune.
#   guardfit.py fit <Longsword|TwinBlades|Katana|Hammer> <line> [seconds]   search one line (line: Left Right High Diagonal
#                                                                DiagonalOff LeftOff RightOff HighOff)
#   guardfit.py arena <weapon> <line> [seconds]                  second pass: its middle knots in real duels, from the fit
#   guardfit.py judge <weapon> <kit>                             real duels at aims that neither of the two has seen
#   guardfit.py apply                                            write the fitted lines; others stay as they are
#   guardfit.py duels <weapon> <Player|Raider|Brute>             real one-button duels, right-handed
#   guardfit.py left <weapon> <kit> <defender|attacker>          the same with one side left-handed
#   guardfit.py clear <weapon>                                   how deep each guard goes into the body that holds it
#   guardfit.py sheet <weapon>                                   pictures of every guard line (Player, front and side)
#   guardfit.py wrong <weapon>                                   what a guard on a wrong line still stops
#   guardfit.py seed                                             the shapes below as if they were fits, to look at them
# Results go to $GUARDFIT_OUT (default: <temp>/guardfit). A fit takes 3 to 8 minutes and one core, so the jobs can run
# side by side; run them all before "apply", and again when a strike path, a Guard clip or Moves.braced changes.
# A blow counts as stopped if the guard meets it before it is at an arm or the body. Worth most: the ordinary distance and aim,
# a guard that may come up late (it meets the blade shortly before the body would), and one that also holds if it is aimed 0.2
# too high or too low. A fit of 0 seconds only judges the table as it is.
# The recorded paths are only like a duel: "arena" goes on from the fit in $GUARDFIT_OUT (or $GUARDFIT_FROM), at least 1500
# seconds, and nothing it finds counts before "judge" has seen it. 95 of 96 at the aims of a search were once 90 at others.
# $GUARDFIT_SHAPE (default 0.08): the share of the blows that a squared radian away from the shape has to win.
# $GUARDFIT_FROM: a folder with earlier results to go on from instead of the shapes, for a second pass.
# $GUARDFIT_LOOK: six numbers with commas, a shape to try instead of the one in the table.
# Hammer has no LeftOff/RightOff/HighOff: its defender needs both arms.
import os, re, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
WEAPONS_LUAU = os.path.join(REPO, "src", "ReplicatedStorage", "VoxelCore", "Weapons.luau")
OUT = os.environ.get("GUARDFIT_OUT") or os.path.join(tempfile.gettempdir(), "guardfit")
ROW = r"^\t\t\{.*\},$"
PITCHES = (-0.6, -0.3, 0, 0.25, 0.5)
# What a guard should look like, for the right hand, positive yaw = to the right: hand yaw, hand pitch, blade yaw, blade
# pitch, elbow bend, and how much of the aim the hand's pitch follows. The search starts here and pays for every step away.
# "Off" lines look like the ones they stand in for.
SHAPES = {
    "Longsword": {
        "Left": (-1.25, -0.75, -1.60, 1.15, 0.30, 0.4), "Right": (0.35, 0.80, 1.30, -1.50, 0.90, 0.4),
        "High": (0.30, 0.95, -1.42, 0.30, 0.47, 0.2), "Diagonal": (-0.80, 0.90, -2.10, -0.15, 0.33, 0.3),
    },
    "Katana": {
        "Left": (-1.25, -0.75, -1.60, 1.15, 0.30, 0.4), "Right": (0.35, 0.80, 1.30, -1.50, 0.90, 0.4),
        "High": (0.35, 0.95, -1.45, -0.10, 0.47, 0.3), "Diagonal": (-0.80, 0.90, -2.10, -0.15, 0.33, 0.3),
    },
    "TwinBlades": {
        "Left": (-1.25, -0.75, -1.60, 1.15, 0.30, 0.4), "Right": (0.35, 0.80, 1.30, -1.50, 0.90, 0.4),
        "High": (0.30, 0.95, -1.42, 0.30, 0.47, 0.2), "Diagonal": (-0.80, 0.90, -2.10, -0.15, 0.33, 0.3),
    },
    "Hammer": {
        "Left": (-1.65, 0.00, -0.50, 1.25, 0.40, 0.4), "Right": (0.50, 0.00, 1.00, 1.20, 0.60, 0.3),
        "High": (-0.60, 0.95, 1.60, 0.05, 0.10, 0.1), "Diagonal": (-1.55, 0.35, -0.50, 1.20, 0.20, 0.3),
    },
}

def read(path):
    with open(path, "rb") as f:
        return f.read().decode().replace("\r\n", "\n")

def run(name, template, subs):
    body = read(os.path.join(HERE, template))
    body = read(os.path.join(HERE, "common.tpl")) + body
    for key, value in {"F": os.environ.get("GUARDFIT_SHAPE", "0.08"), **subs}.items():
        body = body.replace("@%s@" % key, value)
    script = os.path.join(OUT, name + ".luau")
    with open(script, "w", newline="\n") as f:
        f.write(body)
    lune = os.environ.get("LUNE", "lune")
    done = subprocess.run([lune, "run", "tools/localtest.luau", "--script", script], cwd=REPO, capture_output=True, text=True)
    text = done.stdout + done.stderr
    with open(os.path.join(OUT, name + ".txt"), "w", newline="\n") as f:
        f.write(text)
    print(text if template != "sheet.tpl" else "")
    return done.returncode

def shape(weapon, line):
    before = os.path.join(os.environ.get("GUARDFIT_FROM", ""), "fit_%s_%s.txt" % (weapon, line))
    if os.environ.get("GUARDFIT_FROM") and os.path.exists(before):
        rows = re.findall(ROW, read(before), re.M)
        return [tuple(float(v) for v in re.findall(r"-?[\d.]+", row)) for row in rows]
    look = os.environ.get("GUARDFIT_LOOK")
    yaw, pitch, *rest, follows = [float(v) for v in look.split(",")] if look else \
        SHAPES[weapon].get(line) or SHAPES[weapon][line.replace("Off", "")]
    return [(yaw, round(pitch + follows * aim, 2), *rest) for aim in PITCHES]

def seed():
    """The shapes themselves as if they were fits, to look at them with "apply" and the film strips."""
    for weapon in SHAPES:
        for line in SHAPES[weapon]:
            for name in (line, line + "Off"):
                with open(os.path.join(OUT, "fit_%s_%s.txt" % (weapon, name)), "w", newline="\n") as f:
                    f.write("".join("\t\t{ %s },\n" % ", ".join("%.2f" % v for v in row) for row in shape(weapon, name)))
    return 0

def fit(weapon, line, seconds):
    template = "fitoff.tpl" if line == "DiagonalOff" else "fitmix.tpl" if line.endswith("Off") else "fit.tpl"
    return run("fit_%s_%s" % (weapon, line), template, {"W": weapon, "L": line, "T": seconds,
        "S": ", ".join("{ %s }" % ", ".join("%.2f" % v for v in row) for row in shape(weapon, line))})

def arena(weapon, line, seconds):
    if not os.environ.get("GUARDFIT_FROM"):
        os.environ["GUARDFIT_FROM"] = OUT
    return run("fit_%s_%s" % (weapon, line), "arena.tpl", {"W": weapon, "L": line, "T": seconds,
        "S": ", ".join("{ %s }" % ", ".join("%.2f" % v for v in row) for row in shape(weapon, line))})

def apply():
    crlf = b"\r\n" in open(WEAPONS_LUAU, "rb").read()
    text = read(WEAPONS_LUAU)
    for weapon in ["Longsword", "TwinBlades", "Katana", "Hammer"]:
        start = text.index("local %s_LINES = {" % weapon.upper())
        end = text.index("\n}\n", start)
        table = text[start:end]
        for line in re.findall(r"^\t(\w+) = \{$", table, re.M):
            result = os.path.join(OUT, "fit_%s_%s.txt" % (weapon, line))
            if not os.path.exists(result):
                continue
            rows = re.findall(ROW, read(result), re.M)
            assert len(rows) == 5, "%s holds no finished fit" % result
            a = table.index("\t%s = {\n" % line) + len("\t%s = {\n" % line)
            b = table.index("\n\t},", a)
            table = table[:a] + "\n".join(rows) + table[b:]
            print("wrote", weapon, line)
        text = text[:start] + table + text[end:]
    with open(WEAPONS_LUAU, "wb") as f:
        f.write((text.replace("\n", "\r\n") if crlf else text).encode())
    return 0

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    mode, args = sys.argv[1], sys.argv[2:]
    if mode == "fit":
        code = fit(args[0], args[1], args[2] if len(args) > 2 else "90")
    elif mode == "arena":
        code = arena(args[0], args[1], args[2] if len(args) > 2 else "1500")
    elif mode == "judge":
        code = run("judge_%s_%s" % tuple(args), "judge.tpl", {"W": args[0], "K": args[1]})
    elif mode == "seed":
        code = seed()
    elif mode == "apply":
        code = apply()
    elif mode == "duels":
        code = run("duels_%s_%s" % tuple(args), "duel.tpl", {"W": args[0], "K": args[1]})
    elif mode == "left":
        code = run("left_%s_%s_%s" % tuple(args), "left.tpl", {"W": args[0], "K": args[1], "M": args[2]})
    elif mode == "clear":
        code = run("clear_" + args[0], "clear.tpl", {"W": args[0]})
    elif mode == "sheet":
        code = run("sheet_" + args[0], "sheet.tpl", {"W": args[0]})
        subprocess.run([sys.executable, os.path.join(HERE, "sheet.py"), os.path.join(OUT, "sheet_%s.txt" % args[0]),
            os.path.join(OUT, "sheet_%s.png" % args[0])])
    elif mode == "wrong":
        code = run("wrong_" + args[0], "wrong.tpl", {"W": args[0]})
    else:
        sys.exit("unknown mode " + mode)
    sys.exit(code)
