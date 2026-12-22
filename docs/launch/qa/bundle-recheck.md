# Release bundle re-check (QA lane, 2026-12-22, afternoon)

Follow-up to `bundle-audit.md`: does a real release bundle contain the F1 to F9 fixes, and did the screen guides
(D132, 13 MB of videos and stills) break anything? **Result: no blocker. One new low finding (R1).**

## Method

- `git archive` of `004517e` in a scratch folder, `SIGNING=developerid scripts/build-app.sh Release` (Xcode 27.3).
  **Not notarized, not stapled, nothing uploaded.** The shared `dist/` was not touched. Defaults apply: no
  `config/*.local.xcconfig`, so licensing is off.
- First run on macOS 27.2.1, Apple silicon: an ad-hoc signed copy with its own bundle identifier, started with `--demo`
  and scratch `HOME`, `CFFIXED_USER_HOME` and `MERGECUE_HOME`. The copy and its preferences were deleted afterwards.
- App changes were being made in the shared checkout meanwhile (notifications, `App/Info.plist`). They are **not** in
  this build.

## Earlier findings

| Finding | In the bundle | Evidence |
|---|---|---|
| F1 purpose strings | Fixed | Documents, Desktop, Downloads, removable and network volume strings present |
| F2 launch from the DMG | **Not checked here** | Needs someone looking at the screen; still in the fresh-install QA |
| F3 stripped, dSYMs | Fixed | 3,190 symbols in `MergeCue` (was 449,609), 1,439 in `mergecue-mcp` (was 156,197). dSYM UUIDs match both binaries, both architectures |
| F4 helper entitlements | Fixed | Empty entitlements dictionary; the app has only the calendars entitlement |
| F5 Developer ID checks | Fixed | `build-app.sh` checked team, hardened runtime and authority, and said so |
| F6 no Command Line Tools | **Not checked here** | This Mac has them |
| F7 http:// refused | **Not checked here** | Covered by unit tests; no ATS exceptions in the bundle |
| F8 force unwraps | **Not checked here** | A source finding, not visible in a bundle |
| F9 compiler warnings | Two new ones | See R1 |

`scripts/release-verify.sh 1.0.0` passes its bundle and signature sections, then stops at "app has no stapled ticket",
as expected without notarization. Its DMG, checksum and `version.json` sections did not run.

## Other checks

| Check | Result |
|---|---|
| Version, minimum macOS, architectures | 1.0.0 (100), 15.0, universal |
| Linked libraries | Only `/System/Library` and `/usr/lib` |
| Build paths or username in the binaries | None (only the sample path `/Users/preview/code/api`) |
| Third-party notices | Identical to `docs/legal/THIRD-PARTY-NOTICES.txt` |
| Guide media | All 19 clips the code names are there in light and dark: 38 videos, 38 stills. HEVC Main, 1080 x 1080, no audio track. No personal metadata found |
| Size | App 67 MB (guides 14 MB). A plain test DMG was 40.3 MB and the zip 36.6 MB, before stapling |
| Demo first run | Three samples over 18 s: 0 % CPU, about 142 MB of memory, nothing on stdout or stderr, no new crash report |
| Helper to app | The stripped `mergecue-mcp` completed the MCP handshake, listed 17 tools and answered `list_attention` from the running app |
| Quit | Exit 0 about 1 s after SIGTERM, socket removed |
| Isolation | No change to the real app's preferences or Application Support files (databases' journal files and logs not compared); neither that folder nor a keychain was open during the run |

## New finding

### R1 Low: two compiler warnings are back

`Sources/MergeCueUI/Backend/Presentation.swift:118`: `lastActivityAt` is not optional, so both `?? .distantPast` do
nothing. No effect on behaviour. Fix: `open.max { $0.lastActivityAt < $1.lastActivityAt }`. Queued for the App lane.

## Still to do by a person

1. The fresh-install checks on macOS 15 and 26 (`bundle-audit.md`, last section). Expect an installed size of about
   67 MB now, not 57 MB.
2. Play a guide video on macOS 15 and on an Intel Mac. Playback was not checked in this run.
3. Set `MC_SUPPORT_EMAIL` in the release xcconfig: it is empty in a default build.
4. Let `scripts/release.sh` repeat the signature checks on the final build, since app code changed after this commit.
