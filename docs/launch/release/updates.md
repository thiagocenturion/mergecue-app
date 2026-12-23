# Updates: "Check for Updates" without a new dependency (release lane spec, App lane implements)

Status 2026-12-21. CLAUDE.md allows one third-party package (the MCP SDK), so Sparkle is out unless the owner
decides otherwise (BACKLOG "Owner only"). V1 ships a tiny feed check that **tells** the user about a new version and
opens the download; it never downloads or installs anything itself. Gatekeeper + notarization protect what the user
then installs.

## Feed

`https://mergecue.app/version.json` (Cloudflare Pages, `Cache-Control: max-age=300`, see `distribution.md`).
Source file: `mergecue-web/site/version.json`, written by `scripts/release-version-json.sh` from the notarized build.

```json
{
  "schema": 1,
  "version": "1.0.0",
  "build": 100,
  "minimumSystemVersion": "15.0",
  "downloadURL": "https://github.com/thiagocenturion/mergecue-app/releases/download/v1.0.0/MergeCue-1.0.0.dmg",
  "sha256": "<64 hex, sha256 of that DMG>",
  "releaseNotesURL": "https://github.com/thiagocenturion/mergecue-app/releases/tag/v1.0.0",
  "date": "2026-12-27"
}
```

| Field | Type | Rule |
| --- | --- | --- |
| `schema` | int | `1`. A client ignores a feed whose schema it doesn't know (> 1). Optional; missing = 1. |
| `version` | string | `MAJOR.MINOR.PATCH`, shown to the user. |
| `build` | int | Monotonic `CFBundleVersion`. **The comparison key.** 1.0.0 = 100, then +1 per release. |
| `minimumSystemVersion` | string | `"15.0"`. If the running macOS is older, say so instead of offering the download. |
| `downloadURL` | string | https only; must be on the configured site host (`MC_WEBSITE_URL`, its `www.` twin or the feed host) or under `https://github.com/thiagocenturion/mergecue-app/releases/` (D120). No `..`, encoded tricks, other ports or user info. |
| `sha256` | string | 64 lowercase hex or empty. Not checked by V1 (the browser downloads); kept for a future in-app download and for users/support. |
| `releaseNotesURL` | string | https only, same rule as `downloadURL` (D120). |
| `date` | string | `YYYY-MM-DD`, display only. |

Unknown fields are ignored. Any parse or validation failure = "couldn't check", never an error dialog on an
automatic check.

## App behaviour (App lane item B11)

**Configuration.** Info.plist `MCUpdateFeedURL` = `$(MC_UPDATE_FEED_URL)`, default in `project.yml`
`https:/$()/mergecue.app/version.json` (payments.md gap P1 does the plumbing). Empty or non-https = feature hidden
(menu item and toggle not shown), so dev builds can turn it off.

**Where it lives.** A small value type + checker, e.g. `MergeCueUI/Backend/Updates/` (`UpdateFeed: Codable,
Sendable`, `UpdateChecker` using the existing `HTTPTransport`, `UpdateAvailability` enum: `.upToDate`,
`.available(version, build, downloadURL, notesURL)`, `.requiresNewerMacOS(String)`, `.failed`). No new dependency,
no Sparkle, no background agent.

**Request.** `GET` the feed, `Accept: application/json`, timeout 15 s, no cookies (`ephemeral` session or
`httpShouldHandleCookies = false`), no query string, no identifiers, nothing about accounts or license. Response
capped at 64 KB. Default URLSession User-Agent (app name + version) is acceptable; the privacy policy says the
update check sends the app version and the IP reaches our host (Legal lane).

**Compare.** Available when `feed.build > Bundle CFBundleVersion` (as Int). If `CFBundleVersion` isn't an Int, fall
back to a numeric component-wise compare of `version` vs `CFBundleShortVersionString`. A feed with a lower build
(rollback) is "up to date".

**UI.**
1. App menu (`MainMenuBuilder`): **About MergeCue**, **Check for Updates…**, separator, Settings… Also in the menu
   bar icon's right-click/status menu if it has one.
2. **About pane** (`AboutPane`): under the version line, a secondary small button **Check for Updates** and one
   caption line with the result ("MergeCue is up to date.", "Version 1.0.1 is available.", "Couldn't check for
   updates. Try again later.") plus, when available, a primary **Download** button (one primary per bar) and a
   secondary **Release Notes** button.
3. Manual check result when the main window isn't open: a small alert ("MergeCue 1.0.1 is available. You have
   1.0.0." / buttons **Download**, **Release Notes**, **Later**). Up to date: "You're up to date. MergeCue 1.0.0 is
   the newest version."
4. Automatic check finding an update: **no alert**. Show the calm bottom-right banner the license banners use:
   "MergeCue 1.0.1 is available." with **Download** and dismiss. Dismissing remembers that `build` and doesn't show it
   again; a newer build shows again.
5. **Download** opens `downloadURL` with `NSWorkspace.open` (the browser downloads the DMG). Copy for the banner and
   alert must not contain em dashes.
6. `minimumSystemVersion` higher than the running macOS: "MergeCue 1.1 needs macOS 16 or later." and no Download.

**Automatic checks: recommendation = ON by default, at most once every 7 days**, plus once at launch if the last
check is older than 7 days. Settings › General: toggle **Check for updates automatically** (on). Reasons: there is
no auto-installer, the app holds provider tokens (security fixes must reach people), and the request carries no
identifiers; a weekly GET of a static file is the least we can do and is disclosed in the privacy policy. If the
owner prefers off-by-default, flip the default only; nothing else changes. Store `lastUpdateCheckAt`,
`dismissedUpdateBuild` in `UserDefaults` (not secret).

**Tests (Swift Testing, no network).** Feed parsing (valid, unknown schema, missing fields, http URL, foreign host,
64 KB cap), comparison (higher/lower/equal build, non-Int build fallback), OS gate, the 7-day throttle with an
injected clock, dismissed-build memory, menu item hidden when `MCUpdateFeedURL` is empty, and a source scan that the
copy has no em dash (existing test).

## Later
- Sparkle 2 (EdDSA-signed appcast, delta updates, in-place install) if the owner accepts a second dependency; the
  feed can stay alongside for the website.
- In-app download + sha256 check + "Install and Relaunch" without Sparkle is possible but is a real installer
  (quarantine, replacing a running app, permissions). Not for V1.
