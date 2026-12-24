#!/bin/zsh
# Trims and encodes the app's screen guide videos (D132) from the masters that
#   node docs/launch/gtm/capture-loops.mjs --guides [--scheme dark]
# writes to dist/launch-assets/guides/<light|dark>/. Output: Sources/MergeCueUI/Resources/Guides/
# guide-<clip>-<scheme>.mp4 (HEVC, 1080x1080, no sound) and .jpg (the frame shown with Reduce Motion).
#   scripts/encode-guides.sh [masters-dir] [clip ...]
set -euo pipefail
cd "$(dirname "$0")/.."
masters="${1:-dist/launch-assets/guides}"
[[ $# -gt 0 ]] && shift
out="Sources/MergeCueUI/Resources/Guides"
mkdir -p "$out"

# clip | master | start | end (0 = the master's end) | still at (seconds into the clip)
clips=(
  "needs-you|needs-you|0|0|4"
  "notifications|notifications|0|0|14"
  "red-ci|red-ci|0|0|21"
  "handoff|handoff|0|0|24"
  "handoff-prompt|handoff-prompt|0|0|20"
  "prompts|prompts|0|18.6|12"
  "review-ai|review-ai|0|0|18"
  "review-ai-prompt|review-ai-prompt|0|0|24"
  "fix-all|fix-all|0|0|10"
  "patch|patch|0|0|2"
  "send-back|send-back|0|0|14"
  "approve|approve|0|0|8"
  "checkout|checkout|0|0|8"
  "thread|thread|0|0|5"
  "providers|providers|0|0|5"
  "rule|rules|0|4.6|4"
  "rule-proposal|rules|4.9|0|1.5"
  "digest|digest|0|0|3"
  "quiet|quiet|0|0|8"
)

encode() {
  local clip=$1 master=$2 start=$3 end=$4 still=$5 scheme=$6
  local in="$masters/$scheme/$master.mp4" name="$out/guide-$clip-$scheme"
  # The scenes' own background, so the square around a scene can't be seen.
  local bg=$([[ $scheme == dark ]] && echo "0x${GUIDE_DARK:-0A1020}" || echo "0x${GUIDE_LIGHT:-F4F5FB}")
  local full=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$in")
  [[ $end == 0 ]] && end=$full
  local length=$(( end - start ))
  # The scene's outer 28 px melt into the background, so nothing that crosses its edge is cut in a hard line.
  local edge="min(min(X,W-1-X),min(Y,H-1-Y))"
  local vf="[0:v]fps=30,scale=1080:1080:force_original_aspect_ratio=decrease:force_divisible_by=2:flags=lanczos,format=yuv420p,split[v0][s];[v0]format=yuva420p[v]"
  vf+=";[s]trim=end_frame=1,format=gray,geq=lum='255*clip(${edge}/28,0,1)',loop=-1:1:0[mask];[v][mask]alphamerge[soft]"
  vf+=";color=${bg}:s=1080x1080:r=30[bg];[bg][soft]overlay=(W-w)/2:(H-h)/2:shortest=1"
  # Fades from and to the background hide the seam of the loop.
  vf+=",fade=t=in:st=0:d=0.3:color=${bg},fade=t=out:st=$(( length - 0.35 )):d=0.35:color=${bg},format=yuv420p"
  ffmpeg -y -loglevel error -ss "$start" -t "$length" -i "$in" -an -filter_complex "$vf" -t "$length" \
    -c:v libx265 -tag:v hvc1 -crf 32 -preset medium -x265-params log-level=error:keyint=300:pools=4 -movflags +faststart "$name.mp4"
  ffmpeg -y -loglevel error -ss "$still" -i "$name.mp4" -frames:v 1 -q:v 4 "$name.jpg"
  echo "$clip $scheme: ${length%.*} s, $(( $(stat -f %z "$name.mp4") / 1024 )) KB"
}

failed=$(mktemp -u)
for scheme in light dark; do
  for spec in $clips; do
    f=("${(@s:|:)spec}")
    [[ $# -gt 0 && -z "${(M)@:#$f[1]}" ]] && continue
    { encode "${f[@]}" $scheme || touch "$failed"; } &
    # Three encoders at a time: x265 already uses several cores each.
    while (( $(jobs -r | wc -l) >= 3 )); do sleep 0.2; done
  done
done
wait
if [[ -e "$failed" ]]; then rm -f "$failed"; echo "Some clips failed." >&2; exit 1; fi
du -sh "$out"
