#!/usr/bin/env bash
# Puts the notarized DMG in dist/ on the private draft release "Test build", replacing the one there, for the owner's
# other Macs (D144). A draft is visible only to people who can write to this repository, and nothing goes into git.
#
#   scripts/release.sh && scripts/test-build.sh
#   scripts/test-build.sh --check      # show what is there, change nothing
#
# On the other Mac: github.com/thiagocenturion/mergecue-app/releases, signed in, or
#   gh release download test-build -R thiagocenturion/mergecue-app -p MergeCue-test.dmg --clobber
set -euo pipefail
cd "$(dirname "$0")/.."
repo="${GH_REPO:-thiagocenturion/mergecue-app}"
fail() { echo "error: $*" >&2; exit 1; }

show() { gh release view test-build -R "$repo" --json isDraft,assets,body --jq '"draft: \(.isDraft)", (.assets[] | "\(.name) \(.size / 1048576 | floor) MB, \(.updatedAt)"), .body'; }
[[ "$(gh release view test-build -R "$repo" --json isDraft --jq .isDraft)" == true ]] || fail "the release test-build is not a draft"
[[ "${1:-}" != --check ]] || { show; exit 0; }

info="dist/MergeCue.app/Contents/Info.plist"
[[ -f "$info" ]] || fail "no dist/MergeCue.app (run scripts/release.sh)"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$info")"
dmg="dist/MergeCue-$version.dmg"
xcrun stapler validate -q "$dmg" >/dev/null || fail "$dmg is not notarized"
[[ -z "$(git status --porcelain Sources App project.yml)" ]] || fail "uncommitted app code: the note on the release would name the wrong commit"
up="$(mktemp -d)"; trap 'rm -rf "$up"' EXIT
cp "$dmg" "$up/MergeCue-test.dmg"
gh release upload test-build "$up/MergeCue-test.dmg" --clobber -R "$repo"
gh release edit test-build -R "$repo" --draft --notes "Notarized test build of $version for the owner's own Macs. One file, replaced each time. Repository at $(git rev-parse --short HEAD) ($(date +%F))." >/dev/null
show
