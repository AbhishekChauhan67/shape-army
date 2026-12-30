#!/bin/sh
# Records the trailer from the real game and encodes it.
#   tools/promo/make.sh [out.mp4] [fps] [minimized]     needs Xcode's command line tools
cd "$(dirname "$0")/../.."
out="${1:-builds/shape-legion-promo.mp4}"; fps="${2:-60}"; tmp=$(mktemp -d)
[ -e override.cfg ] && { echo "override.cfg exists, please move it away first"; exit 1; }
trap 'rm -rf "$tmp" override.cfg' EXIT INT TERM
# Movies take their size from the project settings, so change them for this run only.
printf '[display]\n\nwindow/size/viewport_width=1920\nwindow/size/viewport_height=1080\n' > override.cfg
swiftc -O tools/promo/encode.swift -o "$tmp/encode" &
# Works with the window covered or minimized too: promo.gd draws those frames itself.
caffeinate -du tools/godot.sh 500 --windowed --resolution 1920x1080 --write-movie "$tmp/a.avi" --fixed-fps "$fps" --quit-after $((fps * 30)) res://tools/promo/promo.tscn -- "$3" >"$tmp/log" 2>&1
grep -E "SCRIPT ERROR|res://|recorded" "$tmp/log"; wait
drawn=$(sed -n 's/^\([0-9]*\) frames at .*/\1/p' "$tmp/log")
covered=$(sed -n 's/^covered frames: //p' "$tmp/log"); echo "drawn normally ${drawn:-0}, while covered ${covered:-0}"
drawn=$((${drawn:-0} + ${covered:-0}))
[ "${drawn:-0}" -ge $((fps * 30 - 2)) ] || { echo "only ${drawn:-0} of $((fps * 30)) frames were drawn"; exit 1; }
"$tmp/encode" "$tmp/a.avi" "$tmp/out.mp4" "$fps" 14000000 && mv "$tmp/out.mp4" "$out" && echo "saved $out"
