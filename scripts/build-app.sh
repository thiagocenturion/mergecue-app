#!/usr/bin/env bash
# Builds MergeCue.app with Xcode, copies it to dist/ and verifies the bundle.
#
# Usage: scripts/build-app.sh [Debug|Release]
#
# Environment:
#   SIGNING=development  (default) sign with the "Apple Development" identity of team TTSKDZ455K (login keychain)
#   SIGNING=adhoc        ad-hoc signature (CODE_SIGN_IDENTITY=-, no team): CI or machines without the certificate
#   SIGNING=developerid  "Developer ID Application" of team TTSKDZ455K with a secure timestamp, for notarized
#                        distribution (use scripts/release.sh, which also notarizes and staples)
#   PROVISIONING_PROFILE_FILE=<file>
#                        with SIGNING=developerid: the "Developer ID" profile of com.thiagocenturion.MergeCue with
#                        Communication Notifications (D133). It is embedded and the app signed with that entitlement,
#                        so notifications show the person's picture with the app icon as the badge. Default:
#                        release.local.provisionprofile (gitignored) when it exists. Without a profile the entitlement
#                        is left out (macOS refuses to start an app that claims it unbacked) and the picture is attached.
#   VERBOSE=1            full xcodebuild output instead of errors/warnings only
#   XCCONFIG=<file>      extra build settings (release keys and URLs, e.g. config/release.local.xcconfig, gitignored):
#                        MC_LICENSING_RC_PUBLIC_KEY, MC_LICENSING_CHECKOUT_URL, MC_WEBSITE_URL, MC_UPDATE_FEED_URL,
#                        MC_SUPPORT_EMAIL, MC_COPYRIGHT_HOLDER. Without it the project.yml defaults apply.
#
# Steps: scripts/generate-project.sh (xcodegen) -> xcodebuild (derived data in build/DerivedData) -> copy to
# dist/MergeCue.app -> verify the signatures of the app and the embedded Contents/MacOS/mergecue-mcp, run
# `mergecue-mcp --version` -> check Info.plist and the app icon.
#
# Release builds are stripped (bundle audit F3): `xcodebuild build` never runs the install-time strip on its own, so
# DEPLOYMENT_POSTPROCESSING=YES turns it on; Xcode writes MergeCue.app.dSYM and mergecue-mcp.dSYM first (they stay in
# build/DerivedData/Build/Products/Release; scripts/release.sh keeps them as dist/MergeCue-<version>-dSYMs.zip).
set -euo pipefail
cd "$(dirname "$0")/.."

configuration="${1:-Debug}"
case "$configuration" in
    Debug | Release) ;;
    *) echo "usage: $0 [Debug|Release]" >&2; exit 64 ;;
esac

signing="${SIGNING:-development}"
signing_args=()
case "$signing" in
    development) ;;
    adhoc) signing_args=(CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER=) ;;
    developerid)
        signing_args=(
            "CODE_SIGN_IDENTITY=Developer ID Application" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=TTSKDZ455K
            PROVISIONING_PROFILE_SPECIFIER= "OTHER_CODE_SIGN_FLAGS=--timestamp" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO
        )
        ;;
    *) echo "SIGNING must be 'development', 'adhoc' or 'developerid' (got '$signing')" >&2; exit 64 ;;
esac

# Debug: the Mac's own architecture. Release: Apple silicon only (D150), stripped, with dSYMs.
destination="platform=macOS,arch=$(uname -m)"
release_args=()
if [[ "$configuration" == "Release" ]]; then
    destination='generic/platform=macOS'
    release_args=(ARCHS=arm64 DEPLOYMENT_POSTPROCESSING=YES STRIP_INSTALLED_PRODUCT=YES DEBUG_INFORMATION_FORMAT=dwarf-with-dsym)
fi

quiet_args=(-quiet)
[[ "${VERBOSE:-0}" == "1" ]] && quiet_args=()

xcconfig_args=()
if [[ -n "${XCCONFIG:-}" ]]; then
    [[ -f "$XCCONFIG" ]] || { echo "error: XCCONFIG=$XCCONFIG does not exist" >&2; exit 66; }
    xcconfig_args=(-xcconfig "$XCCONFIG")
fi

section() { printf '\n==> %s\n' "$*"; }
fail() { echo "error: $*" >&2; exit 1; }

section "Generating MergeCue.xcodeproj from project.yml"
scripts/generate-project.sh

