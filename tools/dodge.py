"""Reads what tools/dodge.sh collected and prints one row per opponent and blow. All times in ms."""
import sys

FLOOR = 250  # what must be left to react in
rows = {}
for path in sys.argv[1:]:
    for line in open(path, encoding="utf8", errors="replace"):
        if line.startswith("D|"):
            _, kind, weapon, move, way, mode, *rest = line.rstrip("\n").split("|")
            rows.setdefault((kind, weapon, move), {})[(mode, way)] = rest
ways, modes = ("back", "left", "right"), [m for m in ("both", "window", "reach") if any((m, "back") in r for r in rows.values())]
print(f"{'opponent':12}{'weapon':11}{'blow':10}{'windup':>7}{'seen':>6}" + "".join(f"{(w if m == 'both' else m + ' ' + w):>13}" for m in modes for w in ways) + "  worst  needs")


def cell(rest):
    if len(rest) < 5:
        return rest[0][:12]
    first, last = round(float(rest[2]) * 1000), round(float(rest[3]) * 1000)
    return f"{'*' if float(rest[5]) else ''}{first}-{last}{'w' if rest[4] == 'window' else 'r'}"


low, broken = 0, []
for key, row in sorted(rows.items()):
    failed = [r[0] for r in row.values() if r[0].startswith("error")]
    if failed:
        broken.append((key, failed[0]))
        continue
    known = [r for r in row.values() if len(r) >= 5]
    windup, sight = (round(float(known[0][i]) * 1000) for i in (0, 1)) if known else ("?", "?")
    worst = min((round(float(row[(modes[0], w)][3]) * 1000) if len(row.get((modes[0], w), [])) >= 5 else -1) for w in ways)
    low += worst < FLOOR
    print(f"{key[0]:12}{key[1]:11}{key[2]:10}{windup:>7}{sight:>6}" + "".join(f"{cell(row.get((m, w), ['-'])):>13}" for m in modes for w in ways)
          + (f"{worst:>7}" if worst >= 0 else "  never") + (f"{windup + FLOOR - worst:>7}" if 0 <= worst < FLOOR else ""))
print(f"\nWhen a roll saves the player, after the windup is first seen (w: its window saved the latest one, r: out of reach; *: some "
      f"earlier rolls save too, but not those between). worst: the latest one, rolling the worst way. needs: the windup that "
      f"would leave {FLOOR} ms.\n{low} of {len(rows) - len(broken)} blows leave less than {FLOOR} ms.")
for key, why in broken:
    print("NOT MEASURED", *key, why[:300])
sys.exit(1 if broken or not rows else 0)
