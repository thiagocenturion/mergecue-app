#!/usr/bin/env bash
# Read-only checks of a release in dist/: signatures, notarization tickets, Gatekeeper, architectures, Info.plist
# version and licensing configuration, DMG contents, checksums, and the website's version.json (../mergecue-web, or WEBSITE_DIR).
# Release & payments lane. Never uploads or changes anything (it mounts the DMG read-only).
#
#   scripts/release-verify.sh            # version read from dist/MergeCue.app
#   scripts/release-verify.sh 1.0.0      # expects dist/MergeCue-1.0.0.{dmg,zip}
#
# Exit status 1 on the first hard failure; warnings (licensing off, version.json mismatch) don't fail.
set -euo pipefail
cd "$(dirname "$0")/.."

ok() { echo "  ok: $*"; }
warn() { echo "  warning: $*"; }
fail() { echo "  FAIL: $*" >&2; exit 1; }
section() { printf '\n==> %s\n' "$*"; }
plist() { /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null || true; }

app="dist/MergeCue.app"
info="$app/Contents/Info.plist"
[[ -d "$app" ]] || fail "no $app (run scripts/release.sh)"
version="${1:-$(plist "$info" CFBundleShortVersionString)}"
build="$(plist "$info" CFBundleVersion)"
dmg="dist/MergeCue-$version.dmg"
zip="dist/MergeCue-$version.zip"

section "Bundle"
[[ "$(plist "$info" CFBundleShortVersionString)" == "$version" ]] || fail "app is $(plist "$info" CFBundleShortVersionString), expected $version"
ok "MergeCue $version ($build), minimum macOS $(plist "$info" LSMinimumSystemVersion)"
[[ "$version" == 0.* ]] && warn "pre-1.0 version number"
for binary in "$app/Contents/MacOS/MergeCue" "$app/Contents/MacOS/mergecue-mcp"; do
    archs="$(lipo -archs "$binary")"
    [[ "$archs" == *arm64* && "$archs" == *x86_64* ]] || fail "$binary is not universal ($archs)"
done
ok "universal (arm64 + x86_64)"
# F3: shipped binaries are stripped (a Release build without DEPLOYMENT_POSTPROCESSING keeps ~450,000 symbols in
# MergeCue and ~156,000 in mergecue-mcp; stripped, what's left is mostly the imports dyld binds).
for binary in "$app/Contents/MacOS/MergeCue" "$app/Contents/MacOS/mergecue-mcp"; do
    symbols="$(nm -a "$binary" 2>/dev/null | wc -l | tr -d ' ')"
    (( symbols <= ${MAX_RELEASE_SYMBOLS:-20000} )) || fail "$binary is not stripped ($symbols symbols)"
