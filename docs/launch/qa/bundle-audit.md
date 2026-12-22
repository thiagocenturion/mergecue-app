# Pre-launch audit of the app bundle (QA lane, 2026-12-22)

Read-only audit of the MergeCue 1.0.0 (100) release bundle before the public launch on 2026-12-27. Nothing in
Sources/, App/, scripts/ or website/ was changed; fixes are queued in `docs/launch/BACKLOG.md`.

## How the bundle was built and checked

- Source: `git archive` of `2268cec` exported into a scratch directory (no local WIP, no `config/*.local.xcconfig`,
  so the project.yml defaults apply: licensing off, site and feed `https://mergecue.app`, support e-mail empty).
- Build: `SIGNING=developerid scripts/build-app.sh Release` (the exact build step `scripts/release.sh` runs), with
  Xcode 27.3 (`DTXcode 2730`, SDK macosx27.3). Developer ID (TTSKDZ455K) signature with a secure timestamp. **Not
  notarized, not stapled, nothing uploaded.** Build: exit 0, 7 distinct compiler warnings (listed under F9).
- Inspected with `codesign -dvvv`, `codesign -d --entitlements`, `spctl`, `plutil`, `lipo`, `otool`, `nm`,
  `strings`, `xcrun assetutil`, and `xcodebuild -showBuildSettings -configuration Release`.
- First run: a copy of the bundle with its bundle identifier changed to `com.thiagocenturion.MergeCue.qaaudit`
  (ad-hoc re-signed with the same entitlements and hardened runtime), launched with `--demo`,
  `MERGECUE_HOME=<scratch>/mchome`, `HOME` and `CFFIXED_USER_HOME` set to a scratch folder. Why the separate
  identifier: `UserDefaults.standard` ignores `CFFIXED_USER_HOME` (cfprefsd wrote the preferences to the real
  `~/Library/Preferences/<bundle id>.plist`), so running under the real identifier would have written into the
  owner's `com.thiagocenturion.MergeCue` preferences. The owner's installed app (running at the time) was not touched,
  quit or replaced. Afterwards the scratch preferences domain was deleted and the scratch copies were unregistered from
  LaunchServices.

## Checklist

