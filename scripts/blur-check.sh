#!/usr/bin/env bash
# Checks that the header blur has no colour of its own on this macOS (D138): builds scripts/blur-probe with the app's
# BackdropBlur.swift, prints the layers macOS made and exits 1 when it fell back to Apple's tinted material.
#   scripts/blur-check.sh [OUT_DIR]     # with OUT_DIR the window shows on screen and is photographed
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
swiftc -swift-version 6 -default-isolation MainActor Sources/MergeCueUI/Components/BackdropBlur.swift scripts/blur-probe/main.swift -o "$work/blur-probe"
[[ -n "${1:-}" ]] || exec "$work/blur-probe"
mkdir -p "$1"
"$work/blur-probe" --on-screen >"$1/blur.txt" & probe=$!
sleep 6; screencapture -x "$1/blur.png" || true
result=0; wait "$probe" || result=$?
cat "$1/blur.txt"
exit "$result"
