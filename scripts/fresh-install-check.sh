#!/usr/bin/env bash
# Fresh-install checks of the notarized MergeCue DMG on a Mac that never had MergeCue (QA lane).
# Runs only on GitHub's hosted Macs (.github/workflows/fresh-install.yml): it installs into /Applications, answers
# Gatekeeper's prompt and quits MergeCue, so it refuses to run on anyone's own Mac. No account is connected: the app
# runs empty (live mode) and with its own sample data (demo mode).
#
#   scripts/fresh-install-check.sh MergeCue.dmg OUT_DIR
#
# Every check runs even after a failure. OUT_DIR gets results.txt, app.log and the screenshots. Exit 1 if any failed.
set -uo pipefail
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted ]] ||
    { echo "Only for GitHub's hosted Macs: it changes /Applications." >&2; exit 2; }

source_dmg="$1"; out="$2"; mkdir -p "$out"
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
# By name: macOS runs a downloaded app from a random folder (app translocation), not from where it was opened.
running() { pgrep -x MergeCue >/dev/null; }
gone() { ! running; }
wait_for() { local tries="$1"; shift; for _ in $(seq "$tries"); do "$@" && return 0; sleep 1; done; return 1; }
quarantine() { xattr -r -w com.apple.quarantine "0083;$(printf %x "$(date +%s)");Safari;$(uuidgen)" "$1"; }
ui() { osascript -e "$1" 2>&1; }
crashes() { find "$reports" /Library/Logs/DiagnosticReports \( -name 'MergeCue*' -o -name 'mergecue-mcp*' \) 2>/dev/null; }

# macOS starts the app's process before it asks "downloaded from the internet", so a running process isn't an open app:
# it counts as open once the question was asked, answered with Open and gone.
asking() { [[ "$(ui 'tell application "System Events" to tell process "CoreServicesUIAgent" to count windows')" =~ ^[1-9] ]]; }
not_asking() { ! asking; }
opened() { not_asking && running; }
open_first_time() {
    local app="$1" name="$2"; shift 2
    open "$app" --args "$@" >"$out/open-$name.txt" 2>&1 &
    if ! wait_for 40 asking; then shot "$name-no-prompt"; bad "$name: macOS never asked about the download"; return 1; fi
    sleep 2; shot "$name-prompt"
    ui 'tell application "System Events" to tell process "CoreServicesUIAgent" to get {name, value of static texts, name of buttons} of windows' >"$out/$name-prompt.txt"
    say "  prompt: $(tr '\n' ' ' <"$out/$name-prompt.txt")"
    ui 'tell application "System Events" to tell process "CoreServicesUIAgent" to click button "Open" of window 1' >"$out/$name-click.txt"
    if wait_for 40 opened; then ok "$name: opens after the standard prompt"; return 0; fi
    shot "$name-not-open"
    bad "$name: did not open ($(tr '\n' ' ' <"$out/$name-click.txt"))"
    return 1
}
quit_app() { ui 'tell application "MergeCue" to quit' >/dev/null; wait_for 15 gone || { note "had to stop MergeCue"; pkill -x MergeCue; wait_for 10 gone; }; }

say "== $(sw_vers -productName) $(sw_vers -productVersion) ($(sw_vers -buildVersion)), $(uname -m), $(sysctl -n machdep.cpu.brand_string)"
[[ ! -e "$installed" && ! -e "$data" ]] && ok "no MergeCue on this Mac before" || bad "this Mac already had MergeCue"

say "== Can this Mac draw SwiftUI at all?"
# A plain window with a blur and a shadow, none of MergeCue's code. GitHub's Macs are virtual: where this one stops too,
# the virtual graphics card is the cause and MergeCue's windows can't be checked.
cat >"$out/Plain.swift" <<'SWIFT'
import SwiftUI
@main struct Plain: App {
    var body: some Scene { WindowGroup { Canvas { c, s in c.addFilter(.blur(radius: 8)); c.fill(Path(ellipseIn: CGRect(origin: .zero, size: s)), with: .color(.blue)) }
        .overlay { Text("Plain").padding(30).background(.white, in: Capsule()).shadow(radius: 12) }.drawingGroup().frame(width: 400, height: 300) } }
}
SWIFT
mkdir -p "$out/Plain.app/Contents/MacOS"
if swiftc -parse-as-library "$out/Plain.swift" -o "$out/Plain.app/Contents/MacOS/Plain" 2>"$out/plain-build.txt"; then
    open "$out/Plain.app"; sleep 10; shot plain
    if pgrep -x Plain >/dev/null; then ok "a plain SwiftUI window works here"; pkill -x Plain
    else note "a plain SwiftUI window stops here too: this Mac can't show MergeCue's windows"; fi
else note "the plain app could not be built here"; fi
rm -rf "$out/Plain.app"

say "== Gatekeeper"
cp "$source_dmg" "$out/test.dmg"
quarantine "$out/test.dmg"
check "disk image mounts" hdiutil attach -quiet -nobrowse -readonly -mountpoint /Volumes/MergeCue "$out/test.dmg"
check "signature valid" codesign --verify --deep --strict /Volumes/MergeCue/MergeCue.app
check "notarization ticket stapled" xcrun stapler validate -q /Volumes/MergeCue/MergeCue.app
check "Gatekeeper accepts it" spctl --assess --type execute --verbose=4 /Volumes/MergeCue/MergeCue.app

say "== Opened from the disk image"
if open_first_time /Volumes/MergeCue/MergeCue.app dmg --show-window; then sleep 10; shot dmg-window; running && ok "still running" || bad "stopped by itself"; fi
quit_app

