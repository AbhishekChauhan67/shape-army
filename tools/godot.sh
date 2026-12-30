#!/bin/sh
# Runs Godot on this project with a time limit, so a broken script can never
# leave it hanging.   tools/godot.sh <seconds> [godot arguments...]
GODOT="${GODOT:-/Applications/Godot_mono.app/Contents/MacOS/Godot}"
limit="$1"; shift
exec perl -e 'alarm shift; exec @ARGV' "$limit" "$GODOT" --path "$(dirname "$0")/.." "$@" </dev/null
