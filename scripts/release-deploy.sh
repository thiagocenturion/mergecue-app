#!/usr/bin/env bash
# Stages (and, only with --publish, publishes) the website and the release downloads.
# Release & payments lane; docs/launch/release/distribution.md explains the hosting choice.
#
#   scripts/release-deploy.sh site                 # dry run: stage website/ into dist/site, show what would deploy
#   scripts/release-deploy.sh site --publish       # wrangler pages deploy dist/site (Cloudflare Pages)
#   scripts/release-deploy.sh dmg 1.0.0            # dry run: check dist/ artifacts, write dist/SHA256SUMS
#   scripts/release-deploy.sh dmg 1.0.0 --publish  # gh release create v1.0.0 with the DMG, zip and checksums
#
# Without --publish nothing leaves this Mac. Publishing is the owner's call: run --publish only when the owner has
# said so for this release in the current conversation.
#
# Environment: PAGES_PROJECT (default mergecue), GH_REPO (default thiagocenturion/mergecue-app), SITE_DETAILS (default
# config/site.local.conf: the owner's name, address, domain and email, filled into the staged pages only).
set -euo pipefail
cd "$(dirname "$0")/.."

pages_project="${PAGES_PROJECT:-mergecue}"
gh_repo="${GH_REPO:-thiagocenturion/mergecue-app}"
section() { printf '\n==> %s\n' "$*"; }
fail() { echo "error: $*" >&2; exit 1; }
usage() { sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 64; }

target="${1:-}"; shift || true
publish=0
args=()
for arg in "$@"; do
    case "$arg" in
        --publish) publish=1 ;;
        -h | --help) usage ;;
        *) args+=("$arg") ;;
    esac
done

stage_site() {
    local out="dist/site"
    section "Staging website/ into $out"
    rm -rf "$out"
    mkdir -p "$out"
    # Ship the public site only: no READMEs, scripts or tooling.
    rsync -a --delete \
        --exclude 'README.md' --exclude '*.sh' --exclude 'tools/' --exclude '.*' \
        website/ "$out/"
    cp docs/launch/release/site/_redirects "$out/_redirects"

    # The owner's details, before the hashes: some of them sit in inline scripts. SITE_DETAILS picks another file.
    local details="${SITE_DETAILS:-config/site.local.conf}"
    if [[ -f "$details" ]]; then
        python3 -I scripts/release-fill-site.py "$out" "$details"
    else
        echo "  no $details: the pages keep their placeholders (copy config/site.example.conf to fill them)"
    fi

    # CSP: allow exactly the inline <script> blocks the HTML contains (sha256 of each body).
    local hashes
    hashes="$(python3 -I - "$out" <<'PY'
import base64, hashlib, pathlib, re, sys
root = pathlib.Path(sys.argv[1])
found = set()
for page in root.rglob("*.html"):
    for body in re.findall(r"<script(?![^>]*\bsrc=)[^>]*>(.*?)</script>", page.read_text(encoding="utf-8"), re.S):
        found.add("'sha256-" + base64.b64encode(hashlib.sha256(body.encode("utf-8")).digest()).decode() + "'")
print(" ".join(sorted(found)))
PY
)"
    sed "s|__INLINE_SCRIPT_HASHES__|${hashes}|" docs/launch/release/site/_headers > "$out/_headers"
    echo "  inline script hashes: ${hashes:-none}"

    section "Checks"
    [[ -f "$out/index.html" ]] || fail "no index.html"
    [[ -f "$out/404.html" ]] || fail "no 404.html (Cloudflare Pages would answer wrong addresses with the homepage)"
    [[ -f "$out/version.json" ]] && python3 -I -c 'import json,sys; json.load(open(sys.argv[1]))' "$out/version.json" \
        && echo "  ok: version.json parses"
    # Text only the owner can fill in: example.com addresses and [COMPANY LEGAL NAME]-style brackets. Not in comments,
    # and not gitlab.example.com or [REDACTED], which the pages mean literally.
    local unfilled
    unfilled="$(python3 -I - "$out" <<'PY'
import collections, pathlib, re, sys
root = pathlib.Path(sys.argv[1])
pattern = re.compile(r"(?:https?://|@)example\.com|\[(?!REDACTED\])[A-Z][A-Z0-9 :,/-]{2,}\]")
for page in sorted(p for p in root.rglob("*") if p.suffix in (".html", ".xml", ".txt")):
    text = re.sub(r"<!--.*?-->", "", page.read_text(encoding="utf-8"), flags=re.S)
    found = collections.Counter(pattern.findall(text))
    if found:
        print(f"    {page.relative_to(root)}: " + ", ".join(f"{name} x{n}" for name, n in sorted(found.items())))
PY
)"
    if [[ -n "$unfilled" ]]; then
        echo "  warning: placeholders still to fill in (--publish refuses them):"; echo "$unfilled"
        (( ! publish )) || fail "the site still has placeholders; nothing was published"
    else
        echo "  ok: no placeholders"
    fi
    if grep -rIl --include='*.html' --include='*.js' '—' "$out" >/dev/null; then
        echo "  warning: em dashes in user-facing files:"; grep -rIl --include='*.html' --include='*.js' '—' "$out" | sed 's/^/    /'
    fi
    local big
    big="$(find "$out" -type f -size +25M)"
    [[ -z "$big" ]] || fail "files over Cloudflare Pages' 25 MiB limit: $big"
    echo "  $(find "$out" -type f | wc -l | tr -d ' ') files, $(du -sh "$out" | cut -f1)"

    if (( publish )); then
        section "Publishing to Cloudflare Pages project '$pages_project'"
        wrangler pages deploy "$out" --project-name "$pages_project" --branch main --commit-dirty=true
    else
        section "Dry run. To publish: scripts/release-deploy.sh site --publish"
        echo "  would run: wrangler pages deploy $out --project-name $pages_project --branch main"
    fi
}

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
    site) stage_site ;;
    dmg) release_dmg ;;
    *) usage ;;
esac
