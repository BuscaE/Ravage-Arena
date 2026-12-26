#!/usr/bin/env bash
# Runs a script in a headless Blender and shows only what matters. BLENDER=path Assets/Blender/blender.sh <script.py> [-- arguments]
: "${BLENDER:=/c/Program Files/Blender Foundation/Blender 5.3/blender.exe}"
out="$("$BLENDER" --background --factory-startup --python-exit-code 1 --python "$@" 2>&1)"; code=$?
echo "$out" | grep -vE "^(Blender 5|Blender quit|Info: |Saved: |Time: |Fra:|[0-9:. ]+ (render|blend|reports|bke) )|^\s*$"
exit $code
