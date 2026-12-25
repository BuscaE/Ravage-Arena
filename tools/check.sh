#!/usr/bin/env bash
# Strict type check of src/ (tests excluded). LSP=path/luau-lsp DEFS=path/globalTypes.d.luau tools/check.sh
# Exit 1 if there are findings, 2 if the analyzer itself did not run.
cd "$(dirname "$0")/.." || exit 2
native() { cygpath -m "$1" 2>/dev/null || echo "$1"; }
: "${LSP:=luau-lsp}"; tmp="$(mktemp -d)"
python tools/sourcemap.py "$(native "$tmp/map.json")" || exit 2
"$LSP" analyze --definitions="$DEFS" --sourcemap="$(native "$tmp/map.json")" --ignore='**/UnitTest/**' src > "$tmp/out.txt" 2>&1
grep -q "Loading definitions file" "$tmp/out.txt" || { cat "$tmp/out.txt"; echo "analyzer did not run"; exit 2; }
grep -vE "^\[(INFO|WARN)\]" "$tmp/out.txt" | sed -E 's#^.*[\\/]src[\\/]##; s# ?\[game[^]]*\]##' | cut -c1-"${WIDTH:-260}" > "$tmp/found.txt"
cat "$tmp/found.txt"; echo "$(grep -c "\.luau(" "$tmp/found.txt") findings"
[ ! -s "$tmp/found.txt" ]
