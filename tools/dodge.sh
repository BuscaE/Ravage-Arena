#!/usr/bin/env bash
# Can the opponents' blows be dodged on sight? Every opening blow of every opponent, struck by its own brain at a player who
# rolls back, left or right so long after the windup shows on their screen. Prints the last moment that still saves them.
#   tools/dodge.sh [opponents, comma separated] [ms each way, 80] [both|window|reach|both,window,reach] [windup in ms]
# windup: draws every blow back for so long, to see what would be enough. window: the roll does not carry the body; reach: the roll has no window. Needs env.sh of the toolchain sourced. JOBS=6
cd "$(dirname "$0")/.." || exit 2
tmp="$(mktemp -d)"; n="${JOBS:-6}"
for k in $(seq "$n"); do
  sed -e "s/__K__/$k/g" -e "s/__N__/$n/g" -e "s/__KINDS__/${1:-all}/g" -e "s/__LATENCY__/${2:-80} \/ 1000/g" -e "s/__MODES__/${3:-both}/g" -e "s/__WINDUP__/${4:+$4 \/ 1000}/g" -e "s/, \$/, nil/" tools/dodge.luau > "$tmp/$k.luau"
  (timeout "${LIMIT:-1700}" "$LUNE" run tools/localtest.luau --script "$(cygpath -m "$tmp/$k.luau")" > "$tmp/$k.txt" 2>&1; echo "end $?" >> "$tmp/$k.txt") &
done; wait
grep -L "^end 0" "$tmp"/*.txt | while read -r f; do echo "a shard failed: $(tail -3 "$f" | cut -c1-300)"; done
python tools/dodge.py "$tmp"/*.txt; rm -rf "$tmp"
