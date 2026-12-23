#!/usr/bin/env bash
# Publishes the release downloads, only with --publish. The website is in its own repository, mergecue-web, next to this
# one (or in WEBSITE_DIR); "site" runs its tools/deploy.sh.
# Release & payments lane; docs/launch/release/distribution.md explains the hosting choice.
#
#   scripts/release-deploy.sh site                 # mergecue-web: tools/deploy.sh, a dry run
#   scripts/release-deploy.sh site --publish       # mergecue-web: tools/deploy.sh --publish
#   scripts/release-deploy.sh dmg 1.0.0            # dry run: check dist/ artifacts, write dist/SHA256SUMS
#   scripts/release-deploy.sh dmg 1.0.0 --publish  # gh release create v1.0.0 with the DMG, zip and checksums
#
# Without --publish nothing leaves this Mac. Publishing is the owner's call: run --publish only when the owner has
# said so for this release in the current conversation.
#
# Environment: GH_REPO (default thiagocenturion/mergecue-app), WEBSITE_DIR (default ../mergecue-web).
set -euo pipefail
cd "$(dirname "$0")/.."

gh_repo="${GH_REPO:-thiagocenturion/mergecue-app}"
section() { printf '\n==> %s\n' "$*"; }
fail() { echo "error: $*" >&2; exit 1; }
usage() { sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 64; }

target="${1:-}"; shift || true
[[ "$target" != site ]] || exec "${WEBSITE_DIR:-../mergecue-web}/tools/deploy.sh" "$@"
publish=0
args=()
for arg in "$@"; do
    case "$arg" in
        --publish) publish=1 ;;
        -h | --help) usage ;;
        *) args+=("$arg") ;;
    esac
done

release_dmg() {
    local version="${args[0]:-}"
    [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "usage: $0 dmg <version, e.g. 1.0.0> [--publish]"
    local dmg="dist/MergeCue-$version.dmg" zip="dist/MergeCue-$version.zip"
    [[ -f "$dmg" && -f "$zip" ]] || fail "missing $dmg or $zip (run scripts/release.sh first)"

    section "Verifying artifacts"
    scripts/release-verify.sh "$version"

    section "Preparing upload set"
    local up="dist/upload-$version"
    rm -rf "$up"; mkdir -p "$up"
    cp "$dmg" "$zip" "$up/"
    cp "$dmg" "$up/MergeCue.dmg"   # stable name behind .../releases/latest/download/MergeCue.dmg
    (cd "$up" && shasum -a 256 MergeCue-"$version".dmg MergeCue-"$version".zip MergeCue.dmg > SHA256SUMS)
    cat "$up/SHA256SUMS"
    local notes="docs/launch/release/notes/$version.md"
    if [[ -f "$notes" ]]; then
        # The notes sell Pro only when the app does: without a licensing key the paragraph before FALLBACK is replaced.
        local key
        key="$(/usr/libexec/PlistBuddy -c 'Print :MCLicensingRCPublicKey' dist/MergeCue.app/Contents/Info.plist 2>/dev/null || true)"
        python3 -I - "$notes" "$up/notes.md" "$key" <<'PY'
import pathlib, re, sys
source, target, key = sys.argv[1:4]
text = pathlib.Path(source).read_text(encoding="utf-8")
paragraph = r'[^\n]+\n<!-- FALLBACK \(licensing off\): replace the paragraph above with: "(.*?)" -->'
if key:
    text = re.sub(r"\n<!--.*?-->", "", text, flags=re.S)
else:
    text, count = re.subn(paragraph, lambda match: match.group(1), text)
    if count != 1 and re.search(r"\bPro\b", text):
        sys.exit(f"error: this app is free, but {source} mentions Pro and has no FALLBACK paragraph")
pathlib.Path(target).write_text(text, encoding="utf-8")
print("  release notes: " + ("with the plans" if key else "free launch"))
PY
        notes="$up/notes.md"
    else
        echo "  warning: no release notes at $notes (gh will get a one-line body)"
    fi

    if (( publish )); then
        section "Publishing GitHub release v$version on $gh_repo"
        local note_args=(--notes "MergeCue $version")
        [[ -f "$notes" ]] && note_args=(--notes-file "$notes")
        gh release create "v$version" --repo "$gh_repo" --title "MergeCue $version" "${note_args[@]}" \
            "$up/MergeCue-$version.dmg" "$up/MergeCue-$version.zip" "$up/MergeCue.dmg" "$up/SHA256SUMS"
        echo "  latest: https://github.com/$gh_repo/releases/latest/download/MergeCue.dmg"
    else
        section "Dry run. To publish: scripts/release-deploy.sh dmg $version --publish"
        echo "  would run: gh release create v$version --repo $gh_repo --title \"MergeCue $version\" <dmg> <zip> MergeCue.dmg SHA256SUMS"
    fi
}

case "$target" in
    dmg) release_dmg ;;
    *) usage ;;
esac
