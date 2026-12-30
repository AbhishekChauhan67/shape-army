#!/bin/sh
# Bots play the campaign in stretches, all at once.   tools/campaign.sh [seed] [first-last ...]
cd "$(dirname "$0")/.."; s="${1:-1}"; [ $# -gt 0 ] && shift; [ $# -eq 0 ] && set -- 1-7 8-13 14-19 20-24 25-28 29-31 32-34 35-37 38-40 41-43 44-46 47-48 49-50; out=$(mktemp -d)
for part in "$@"; do from=${part%-*}
  tools/godot.sh 200 --headless res://tests/campaign_bot.tscn -- $s $from ${part#*-} >"$out/$(printf %02d $from)" 2>&1 &
done; wait
grep -hE "seed|SCRIPT ERROR|res://" "$out"/* | sed 's/ | .*//'; rm -r "$out"
