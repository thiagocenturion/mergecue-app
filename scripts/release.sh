#!/usr/bin/env bash
# Notarized release build of MergeCue for distribution outside the Mac App Store.
#
#   scripts/release.sh
#
# Requires (one-time, done by the owner):
#   - a "Developer ID Application: … (TTSKDZ455K)" certificate in the login keychain;
#   - notarization credentials stored with `xcrun notarytool store-credentials mergecue`
#     (override the profile name with NOTARY_PROFILE=<name>).
#
# The app's domain, support address, seller name and paid or free launch come from the same file as the website's
# (SITE_DETAILS, default config/site.local.conf); keys and OAuth client IDs from config/release.local.xcconfig when it
# exists. Without a site address the app has no update check and no help links. XCCONFIG=<file> replaces all of it.
#
# Steps: Release build signed with Developer ID + secure timestamp (scripts/build-app.sh; stripped binaries) -> keep
# the dSYMs privately as dist/MergeCue-<version>-dSYMs.zip (UUIDs checked against the shipped binaries; never
# uploaded) -> check the signature is distribution-ready (Developer ID authority, hardened runtime, timestamp, no
# get-task-allow, no entitlement on mergecue-mcp) for the app and the embedded mergecue-mcp -> zip -> notarytool
# submit --wait -> staple -> Gatekeeper assessment -> dist/MergeCue-<version>.zip (the stapled app) and
# dist/MergeCue-<version>.dmg.
set -euo pipefail
cd "$(dirname "$0")/.."

profile="${NOTARY_PROFILE:-mergecue}"
section() { printf '\n==> %s\n' "$*"; }
fail() { echo "error: $*" >&2; exit 1; }

security find-identity -v -p codesigning | grep -q 'Developer ID Application: .*(TTSKDZ455K)' \
    || fail 'no "Developer ID Application (TTSKDZ455K)" certificate in the keychain'

if [[ -z "${XCCONFIG:-}" ]]; then
    section "Settings from the owner's files"
    details="${SITE_DETAILS:-config/site.local.conf}"
    mkdir -p build
    XCCONFIG="build/release-settings.xcconfig"
    python3 -I scripts/release-fill-site.py --app-settings "$details" config/release.local.xcconfig > "$XCCONFIG"
    export XCCONFIG
    [[ -f "$details" ]] || echo "  warning: no $details: no update check, help links or support address in this build"
fi

SIGNING=developerid scripts/build-app.sh Release

app="dist/MergeCue.app"
helper="$app/Contents/MacOS/mergecue-mcp"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist")"

section "Checking the domain the app trusts (S2-H2)"
# The app follows links and updates from this domain, so nobody else may be able to register it after the release.
for key in MCWebsiteURL MCUpdateFeedURL; do
    address="$(/usr/libexec/PlistBuddy -c "Print :$key" "$app/Contents/Info.plist" 2>/dev/null || true)"
    [[ -n "$address" ]] || { echo "  $key: none"; continue; }
    host="${address#https://}"; host="${host%%/*}"
    domain="$host"
    while [[ -z "$(dig +short NS "$domain" 2>/dev/null || true)" ]]; do
        [[ "$domain" == *.*.* ]] || fail "$host isn't registered (or this Mac is offline). Register it, or leave site_url empty in config/site.local.conf"
        domain="${domain#*.}"
    done
    echo "  ok: $key $address ($domain is registered; check that it is yours)"
done

section "Keeping the dSYMs (private: symbolicating crash reports, never uploaded)"
# The shipped binaries are stripped (bundle audit F3); these dSYMs are the only way back to symbol names. dist/ is
# gitignored and scripts/release-deploy.sh uploads only the DMG and the app zip.
products="build/DerivedData/Build/Products/Release"
dsyms_out="dist/MergeCue-$version-dSYMs.zip"
uuids() { dwarfdump --uuid "$1" | awk '{print $2}' | sort | tr '\n' ' '; }
for pair in "MergeCue.app.dSYM:$app/Contents/MacOS/MergeCue" "mergecue-mcp.dSYM:$helper"; do
    dsym="$products/${pair%%:*}"
    binary="${pair#*:}"
    [[ -d "$dsym" ]] || fail "$dsym is missing (DEBUG_INFORMATION_FORMAT=dwarf-with-dsym)"
    [[ "$(uuids "$dsym")" == "$(uuids "$binary")" ]] || fail "$dsym does not match $binary (UUIDs differ)"
    echo "  ok: ${pair%%:*} matches $(basename "$binary") ($(uuids "$binary"))"