done
ok "stripped ($(du -sh "$app" | cut -f1 | tr -d " ") app)"
dsyms="dist/MergeCue-$version-dSYMs.zip"
[[ -f "$dsyms" ]] && ok "dSYMs kept privately: $dsyms" || warn "no $dsyms (crash reports can't be symbolicated)"
key="$(plist "$info" MCLicensingRCPublicKey)"; checkout="$(plist "$info" MCLicensingCheckoutURL)"
if [[ -n "$key" && "$checkout" == https://* ]]; then
    ok "licensing: ON, checkout $checkout"
    [[ "$checkout" == *sandbox* ]] && fail "the checkout URL looks like a sandbox link"
else
    warn "licensing: OFF (free build: every feature open, no license checks)"
fi
feed="$(plist "$info" MCUpdateFeedURL)"
[[ -n "$feed" ]] && ok "update feed $feed" || warn "no MCUpdateFeedURL (Check for Updates not configured)"
support="$(plist "$info" MCSupportEmail)"
[[ -n "$support" ]] && ok "support address $support" || warn "no support address in the app"
ok "copyright: $(plist "$info" NSHumanReadableCopyright)"

section "Signatures"
codesign --verify --deep --strict "$app" || fail "codesign --verify failed"
for binary in "$app" "$app/Contents/MacOS/mergecue-mcp"; do
    details="$(codesign -dvvv "$binary" 2>&1)"
    grep -q '^Authority=Developer ID Application: .*(TTSKDZ455K)' <<<"$details" || fail "$binary not Developer ID signed"
    grep -q '^Timestamp=' <<<"$details" || fail "$binary has no secure timestamp"
    grep -q 'flags=.*runtime' <<<"$details" || fail "$binary lacks the hardened runtime"
    if grep -q 'get-task-allow' <<<"$(codesign -d --entitlements - --xml "$binary" 2>/dev/null)"; then
        fail "$binary carries get-task-allow"
    fi
done
if grep -q '<key>' <<<"$(codesign -d --entitlements - --xml "$app/Contents/MacOS/mergecue-mcp" 2>/dev/null)"; then
    fail "mergecue-mcp carries entitlements; it must have none (App/mergecue-mcp.entitlements)"
fi
ok "Developer ID, timestamp, hardened runtime, no get-task-allow (app + mergecue-mcp), no helper entitlements"

section "Notarization and Gatekeeper"
xcrun stapler validate -q "$app" >/dev/null 2>&1 || fail "app has no stapled ticket"
spctl --assess --type execute "$app" 2>/dev/null || fail "Gatekeeper rejects the app"
ok "app: stapled, $(spctl --assess --type execute --verbose=4 "$app" 2>&1 | grep source= | sed 's/source=//')"
if [[ -f "$dmg" ]]; then
    grep -q '^Authority=Developer ID Application' <<<"$(codesign -dvvv "$dmg" 2>&1)" || fail "DMG is not signed"
    xcrun stapler validate -q "$dmg" >/dev/null 2>&1 || fail "DMG has no stapled ticket"
    spctl --assess --type open --context context:primary-signature "$dmg" 2>/dev/null || fail "Gatekeeper rejects the DMG"
    hdiutil verify -quiet "$dmg" 2>/dev/null || fail "DMG checksum invalid"
    ok "DMG: signed, stapled, accepted, checksum valid"
    mnt="$(mktemp -d)"
    hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mnt" "$dmg"
    trap 'hdiutil detach -quiet "$mnt" 2>/dev/null || true' EXIT
    [[ -d "$mnt/MergeCue.app" ]] || fail "DMG has no MergeCue.app"
    [[ "$(readlink "$mnt/Applications")" == "/Applications" ]] || fail "DMG has no /Applications link"
    [[ "$(plist "$mnt/MergeCue.app/Contents/Info.plist" CFBundleVersion)" == "$build" ]] || fail "DMG app build differs from dist/MergeCue.app"
    xcrun stapler validate -q "$mnt/MergeCue.app" >/dev/null 2>&1 || fail "app inside the DMG is not stapled"
    [[ -d "$mnt/.background" ]] && ok "DMG has a background" || warn "DMG has no background image (plain Finder window)"
    ok "DMG contains MergeCue.app (stapled, build $build) and the /Applications link"
    hdiutil detach -quiet "$mnt"; trap - EXIT
else
    warn "no $dmg"
fi
if [[ -f "$zip" ]]; then
    grep -q '^MergeCue.app/Contents/Info.plist$' <<<"$(unzip -Z1 "$zip")" && ok "zip contains MergeCue.app" || fail "zip layout unexpected"
else
    warn "no $zip"
fi

section "Checksums"
sha=""
for f in "$dmg" "$zip"; do
    [[ -f "$f" ]] || continue
    line="$(shasum -a 256 "$f")"; echo "  $line  ($(stat -f %z "$f") bytes)"
    [[ "$f" == "$dmg" ]] && sha="${line%% *}"
done

feed="${WEBSITE_DIR:-../mergecue-web}/site/version.json"
section "The website's version.json"
if [[ -f "$feed" ]]; then
    python3 -I - "$feed" "$version" "$build" "$sha" <<'PY'
import json, sys
path, version, build, sha = sys.argv[1:5]
feed = json.load(open(path))
problems = []
for field in ("version", "build", "minimumSystemVersion", "downloadURL", "sha256", "releaseNotesURL", "date"):
    if field not in feed:
        problems.append(f"missing {field}")
if feed.get("version") != version:
    problems.append(f"version {feed.get('version')} != {version}")
if str(feed.get("build")) != build:
    problems.append(f"build {feed.get('build')} != {build}")
if sha and feed.get("sha256") != sha:
    problems.append("sha256 does not match the DMG (run scripts/release-version-json.sh)")
for field in ("downloadURL", "releaseNotesURL"):
    if not str(feed.get(field, "")).startswith("https://"):
        problems.append(f"{field} is not https")
print("\n".join("  warning: " + p for p in problems) if problems else "  ok: matches the build and the DMG")
PY
else
    warn "no $feed"
fi
printf '\nDone: MergeCue %s (%s)\n' "$version" "$build"
