#!/usr/bin/env bash
# Runs one of the scripts here in parallel shards and collects what they print. Needs env.sh of the toolchain sourced.
#   tools/ai/run.sh bouts out.txt 6 kinds=Raider,Brute who=-,Aggressive styles=Masher,Blocker skills=Average seeds=8 secs=40
#   python tools/ai/bouts.py out.txt [columns of the key to group by: 0 kind, 1 personality, 2 style, 3 skill]
# In a script, __K__ of __N__ is the shard and __name__ the value of name=value.
cd "$(dirname "$0")/../.." || exit 2
script="tools/ai/$1.luau"; out="$2"; n="$3"; shift 3
tmp="$out.d"; mkdir -p "$tmp"; rm -f "$tmp"/*; values=() # what is there so far: cat out.txt.d/*.txt
for pair in "$@"; do values+=(-e "s#__${pair%%=*}__#${pair#*=}#g"); done
for k in $(seq "$n"); do
  sed -e "s/__K__/$k/g" -e "s/__N__/$n/g" "${values[@]}" "$script" > "$tmp/$k.luau"
  (timeout "${LIMIT:-900}" "$LUNE" run tools/localtest.luau --script "$(cygpath -m "$tmp/$k.luau")" > "$tmp/$k.txt" 2>&1) &
done; wait
cat "$tmp"/*.txt > "$out"; rm -rf "$tmp"
