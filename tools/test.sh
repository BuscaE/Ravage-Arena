#!/usr/bin/env bash
# Local tests, one process per test module, at most JOBS at once. Usage: tools/test.sh [test name filter]; LUNE=path to lune.exe
cd "$(dirname "$0")/.." || exit 2
: "${LUNE:=lune}"; : "${JOBS:=4}"; out="$(mktemp -d)"
# Heavy modules are split into shards; every test runs exactly once.
# Largest first, so the long modules do not start last.
for f in $(ls -S src/ServerStorage/UnitTest/Cases/*.luau); do
  m="$(basename "$f" .luau)"; n=1; [ "$(wc -l < "$f")" -gt 400 ] && n=3
  case "$m" in G_*) n=6;; esac
  for k in $(seq "$n"); do echo "$m $k/$n"; done
done | xargs -P "$JOBS" -L1 sh -c 'timeout ${LIMIT:-600} "$1" run tools/localtest.luau "$4" "$2" "$5" > "$3/$4.${5%/*}.txt" 2>&1' _ "$LUNE" "${1:-}" "$out"
grep -h "^\[FAIL\]\|^\[warn\]\|^error" "$out"/*.txt | cut -c1-400
for f in "$out"/*.txt; do echo "$(basename "$f" .txt): $(tail -1 "$f")"; done
echo "slowest:"; grep -ah "ms)$" "$out"/*.txt | sed -E 's/.*> (.*) \(([0-9]+) ms\)$/\2 ms  \1/' | sort -rn | head -"${SLOW:-5}" | cut -c1-140
ran=$(grep -ho "[0-9]* run," "$out"/*.txt | awk '{s+=$1} END {print s+0}')
[ "$ran" -gt 0 ] || echo "[FAIL] no test matched: ${1:-}"
[ "$ran" -gt 0 ] && ! grep -q "^\[FAIL\]" "$out"/*.txt