section "Building MergeCue ($configuration, signing: $signing)"
# A build where only resources changed copies them into the old app without signing it again, so it starts fresh.
built_app="build/DerivedData/Build/Products/$configuration/MergeCue.app"
rm -rf "$built_app"
xcodebuild \
    -project MergeCue.xcodeproj \
    -scheme MergeCue \
    -configuration "$configuration" \
    -destination "$destination" \
    -derivedDataPath build/DerivedData \
    ${quiet_args[@]+"${quiet_args[@]}"} \
    ${xcconfig_args[@]+"${xcconfig_args[@]}"} \
    ${signing_args[@]+"${signing_args[@]}"} \
    ${release_args[@]+"${release_args[@]}"} \
    build

[[ -d "$built_app" ]] || fail "build finished but $built_app is missing"

section "Copying to dist/MergeCue.app"
mkdir -p dist
rm -rf dist/MergeCue.app
ditto "$built_app" dist/MergeCue.app
app="dist/MergeCue.app"
helper="$app/Contents/MacOS/mergecue-mcp"

profile_file="${PROVISIONING_PROFILE_FILE:-}"
[[ -z "$profile_file" && -f release.local.provisionprofile ]] && profile_file=release.local.provisionprofile
communication=com.apple.developer.usernotifications.communication
if [[ "$signing" == "developerid" && -n "$profile_file" ]]; then
    section "Embedding the provisioning profile (Communication Notifications)"
    [[ -f "$profile_file" ]] || fail "PROVISIONING_PROFILE_FILE=$profile_file does not exist"
    work="$(mktemp -d)"
    security cms -D -i "$profile_file" -o "$work/profile.plist" 2>/dev/null || fail "$profile_file is not a provisioning profile"
    profile_value() { /usr/libexec/PlistBuddy -c "Print :$1" "$work/profile.plist" 2>/dev/null || true; }
    [[ "$(profile_value ProvisionsAllDevices)" == "true" ]] || fail "the profile is not a Developer ID profile"
    [[ "$(profile_value Entitlements:com.apple.application-identifier)" == "TTSKDZ455K.com.thiagocenturion.MergeCue" ]] ||
        fail "the profile is for another app"
    [[ "$(profile_value "Entitlements:$communication")" == "true" ]] || fail "the profile lacks Communication Notifications"
    cp App/MergeCue.entitlements "$work/app.entitlements"
    /usr/libexec/PlistBuddy \
        -c "Add :$communication bool true" \
        -c "Add :com.apple.application-identifier string TTSKDZ455K.com.thiagocenturion.MergeCue" \
        -c "Add :com.apple.developer.team-identifier string TTSKDZ455K" "$work/app.entitlements"
    cp "$profile_file" "$app/Contents/embedded.provisionprofile"
    # Only the app is signed again; the helper keeps its own signature without entitlements.
    codesign --force --timestamp --options runtime --entitlements "$work/app.entitlements" \
        --sign "Developer ID Application: Thiago R. Centurion (TTSKDZ455K)" "$app"
    rm -rf "$work"
    echo "  expires $(security cms -D -i "$app/Contents/embedded.provisionprofile" 2>/dev/null | plutil -extract ExpirationDate raw - 2>/dev/null)"
elif [[ "$signing" == "developerid" ]]; then
    echo "  No provisioning profile: notifications attach the person's picture instead of using it as the icon (D133)"
fi

section "Verifying code signatures"
codesign --verify --deep --strict --verbose=2 "$app"
[[ -x "$helper" ]] || fail "$helper is missing or not executable"
app_signature="$(codesign -dv --verbose=2 "$app" 2>&1)"
helper_signature="$(codesign -dv --verbose=2 "$helper" 2>&1)"
signature_field() { sed -n "s/^$2=//p" <<<"$1" | head -n 1; }
print_signature() {
    echo "  $1"
    grep -E '^(Identifier|Format|CodeDirectory|Authority|Signature|TeamIdentifier)[ =]' <<<"$2" | sed 's/^/    /'
}
print_signature "$app" "$app_signature"
print_signature "$helper" "$helper_signature"