| # | Check | Result | Evidence |
|---|---|---|---|
| 1 | Version | PASS | `CFBundleShortVersionString` 1.0.0, `CFBundleVersion` 100; helper's embedded plist 1.0.0 (100); `mergecue-mcp --version` prints 1.0.0 |
| 2 | `LSUIElement` | PASS | `true` (menu bar app, no Dock icon) |
| 3 | `LSMinimumSystemVersion` | PASS | 15.0; `LC_BUILD_VERSION minos 15.0` on both binaries |
| 4 | `NSHumanReadableCopyright` | OWNER | "© 2026 Thiago R. Centurion. All rights reserved." (the `MC_COPYRIGHT_HOLDER` default). Must equal the legal name on the Paddle account (docs/legal/README.md, `[COMPANY LEGAL NAME]`). Correct as is only if the owner sells as an individual |
| 5 | Calendar access | PASS | EventKit `requestFullAccessToEvents` (Settings › Auto-sync, "Pause on holidays") has `NSCalendarsFullAccessUsageDescription` and the hardened-runtime entitlement `com.apple.security.personal-information.calendars`. Only asked on a click, never at launch |
| 6 | Notifications | PASS | `UNUserNotificationCenter`; no usage string needed. Permission asked only from the `requestNotificationPermission` command |
| 7 | Apple Events / Automation | PASS (n/a) | No `NSAppleScript`, `osascript`, `NSAppleEventDescriptor` or `AXIsProcessTrusted` anywhere. Terminal is opened with `/usr/bin/open -a Terminal <script>.command` (LaunchServices, no Apple Events); desktop agents through `claude://` / `codex://` URLs. `NSAppleEventsUsageDescription` not needed |
| 8 | Files and Folders (Documents, Desktop, Downloads, volumes) | **FAIL** (F1) | The checkout search walks `~/Documents` and `~/Documents/GitHub` (`RuntimeOptions.defaultMappingSearchRoots`), and git runs in mapped checkouts that can live in Documents, Desktop, Downloads or external volumes. No `NSDocumentsFolderUsageDescription`, `NSDesktopFolderUsageDescription`, `NSDownloadsFolderUsageDescription`, `NSRemovableVolumesUsageDescription`, `NSNetworkVolumesUsageDescription` |
| 9 | Keychain | PASS | `SecItem*` on the file-based keychain (the data protection keychain answers `errSecMissingEntitlement` without an access group and the store falls back, by design). No usage string needed |
| 10 | Hardened runtime | PASS | `flags=0x10000(runtime)` on the app and `mergecue-mcp`; no `com.apple.security.cs.*` exceptions, so library validation stays on |
| 11 | Entitlements, app | PASS | Only `com.apple.security.personal-information.calendars`. No `get-task-allow`, no sandbox (D6), no temporary exceptions |
| 12 | Entitlements, helper | CHECK (F4) | `mergecue-mcp` carries `com.apple.application-identifier = TTSKDZ455K.com.thiagocenturion.MergeCue.mcp`, added by Xcode (`mergecue-mcp.xcent`) with no provisioning profile. It runs here (`--version` OK), but it is a profile-backed entitlement and is not needed |
| 13 | Helper signed with the same team | PASS | Both `Authority=Developer ID Application: Thiago R. Centurion (TTSKDZ455K)`, `TeamIdentifier=TTSKDZ455K`, timestamps present; identifiers `com.thiagocenturion.MergeCue` / `.mcp`; designated requirements pin identifier and team |
| 14 | Deep verification and Gatekeeper | PASS (pre-notarization) | `codesign --verify --deep --strict`: valid, satisfies DR. `spctl --assess --type execute`: accepted, source=Developer ID (notarization is still the release script's job) |
| 15 | Architectures | PASS | `MergeCue` and `mergecue-mcp`: x86_64 arm64 |
| 16 | Linked libraries / frameworks | PASS | Only `/System/Library` and `/usr/lib`. No Sparkle, no embedded frameworks, `Contents/Frameworks` absent. Statically linked package code: MCP, EventSource, Logging, SystemPackage/CSystem (all in the notices); swift-nio, swift-atomics and swift-collections are resolved but not linked (no symbols) |
| 17 | Stray files | PASS | Bundle holds only `Info.plist`, `PkgInfo`, two executables, `AppIcon.icns`, `Assets.car`, and the `MergeCue_MergeCueUI` / `MergeCue_MergeCueFixtures` resource bundles. No dSYM, `.swiftmodule`, `.o`, test bundle or build log inside |
| 18 | Build paths / owner's username in binaries | PASS | `strings` of both binaries: no build-machine paths (the scratch source path does not appear at all; `#filePath` is used only under `#if DEBUG`). `/Users/…` hits are synthetic preview data only (`/Users/preview/code/api`). `com.thiagocenturion` appears only as the bundle identifiers and the GitHub releases path |
| 19 | Symbols stripped | **FAIL** (F3) | Not stripped: 449,609 symbols in `MergeCue`, 156,197 in `mergecue-mcp`. `xcodebuild build` leaves `DEPLOYMENT_POSTPROCESSING = NO`, so `STRIP_INSTALLED_PRODUCT = YES` never runs |
| 20 | Bundle size | INFO (F3) | 117 MB on disk (`MergeCue` 97.5 MB, `mergecue-mcp` 22.1 MB). `strip -S -x` copies: 45.7 MB and 11.4 MB, so about 60 MB less |
| 21 | Resources | PASS | `ThirdPartyNotices.txt` (39,384 B, identical to `docs/legal/THIRD-PARTY-NOTICES.txt`; covers swift-sdk, swift-system, swift-log, EventSource, Simple Icons). App icon 16 to 1024 px at 1x and 2x in `Assets.car` plus `AppIcon.icns`. Menu bar glyphs: 18 px and 36 px (@2x) for light, dark and both "-dot" variants; asset-catalog `MenuBarIcon` / `MenuBarIconAlert` at 1x and 2x |
| 22 | Demo fixtures in the release | INFO | `MergeCue_MergeCueFixtures.bundle` (840 KB) ships for demo mode. Its tokens are synthetic and say so (`ghp_FixtureTokenThatMustBeRedacted…`, `glpat-FixtureSecretValue…`, "Synthetic fixture token") |
| 23 | URL schemes / document types | PASS | No `CFBundleURLTypes`, `CFBundleDocumentTypes` or exported UTIs, and none needed: `mergecue://change-request/…` is only read back from a notification's `userInfo`; `mergecue://tasks/…` are MCP resource URIs, not OS URLs (D112 chose not to register a scheme) |
| 24 | Launch at login | PASS | `SMAppService.mainApp`, opt-in from Settings › General only; status `requiresApproval` explained in the UI; "available only in the installed app" outside a bundle |
| 25 | Launch from the DMG / App Translocation | **PARTIAL** (F2) | D122 refuses MCP registration from `/Volumes/…` or `…/AppTranslocation/…` with "Move MergeCue to Applications first…". But nothing tells the person at launch, the manual "copy this command" text in agent setup still uses the transient helper path, and Launch at login can be switched on from the DMG |
| 26 | First run (demo, isolated) | PASS | Started, menu bar item drawn, alive and idle at 22 s (RSS 138 MB, 0 % CPU), clean exit 2 s after SIGTERM, IPC socket removed. Wrote only under the scratch `MERGECUE_HOME` (`demo/mergecue.sqlite*`, `demo/scenario`, `ipc/token`, `ipc/mergecue.sock`, empty `handoff`, `logs`, `worktrees`) and the scratch preferences domain. `lsof` during the run: no file under the real `~/Library/Application Support/MergeCue` or a keychain; that folder's mtimes identical before and after; stderr empty; no crash report. Licensing off, so no Keychain read. The automatic update check ran against the unregistered `mergecue.app` without any visible error |
| 27 | Crash-prone code at launch | PASS | Shipping targets: no `fatalError`, `try!` or `as!`. Two `preconditionFailure`s, both on compile-time constants covered by tests (`SecretRedactor` patterns, `URL(staticString:)`). Two literal force unwraps (F8). Launch failures show an alert ("MergeCue couldn't start" / "MergeCue is already running") instead of trapping |
| 28 | Release assertion configuration | PASS | `SWIFT_OPTIMIZATION_LEVEL = -O` (assert() compiled out, precondition kept), `SWIFT_COMPILATION_MODE = wholemodule`, `ENABLE_NS_ASSERTIONS = NO`, `ENABLE_TESTABILITY = NO`, `ONLY_ACTIVE_ARCH = NO`, DEBUG-only code (helper override, package-root fallback) not active |

## Findings

Severity: **High** = fix before launch; **Medium** = should fix before launch, small; **Low** = after launch is fine.

### Blockers

None in the bundle itself. Still open and already tracked elsewhere: **S2-H2 (owner only)**. This build carries
`MCWebsiteURL = https://mergecue.app` and `MCUpdateFeedURL = https://mergecue.app/version.json`, and on 2026-12-22
`mergecue.app` has no DNS records (`dig` empty). Register the domain before release, or build with both values empty.

### F1 High: no Files and Folders purpose strings

macOS asks "“MergeCue” would like to access files in your Documents folder" the first time the checkout search
(`Find checkouts`, `scanCheckouts`) walks `~/Documents` or git touches a checkout under Documents, Desktop or
Downloads (child processes count as MergeCue). Without a purpose string that prompt has no explanation, on the
first-run path, for a developer tool asking for full file access: people deny it, and the search silently finds
nothing. It doesn't crash (Files and Folders is the one TCC class that tolerates a missing string), so this is not a
hard blocker, but it is a trust problem at the worst moment.

Fix (App lane, `App/Info.plist`, no em dashes):

```xml
<key>NSDocumentsFolderUsageDescription</key>
<string>MergeCue looks for your repository checkouts in Documents and runs git in the ones you map. Nothing leaves your Mac.</string>
<key>NSDesktopFolderUsageDescription</key>
<string>MergeCue runs git in repository checkouts you mapped on your Desktop. Nothing leaves your Mac.</string>
<key>NSDownloadsFolderUsageDescription</key>
<string>MergeCue runs git in repository checkouts you mapped in Downloads. Nothing leaves your Mac.</string>
<key>NSRemovableVolumesUsageDescription</key>
<string>MergeCue runs git in repository checkouts you mapped on this drive. Nothing leaves your Mac.</string>
<key>NSNetworkVolumesUsageDescription</key>
<string>MergeCue runs git in repository checkouts you mapped on this network volume. Nothing leaves your Mac.</string>
```

Add a test next to the em-dash source scan that every `NS*UsageDescription` value has no em dash. Then check the
prompt text once on a clean user (QA D-list below).

### F2 Medium: launch from the DMG or a translocated copy is only caught at registration

Opening MergeCue straight from the mounted DMG is the most common first-run mistake. Today:
- no message at launch; the setup assistant runs normally until agent registration fails with "Move MergeCue to
  Applications first…";
- `AgentSetup.genericCommand` (`Sources/MergeCueUI/Window/Settings/AgentSetup.swift:340`) builds the
  copy-and-paste `claude mcp add … -- '<helper>'` / `codex mcp add …` with the running helper path, so the manual
  route writes `/Volumes/MergeCue 1.0.0/…` or an `AppTranslocation` path into the agent config, which D122 meant to
  prevent;
- Launch at login registers the DMG copy.

Fix (App lane): when `MCPHelperLocator.isTransientLocation(Bundle.main.executableURL)` is true, show one calm banner
or alert at launch: "MergeCue is running from the disk image. Drag it to Applications, then open it from there."
(primary "Show in Finder" for the DMG window is enough; no auto-move). In that state the manual command shows
`/Applications/MergeCue.app/Contents/MacOS/mergecue-mcp` with the same note, and the Launch at login switch is
disabled with that reason. Test the predicate-driven state in the UI tests or a model test.

### F3 Medium: release binaries are not stripped; dSYMs not kept

`scripts/build-app.sh` runs `xcodebuild … build`, which never strips (`DEPLOYMENT_POSTPROCESSING = NO`). The release
app is 117 MB with full symbol tables; stripped it is about 57 MB (download, DMG and update size roughly halve; a
previous DMG was 38 MB). Separately, the `MergeCue.app.dSYM` and `mergecue-mcp.dSYM` the build produces stay in
`build/DerivedData` and are lost, so crash reports from users can't be symbolicated.

Fix (Release lane): in `build-app.sh`, for `Release` add `DEPLOYMENT_POSTPROCESSING=YES` to the xcodebuild settings
(Xcode then strips before it signs; keep `STRIP_STYLE` default). In `release.sh`, after the build, zip
`build/DerivedData/Build/Products/Release/*.dSYM` to `dist/MergeCue-<version>-dSYMs.zip` (kept privately, never
uploaded with the release) and check `dwarfdump --uuid` matches the shipped binaries. `release-verify.sh`: fail if
`nm -a` of either binary lists more than a few thousand symbols.

### F4 Medium (verify): helper carries `com.apple.application-identifier` without a profile

Xcode adds `com.apple.application-identifier` to `mergecue-mcp` even with `CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO`.
It is a profile-backed entitlement and the helper embeds no profile. It launched here, but restricted entitlements
without a profile are the classic "killed: 9 / code signature invalid" on another macOS version, and the helper is
what every agent spawns. Nothing uses it.

Fix (Release lane, or App lane for project.yml): give the helper an explicit empty entitlements file
(`App/mergecue-mcp.entitlements`, an empty dict, set as `CODE_SIGN_ENTITLEMENTS` for the `mergecue-mcp` target) and
confirm `codesign -d --entitlements - …/mergecue-mcp` is empty; if Xcode still adds it, re-sign the helper in
`build-app.sh` for `developerid` (`codesign --force --options runtime --timestamp --sign "Developer ID Application:
… (TTSKDZ455K)" <helper>`, then re-sign the app). `release-verify.sh`: fail when the helper has any entitlement.
Until fixed, QA must run the helper from a fresh, quarantined install on macOS 15 (D-list).

### F5 Low: `build-app.sh` mislabels Developer ID builds and skips their runtime check

With `SIGNING=developerid` the script prints "Ad-hoc signature: Hardened Runtime is not checked" and skips the check.
`release.sh` checks it afterwards, so nothing ships wrong, but the label is false. Fix (Release lane): treat
`developerid` like `development` in that branch (team TTSKDZ455K and the runtime flag on both binaries).

### F6 Low: no Command Line Tools

Git runs as `/usr/bin/git` (`GitWorkspaceInspector`, `DemoScenario`). On a Mac without the Command Line Tools that
shim opens Apple's "install the command line developer tools" dialog, and demo mode can't build its scenario (an
alert "MergeCue couldn't start"). Rare for this audience (Claude Code and Codex users). Fix (App lane, post-launch):
check `xcode-select -p` once and show "MergeCue needs git. Install the Command Line Tools…" instead.

### F7 Low: plain-http self-managed hosts and ATS

No `NSAppTransportSecurity` keys, so URLSession refuses plain `http://` hosts, although `URLSessionTransport` and
`Pagination` accept the `http` scheme. If the connect form accepts an `http://` GitLab or GitHub Enterprise URL, the
person gets a transport error. Fix (App lane, post-launch): reject `http://` in the connect form with "MergeCue
connects over HTTPS only", or document it in the FAQ.

### F8 Low: two literal force unwraps (CLAUDE.md rule)

`Sources/MergeCueUI/Window/Settings/LicenseSettings.swift:158` (`URL(string: "https://paddle.net")!`) and
`Sources/MergeCueLicensing/Model/LicensingConfiguration.swift:18` (`URL(string: "https://api.revenuecat.com/v1")!`).
Safe constants, but CLAUDE.md forbids force unwraps outside tests. Fix: `URL(staticString:)` (package-visible in
MergeCueCore; MergeCueLicensing may need its own copy).

### F9 Low: compiler warnings in the release build

Seven, each built twice (two architectures): `MainWindowView.swift` main-actor static read from a Sendable closure;
`DispatchStdioTransport.swift` captured `var frame` in concurrently executing code (benign, make it a `let`);
`IPCClientExchange.swift` weak/strong capture mismatch; `InboxSummaryCards.swift` unused `withAnimation` result;
`SkillEditSheet.swift` unused `original`; `ChangeRequestSchedule.swift` confusable trailing closure;
`BitbucketWrites.swift` `try` with no throwing call. None affect behaviour; fix in one pass after launch.

### Info

- I1. Toolchain: this Mac builds with Xcode 27.3 / SDK macOS 27.3, while CLAUDE.md says Xcode 26.6. Release
  behaviour follows the SDK it is linked against; the fresh-install QA on macOS 15 and 26 covers it. Update CLAUDE.md
  when convenient.
- I2. Resource bundle identifiers come from the checkout folder name (`src.MergeCueUI.resources` here,
  `mergecue-app.MergeCueUI.resources` from the main checkout). Cosmetic; never shown.
- I3. Owner's Mac only: LaunchServices holds 13 registrations of `com.thiagocenturion.MergeCue` (Trash copies,
  `dist/`, DerivedData, other sessions' scratch builds, the stale repository-root copy). `release.sh` notes that such
  duplicates make Notification Center pick the wrong copy. The owner can clear the non-/Applications ones with
  `lsregister -u <path>` (no effect on users).
- I4. Upgrading the owner's own install from an Apple Development build to this Developer ID build changes the
  designated requirement, so the existing file-keychain items may ask once for access. New users are unaffected.
- I5. Agent detection runs the `claude` CLI, which writes its own `~/.claude.json` and a backup (seen in the scratch
  home during the run). Expected CLI behaviour, not MergeCue's; worth one line in the privacy FAQ if asked.

## Additions for the fresh-install QA (checklist D)

1. Open MergeCue directly from the mounted DMG (not dragged): note what the person sees; after F2, the move banner.
2. Run Find checkouts with a repository in `~/Documents`: the Files and Folders prompt shows the F1 text; allow and
   deny both leave the app usable.
3. On macOS 15, from a quarantined download installed to /Applications: register with Claude Code, start `claude`,
   and confirm the agent lists the `mergecue` tools (the helper launches under Gatekeeper; covers F4).
4. `codesign -d --entitlements - /Applications/MergeCue.app/Contents/MacOS/mergecue-mcp` shows no entitlements
   (after F4), and the installed app size is about 57 MB (after F3).
