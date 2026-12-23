#!/usr/bin/env bash
# Fresh-install checks of the notarized MergeCue.app on a Mac that never had MergeCue (QA lane).
# Runs only on GitHub's hosted Macs (.github/workflows/fresh-install.yml): it installs into /Applications, answers
# Gatekeeper's prompt and quits MergeCue, so it refuses to run on anyone's own Mac. No account is connected: the app
# runs empty (live mode) and with its own sample data (demo mode).
#
#   scripts/fresh-install-check.sh MergeCue.app OUT_DIR
#
# Every check runs even after a failure. OUT_DIR gets results.txt, app.log and the screenshots. Exit 1 if any failed.
set -uo pipefail
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]] ||
    { echo "Only for GitHub's hosted Macs: it changes /Applications." >&2; exit 2; }

source_app="$1"; out="$2"; mkdir -p "$out"
installed="/Applications/MergeCue.app"
helper="$installed/Contents/MacOS/mergecue-mcp"
data="$HOME/Library/Application Support/MergeCue"
reports="$HOME/Library/Logs/DiagnosticReports"
failures=0
say() { echo "$*" | tee -a "$out/results.txt"; }
ok() { say "  ok: $*"; }
bad() { say "  FAIL: $*"; failures=$((failures + 1)); }
note() { say "  note: $*"; }
check() { local what="$1"; shift; if "$@" >"$out/last.txt" 2>&1; then ok "$what"; else bad "$what: $(tail -3 "$out/last.txt" | tr '\n' ' ')"; fi; }
shot() { screencapture -x "$out/$1.png" 2>/dev/null || note "no screenshot $1"; }
running() { pgrep -f "$1/Contents/MacOS/MergeCue" >/dev/null; }
wait_for() { local tries="$1"; shift; for _ in $(seq "$tries"); do "$@" && return 0; sleep 1; done; return 1; }
quarantine() { xattr -r -w com.apple.quarantine "0083;$(printf %x "$(date +%s)");Safari;$(uuidgen)" "$1"; }
ui() { osascript -e "$1" 2>&1; }
crashes() { find "$reports" /Library/Logs/DiagnosticReports \( -name 'MergeCue*' -o -name 'mergecue-mcp*' \) 2>/dev/null; }

# Opens a quarantined app the way a double click does and answers "downloaded from the internet" with Open.
open_first_time() {
    local app="$1" name="$2"; shift 2
    open "$app" --args "$@" >"$out/open-$name.txt" 2>&1 &
    sleep 8; shot "$name-prompt"
    if ! running "$app"; then
        ui 'tell application "System Events" to tell process "CoreServicesUIAgent" to get {name, value of static texts, name of buttons} of windows' >"$out/$name-prompt.txt"
        say "  prompt: $(tr '\n' ' ' <"$out/$name-prompt.txt")"
        ui 'tell application "System Events" to tell process "CoreServicesUIAgent" to click button "Open" of window 1' >"$out/$name-click.txt"
    fi
    if wait_for 25 running "$app"; then ok "$name: opens after the standard prompt"; return 0; fi
    shot "$name-not-open"
    bad "$name: did not open ($(tr '\n' ' ' <"$out/$name-click.txt"))"
    return 1
}
quit_app() { ui 'tell application "MergeCue" to quit' >/dev/null; wait_for 15 bash -c '! pgrep -x MergeCue >/dev/null' || { note "had to stop MergeCue"; pkill -x MergeCue; sleep 2; }; }

say "== $(sw_vers -productName) $(sw_vers -productVersion) ($(sw_vers -buildVersion)), $(uname -m), $(sysctl -n machdep.cpu.brand_string)"
[[ ! -e "$installed" && ! -e "$data" ]] && ok "no MergeCue on this Mac before" || bad "this Mac already had MergeCue"

say "== Gatekeeper"
staging="$(mktemp -d)"; ditto "$source_app" "$staging/MergeCue.app"; ln -s /Applications "$staging/Applications"
check "disk image made" hdiutil create -quiet -volname MergeCue -srcfolder "$staging" -format UDZO "$out/test.dmg"
quarantine "$out/test.dmg"
check "disk image mounts" hdiutil attach -quiet -nobrowse -readonly -mountpoint /Volumes/MergeCue "$out/test.dmg"
check "signature valid" codesign --verify --deep --strict /Volumes/MergeCue/MergeCue.app
check "notarization ticket stapled" xcrun stapler validate -q /Volumes/MergeCue/MergeCue.app
check "Gatekeeper accepts it" spctl --assess --type execute --verbose=4 /Volumes/MergeCue/MergeCue.app

say "== Opened from the disk image"
if open_first_time /Volumes/MergeCue/MergeCue.app dmg --show-window; then sleep 10; shot dmg-window; quit_app; fi

say "== Installed in Applications"
ditto /Volumes/MergeCue/MergeCue.app "$installed"; quarantine "$installed"
hdiutil detach -quiet /Volumes/MergeCue -force || note "the disk image stayed mounted"
rm -rf "$data"; defaults delete com.thiagocenturion.MergeCue >/dev/null 2>&1
if open_first_time "$installed" installed --show-window; then
    sleep 12; shot first-launch
    [[ -d "$data" ]] && ok "made its data folder" || bad "no data folder"
    wait_for 10 bash -c "find '$data' -name '*.sock' | grep -q ." && ok "agent connection is listening" || note "no socket in the data folder"
    ui 'tell application "System Events" to tell process "MergeCue" to get {name, size} of windows' >"$out/windows.txt"
    note "windows: $(tr '\n' ' ' <"$out/windows.txt")"
fi

say "== Agent helper"
check "helper starts while quarantined ($("$helper" --version 2>&1 | head -1))" "$helper" --version
if npm install --silent -g @anthropic-ai/claude-code >"$out/npm.txt" 2>&1; then
    claude mcp add --scope user mergecue -- "$helper" >"$out/claude-add.txt" 2>&1
    claude mcp list >"$out/claude-list.txt" 2>&1
    if grep -i mergecue "$out/claude-list.txt" | grep -qi connected; then ok "Claude Code $(claude --version 2>/dev/null) connects to it"
    else bad "Claude Code does not connect: $(tr '\n' ' ' <"$out/claude-list.txt")"; fi
else note "Claude Code could not be installed here"; fi
quit_app

say "== Opened again"
open "$installed" --args --show-window; wait_for 20 running "$installed" && ok "second launch, no prompt" || bad "second launch"
sleep 8; shot second-launch; quit_app

say "== Sample data"
open "$installed" --args --demo --show-window; wait_for 20 running "$installed" && ok "demo mode starts" || bad "demo mode"
sleep 15; shot demo-1; sleep 3; shot demo-2
ps -o %cpu=,rss= -p "$(pgrep -x MergeCue | head -1)" | awk '{printf "  note: %s%% CPU, %d MB\n", $1, $2/1024}' | tee -a "$out/results.txt"
running "$installed" && ok "still running" || bad "stopped by itself"
quit_app

say "== Crashes and log"
sleep 3; found="$(crashes)"
[[ -z "$found" ]] && ok "no crash reports" || { bad "crash reports: $found"; tr '\n' '\0' <<<"$found" | xargs -0 -I{} cp {} "$out/"; }
log show --last 15m --style compact --predicate 'subsystem == "com.thiagocenturion.MergeCue"' >"$out/app.log" 2>/dev/null
grep -E ' (E|F) ' "$out/app.log" | head -10 | tee -a "$out/results.txt"
rm -f "$out/test.dmg" "$out/last.txt"
say "== $failures failed"
[[ $failures -eq 0 ]]
