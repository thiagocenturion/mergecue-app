#!/bin/sh
# Build one hero clip from a list of real app renders: slow zoom on each frame, crossfades between them.
#
#   website/tools/make-clips.sh OUT_BASE FRAME_SPEC FRAME_SPEC ...
#
# OUT_BASE is the path without extension, e.g. website/assets/clips/scene-1. Writes OUT_BASE.mp4 (H.264),
# OUT_BASE.webm (VP9) and OUT_BASE.jpg (poster, the first frame). Frame specs (see compose-frame.py):
#   window:render.png    float:popover.png    sheet:sheet.png@window.png
#
# Tunables (environment): HOLD seconds per frame including the fade (default 2.2), FADE seconds (0.7),
# ZOOM total zoom per frame (0.035), CRF for H.264 (27), VP9_CRF (42).
# Needs ffmpeg with libx264 and libvpx-vp9, and python3 with Pillow.
set -eu

if [ $# -lt 3 ]; then
  echo "usage: $0 OUT_BASE FRAME_SPEC FRAME_SPEC [...]" >&2
  exit 64
fi

out="$1"; shift
here=$(cd "$(dirname "$0")" && pwd)
hold="${HOLD:-2.2}"
fade="${FADE:-0.7}"
zoom="${ZOOM:-0.035}"
crf="${CRF:-27}"
vp9crf="${VP9_CRF:-42}"
fps=30
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

frames=$(awk -v h="$hold" -v f=$fps 'BEGIN { printf "%d", h * f }')
inputs=""
filters=""
n=0
for spec in "$@"; do
  python3 "$here/compose-frame.py" "$spec" "$work/f$n.png"
  # One still image in; zoompan emits all the frames for its hold.
  inputs="$inputs -i $work/f$n.png"
  # Alternate the drift direction so consecutive frames do not slide the same way.
  if [ $((n % 2)) -eq 0 ]; then px="iw/2-(iw/zoom/2)+on*0.15"; else px="iw/2-(iw/zoom/2)-on*0.15"; fi
  filters="$filters[$n:v]scale=3200:2000,zoompan=z='1+$zoom*on/$frames':x='$px':y='ih/2-(ih/zoom/2)':d=$frames:s=1600x1000:fps=$fps,setsar=1,format=yuv420p[v$n];"
  n=$((n + 1))
done

# Chain the crossfades.
last="v0"
i=1
while [ $i -lt $n ]; do
  offset=$(awk -v h="$hold" -v f="$fade" -v i=$i 'BEGIN { printf "%.3f", i * (h - f) }')
  filters="$filters[$last][v$i]xfade=transition=fade:duration=$fade:offset=$offset[x$i];"
  last="x$i"
  i=$((i + 1))
done
filters="${filters%;}"

mkdir -p "$(dirname "$out")"
# shellcheck disable=SC2086
ffmpeg -hide_banner -loglevel error -y $inputs -filter_complex "$filters" -map "[$last]" -an \
  -c:v libx264 -preset slow -crf "$crf" -pix_fmt yuv420p -movflags +faststart "$out.mp4"
ffmpeg -hide_banner -loglevel error -y -i "$out.mp4" -an -c:v libvpx-vp9 -b:v 0 -crf "$vp9crf" -row-mt 1 \
  -deadline good -cpu-used 2 "$out.webm"
ffmpeg -hide_banner -loglevel error -y -i "$out.mp4" -frames:v 1 -q:v 4 "$out.jpg"
ls -l "$out.mp4" "$out.webm" "$out.jpg" | awk '{ print $5, $NF }'
