#!/usr/bin/env bash
# Strict type check. Usage: LSP=path/luau-lsp DEFS=path/globalTypes.d.luau tools/check.sh [path under src]
cd "$(dirname "$0")/.." || exit 2
: "${LSP:=luau-lsp}"; map="$(mktemp)"; python tools/sourcemap.py "$(cygpath -m "$map" 2>/dev/null || echo "$map")"
"$LSP" analyze --definitions="$DEFS" --sourcemap="$(cygpath -m "$map" 2>/dev/null || echo "$map")" --ignore='**/UnitTest/**' "${1:-src}" 2>/dev/null |
  sed -E 's#^.*[\\/]src[\\/]##; s# \[game[^]]*\]##' | grep -E "Error|Warning|Unused|[a-z]+\.luau"
