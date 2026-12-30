#!/bin/sh
# Class balance table, one process per class.   tools/matchups.sh [classes...]
cd "$(dirname "$0")/.."; out=$(mktemp -d)
[ $# -eq 0 ] && set -- infantry spearman cavalry archer shield_guard knight
for c in "$@"; do
  tools/godot.sh 120 --headless res://tests/benchmark.tscn -- matchups $c >"$out/$c" 2>&1 &
done; wait
cat "$out"/* | grep -E ":|ERROR" | grep -v Engine; rm -r "$out"
