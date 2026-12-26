#!/bin/sh
# Runs tests on a copy of a commit, so that work can go on in the tree meanwhile: tools/apart.sh <empty folder> [module] [filter]
set -e
here=$(cd "$(dirname "$0")/.." && pwd)
to=$1; shift
[ -e "$to" ] && { echo "$to exists already"; exit 2; }
mkdir -p "$to"
git -C "$here" archive HEAD | tar -x -C "$to"
exec "$to/tools/test.sh" "$@"