done
rm -f "$dsyms_out"
(cd "$products" && zip -qry - MergeCue.app.dSYM mergecue-mcp.dSYM) > "$dsyms_out"
echo "  $dsyms_out ($(du -h "$dsyms_out" | cut -f1)), keep it with the release notes, privately"

section "Checking distribution signatures"
for binary in "$app" "$helper"; do
    details="$(codesign -dvvv "$binary" 2>&1)"
    grep -q '^Authority=Developer ID Application: .*(TTSKDZ455K)' <<<"$details" || fail "$binary is not signed with Developer ID"
    grep -q '^Timestamp=' <<<"$details" || fail "$binary has no secure timestamp"
    grep -q 'flags=.*runtime' <<<"$details" || fail "$binary lacks the hardened runtime"
    if codesign -d --entitlements - --xml "$binary" 2>/dev/null | grep -q 'get-task-allow'; then
        fail "$binary carries com.apple.security.get-task-allow (debug entitlement)"
    fi
    echo "  ok: $binary"
done
# F4: the helper every agent spawns carries no entitlement (no profile-backed ones without a profile).
if codesign -d --entitlements - --xml "$helper" 2>/dev/null | grep -q '<key>'; then
    fail "$helper carries entitlements; it must have none"
fi

section "Submitting to Apple notarization (profile: $profile)"
submission="$(mktemp -d)/MergeCue-notarize.zip"
ditto -c -k --keepParent "$app" "$submission"
xcrun notarytool submit "$submission" --keychain-profile "$profile" --wait --output-format plist > "${submission%.zip}.plist" \
    || { cat "${submission%.zip}.plist" 2>/dev/null; fail "notarytool submit failed"; }
status="$(/usr/libexec/PlistBuddy -c 'Print :status' "${submission%.zip}.plist")"
submission_id="$(/usr/libexec/PlistBuddy -c 'Print :id' "${submission%.zip}.plist")"
echo "  submission $submission_id: $status"
if [[ "$status" != "Accepted" ]]; then
    xcrun notarytool log "$submission_id" --keychain-profile "$profile" || true
    fail "notarization was not accepted ($status)"
fi

section "Stapling the notarization ticket"
xcrun stapler staple "$app"
xcrun stapler validate "$app"

section "Gatekeeper assessment"
spctl --assess --type execute --verbose=4 "$app"

section "Packaging"
zip_out="dist/MergeCue-$version.zip"
dmg_out="dist/MergeCue-$version.dmg"
rm -f "$zip_out" "$dmg_out"
ditto -c -k --keepParent "$app" "$zip_out"
staging="$(mktemp -d)"
ditto "$app" "$staging/MergeCue.app"
ln -s /Applications "$staging/Applications"
hdiutil create -quiet -volname "MergeCue $version" -srcfolder "$staging" -ov -format UDZO "$dmg_out"
codesign --sign "Developer ID Application: Thiago R. Centurion (TTSKDZ455K)" --timestamp "$dmg_out"
xcrun notarytool submit "$dmg_out" --keychain-profile "$profile" --wait >/dev/null \
    && xcrun stapler staple "$dmg_out" >/dev/null \
    && echo "  dmg notarized and stapled" || echo "  warning: dmg notarization failed; the zip is still valid"
rm -rf "$staging" "$(dirname "$submission")"

section "Forgetting build copies in LaunchServices"
# Every build copy of the bundle (DerivedData, dist/, staging) registers com.thiagocenturion.MergeCue with
# LaunchServices. Stale or duplicate entries make Notification Center resolve the wrong (or a deleted) copy, so only
# the copy you install and run (/Applications or the repository root) should stay registered.
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
for copy in "$app" build/DerivedData/Build/Products/*/MergeCue.app; do
    [[ -e "$copy" ]] && "$lsregister" -u "$copy" >/dev/null 2>&1 || true
done
echo "  unregistered build copies (install with: ditto MergeCue.app /Applications/MergeCue.app)"

section "Verifying the release (scripts/release-verify.sh)"
scripts/release-verify.sh "$version"

section "Done: MergeCue $version ($build)"
ls -lh "$zip_out" "$dmg_out"
echo "  next (docs/launch/release/checklist.md): scripts/release-version-json.sh, then scripts/release-deploy.sh dmg $version"
