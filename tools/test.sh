#!/bin/sh
# All unit tests, in four processes at once.   tools/test.sh
cd "$(dirname "$0")/.."; out=$(mktemp -d); code=0
for i in 1 2 3 4; do
  { tools/godot.sh 100 --headless res://tests/test_runner.tscn -- $i/4 >"$out/$i" 2>&1; echo "part $i exit $?" >>"$out/$i"; } &
done; wait
grep -hE "^FAIL|FAILED|SCRIPT ERROR|checks passed|exit|res://.*:[0-9]+" "$out"/* | grep -v "test_damaged\|load_game\|\[2\] _ready"
grep -qE "FAILED|SCRIPT ERROR|exit [1-9]" "$out"/* && code=1
rm -r "$out"; exit $code
