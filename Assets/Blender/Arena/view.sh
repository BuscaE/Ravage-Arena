#!/bin/bash
# Pictures of a layout from exactly the parts that the game builds:
#   view.sh <arena> <layout> <trap set> <share> <view[,view]> [more arguments of view_arena.py]
# WITHOUT=HallCeiling leaves a piece out, to look in from above. DOORS=0.6 opens all doors so far.
# SEED=7 shows what the game draws from that number at that danger (DANGER=0.5): traps, entrances and what stands on the plots; the trap
# set is not looked at then. Without it: the layout as it was drawn by hand.
# Writes <layout>_<view>.png into $OUT (default: .). A view "x" is free: give --eye, --to and --cast.
set -e
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/../../.." && pwd); out=${OUT:-.}
[ -n "$LUNE" ] || { echo "LUNE is not set: source the toolchain's env.sh"; exit 1; }
arena=$1; layout=$2; set=$3; share=$4; views=$5; shift 5
script=$out/dump_$layout.luau; parts=$out/parts_$layout.txt
{ echo "local WHAT = { arena = \"$arena\", layout = \"$layout\", set = $set, share = $share, without = \"$WITHOUT\", doors = ${DOORS:-0}, seed = ${SEED:-0}, danger = ${DANGER:-0.5} }"; cat "$here/dump_arena.luau"; } > "$script"
cd "$root"; "$LUNE" run tools/localtest.luau --script "$(cygpath -m "$script")" > "$parts" 2>&1 || true
grep -- "-- COUNT" "$parts" || { tail -5 "$parts"; exit 1; }
[ "$views" = none ] && exit 0
cd "$here"
for v in ${views//,/ }; do
  ../blender.sh view_arena.py -- --parts "$(cygpath -m "$parts")" --out "$(cygpath -m "$out/${layout}_$v.png")" --view $v "$@" 2>&1 | grep "VIEW_OK\|rror\|Traceback\|line"
done