app_id="$(signature_field "$app_signature" Identifier)"
helper_id="$(signature_field "$helper_signature" Identifier)"
app_team="$(signature_field "$app_signature" TeamIdentifier)"
helper_team="$(signature_field "$helper_signature" TeamIdentifier)"
[[ "$app_id" == "com.thiagocenturion.MergeCue" ]] || fail "unexpected app identifier '$app_id'"
[[ "$helper_id" == "com.thiagocenturion.MergeCue.mcp" ]] || fail "unexpected helper identifier '$helper_id'"
[[ "$app_team" == "$helper_team" ]] || fail "team mismatch: app '$app_team', helper '$helper_team'"
runtime_flag='flags=0x[0-9a-f]*\([^)]*runtime'
case "$signing" in
    development | developerid)
        [[ "$app_team" == "TTSKDZ455K" ]] || fail "expected team TTSKDZ455K, got '$app_team'"
        [[ "$app_signature" =~ $runtime_flag ]] || fail "Hardened Runtime is not enabled on the app"
        [[ "$helper_signature" =~ $runtime_flag ]] || fail "Hardened Runtime is not enabled on mergecue-mcp"
        echo "  Hardened Runtime: on (app and helper)"
        if [[ "$signing" == "developerid" ]]; then
            grep -q '^Authority=Developer ID Application: .*(TTSKDZ455K)' <<<"$(codesign -dvv "$app" 2>&1)" ||
                fail "the app is not signed with Developer ID Application (TTSKDZ455K)"
            echo "  Developer ID Application (TTSKDZ455K)"
        fi
        ;;
    *)
        # Xcode leaves Hardened Runtime off the app bundle when it signs to run locally (ad-hoc).
        echo "  Ad-hoc signature: Hardened Runtime is not checked"
        ;;
esac
# F4: the distributed helper carries no entitlement at all (App/mergecue-mcp.entitlements is empty). Development
# and ad-hoc builds may get Xcode's injected get-task-allow for debugging, so only Developer ID builds are checked.
if [[ "$signing" == "developerid" ]]; then
    helper_entitlements="$(codesign -d --entitlements - --xml "$helper" 2>/dev/null || true)"
    if grep -q '<key>' <<<"$helper_entitlements"; then
        fail "mergecue-mcp is signed with entitlements; it must have none: $(grep -o '<key>[^<]*</key>' <<<"$helper_entitlements" | tr '\n' ' ')"
    fi
    echo "  mergecue-mcp: no entitlements"
fi

if [[ "$configuration" == "Release" ]]; then
    section "Checking that release binaries are stripped"
    for binary in "$app/Contents/MacOS/MergeCue" "$helper"; do
        symbols="$(nm -a "$binary" 2>/dev/null | wc -l | tr -d ' ')"
        printf '    %-14s %6s symbols, %s\n' "$(basename "$binary")" "$symbols" "$(du -h "$binary" | cut -f1)"
        (( symbols <= ${MAX_RELEASE_SYMBOLS:-20000} )) || fail "$binary is not stripped ($symbols symbols)"
    done
    echo "    app bundle: $(du -sh "$app" | cut -f1 | tr -d ' ')"
fi

section "Running the embedded helper"
echo "  \$ mergecue-mcp --version"
"$helper" --version | sed 's/^/    /'

section "Checking Info.plist and the app icon"
info="$app/Contents/Info.plist"
for key in CFBundleIdentifier CFBundleDisplayName CFBundleShortVersionString CFBundleVersion LSUIElement \
    LSMinimumSystemVersion LSApplicationCategoryType CFBundleIconName MCWebsiteURL MCUpdateFeedURL MCSupportEmail \
    NSHumanReadableCopyright; do
    printf '    %-28s %s\n' "$key" "$(/usr/libexec/PlistBuddy -c "Print :$key" "$info" 2>/dev/null || echo '<missing>')"
done
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$info")" == "com.thiagocenturion.MergeCue" ]] ||
    fail "unexpected CFBundleIdentifier"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :LSUIElement' "$info")" == "true" ]] || fail "LSUIElement is not set"
# Release keys and URLs must be expanded build settings, never a leftover "$(...)".
for key in MCLicensingRCPublicKey MCLicensingCheckoutURL MCWebsiteURL MCUpdateFeedURL MCSupportEmail NSHumanReadableCopyright; do
    value="$(/usr/libexec/PlistBuddy -c "Print :$key" "$info" 2>/dev/null || true)"
    [[ "$value" != *'$('* ]] || fail "$key was not expanded: $value"
done
licensing_key="$(/usr/libexec/PlistBuddy -c 'Print :MCLicensingRCPublicKey' "$info" 2>/dev/null || true)"
echo "    Licensing: $([[ -n "$licensing_key" ]] && echo "configured" || echo "off (no RevenueCat key in this build)")"
asset_info="$(xcrun assetutil --info "$app/Contents/Resources/Assets.car")"
grep -q '"Name" : "AppIcon"' <<<"$asset_info" || fail "Assets.car has no AppIcon"
[[ -f "$app/Contents/Resources/AppIcon.icns" ]] || fail "AppIcon.icns is missing"
echo "    AppIcon present in Assets.car and AppIcon.icns"

section "Done: $app ($configuration, $signing)"