say "== Installed in Applications"
# Copied by the Finder, as dragging it there does; the app keeps the disk image's quarantine.
ui 'tell application "Finder" to duplicate (POSIX file "/Volumes/MergeCue/MergeCue.app" as alias) to (path to applications folder)' >"$out/finder-copy.txt"
if [[ -d "$installed" ]]; then ok "the Finder copied it"; else note "copied without the Finder: $(cat "$out/finder-copy.txt")"; ditto /Volumes/MergeCue/MergeCue.app "$installed"; fi
xattr -p com.apple.quarantine "$installed" >/dev/null 2>&1 || quarantine "$installed"
hdiutil detach -quiet /Volumes/MergeCue -force || note "the disk image stayed mounted"
rm -rf "$data"; defaults delete com.thiagocenturion.MergeCue >/dev/null 2>&1
if open_first_time "$installed" installed --show-window; then
    sleep 12; shot first-launch
    [[ -d "$data" ]] && ok "made its data folder" || bad "no data folder"
    wait_for 10 bash -c "find '$data' -name '*.sock' | grep -q ." && ok "agent connection is listening" || note "no socket in the data folder"
    ui 'tell application "System Events" to tell process "MergeCue" to get {name, size} of windows' >"$out/windows.txt"
    note "windows: $(tr '\n' ' ' <"$out/windows.txt")"
    note "runs from $(ps -o comm= -p "$(pgrep -x MergeCue | head -1)")"
fi

say "== Agent helper"
check "helper starts while quarantined ($("$helper" --version 2>&1 | head -1))" "$helper" --version
# The same first messages an agent sends (Claude Code itself asks for a trusted folder first, so it can't check here).
{ echo '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"fresh-install-check","version":"1"}}}'
  echo '{"jsonrpc":"2.0","method":"notifications/initialized"}'
  echo '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
  sleep 4; echo '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"list_attention","arguments":{}}}'; sleep 6; } |
    "$helper" >"$out/mcp.txt" 2>"$out/mcp-log.txt"
grep '"id":1' "$out/mcp.txt" | grep -q serverInfo && ok "answers an agent's first message" || bad "no answer to initialize"
grep '"id":2' "$out/mcp.txt" | grep -q list_attention && ok "lists its tools" || bad "no tool list"
if grep '"id":3' "$out/mcp.txt" | grep -q app_unavailable; then bad "the helper doesn't reach the app"
elif grep -q '"id":3' "$out/mcp.txt"; then ok "reaches the open app"; else bad "no answer to a tool call"; fi
quit_app

say "== Opened again"
open "$installed" --args --show-window; wait_for 20 running && ok "second launch, no prompt" || bad "second launch"
sleep 8; shot second-launch; quit_app

say "== Sample data"
open "$installed" --args --demo --show-window; wait_for 20 running && ok "demo mode starts" || bad "demo mode"
sleep 15; shot demo-1; sleep 3; shot demo-2
ps -o %cpu=,rss= -p "$(pgrep -x MergeCue | head -1)" | awk '{printf "  note: %s%% CPU, %d MB\n", $1, $2/1024}' | tee -a "$out/results.txt"
running && ok "still running" || bad "stopped by itself"
quit_app

# The setting is written while the app is closed, as Settings › Agents stores it; the choice itself isn't clicked here.
demo_db="$data/demo/mergecue.sqlite"
integration() { sqlite3 "$demo_db" "INSERT INTO settings (key, value) VALUES ('engine.agent_integration', '\"$1\"') ON CONFLICT(key) DO UPDATE SET value = excluded.value"; }
# One agent call, as soon as the app answers (or after 20 s): prints the answer.
ask_app() {
    local answer=""
    for _ in $(seq 8); do
        answer="$({ echo '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"fresh-install-check","version":"1"}}}'
            echo '{"jsonrpc":"2.0","method":"notifications/initialized"}'; sleep 0.5
            echo '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"list_attention","arguments":{}}}'; sleep 2; } |
            "$helper" 2>/dev/null | grep '"id":3')"
        [[ -n "$answer" && "$answer" != *app_unavailable* ]] && break
    done
    echo "$answer"
}
for mode in prompts_only off mcp; do
    say "== Sample data with the agent setting \"$mode\""
    check "setting saved" integration "$mode"
    open "$installed" --args --demo --show-window; wait_for 20 running || bad "did not start"
    ask_app >"$out/mcp-$mode.txt"
    if [[ "$mode" == mcp ]]; then
        # Back to the default: agents are served again.
        grep -q '"isError":false' "$out/mcp-$mode.txt" && ok "serves agents again" || bad "still refuses agents: $(cut -c1-300 "$out/mcp-$mode.txt")"
    else
        grep -q "agent_integration_disabled" "$out/mcp-$mode.txt" && ok "refuses agents" || bad "did not refuse an agent: $(cut -c1-300 "$out/mcp-$mode.txt")"
    fi
    sleep 4; shot "agents-$mode"
    running && ok "still running" || bad "stopped by itself"
    quit_app
done

say "== Crashes and log"
sleep 3; found="$(crashes)"
[[ -z "$found" ]] && ok "no crash reports" || { bad "crash reports: $found"; tr '\n' '\0' <<<"$found" | xargs -0 -I{} cp {} "$out/"; }
log show --last 15m --style compact --predicate 'subsystem == "com.thiagocenturion.MergeCue"' >"$out/app.log" 2>/dev/null
grep -E ' (E|F) ' "$out/app.log" | head -10 | tee -a "$out/results.txt"
rm -f "$out/test.dmg" "$out/last.txt"
say "== $failures failed"
[[ $failures -eq 0 ]]
