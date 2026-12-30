#!/bin/sh
# Plays the real game, three windows at a time (more would starve each other).
#   tools/playtest.sh <screenshot dir> [parts...]
cd "$(dirname "$0")/.."; shots="$1"; shift; mkdir -p "$shots"; out=$(mktemp -d)
[ $# -eq 0 ] && set -- campaign result sandbox levels levels2 screens
printf '%s\n' "$@" | xargs -P 3 -I{} sh -c 'tools/godot.sh 90 res://tests/playtest.tscn -- "$1" {} >"$2/{}" 2>&1; echo "{} exit $?" >>"$2/{}"' _ "$shots" "$out"
grep -hE "FAIL|STALLED|STOPPED|SCRIPT ERROR|res://.*:[0-9]+|checks,|fps average|exit [0-9]" "$out"/*; rm -r "$out"
