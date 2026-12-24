#!/usr/bin/env bash
# Writes site/version.json in ../mergecue-web, or in WEBSITE_DIR (the update feed read by "Check for Updates", docs/launch/release/updates.md) from a
# built release: version and build from dist/MergeCue.app, sha256 of dist/MergeCue-<version>.dmg, today's date.
# Release & payments lane. Local file only; publishing is mergecue-web's tools/deploy.sh --publish.
#
#   scripts/release-version-json.sh            # from dist/
#   scripts/release-version-json.sh --check    # print what would be written, change nothing
set -euo pipefail
cd "$(dirname "$0")/.."

feed="${WEBSITE_DIR:-../mergecue-web}/site/version.json"
repo="${GH_REPO:-thiagocenturion/mergecue-app}"
info="dist/MergeCue.app/Contents/Info.plist"
[[ -f "$info" ]] || { echo "error: no dist/MergeCue.app (run scripts/release.sh)" >&2; exit 1; }
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$info")"
build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$info")"
minimum="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$info")"
dmg="dist/MergeCue-$version.dmg"
[[ -f "$dmg" ]] || { echo "error: no $dmg" >&2; exit 1; }
sha="$(shasum -a 256 "$dmg" | cut -d' ' -f1)"

json="$(python3 -I - "$version" "$build" "$minimum" "$sha" "$repo" <<'PY'
import datetime, json, sys
version, build, minimum, sha, repo = sys.argv[1:6]
print(json.dumps({
    "schema": 1,
    "version": version,
    "build": int(build),
    "minimumSystemVersion": minimum,
    "downloadURL": f"https://github.com/{repo}/releases/download/v{version}/MergeCue-{version}.dmg",
    "sha256": sha,
    "releaseNotesURL": f"https://github.com/{repo}/releases/tag/v{version}",
    "date": datetime.date.today().isoformat(),
}, indent=2))
PY
)"

if [[ "${1:-}" == "--check" ]]; then
    echo "$json"
else
    [[ -d "$(dirname "$feed")" ]] || { echo "error: no website repository for $feed (clone mergecue-web next to this folder)" >&2; exit 1; }
    printf '%s\n' "$json" > "$feed"
    echo "wrote $feed for $version ($build)"
fi
