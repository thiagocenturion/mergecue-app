# MergeCue launch backlog

**Target: public launch on Thursday 2027-01-07** (moved from 2026-12-27 by the owner on 2026-12-24)**.** The single list the launch work runs from: the lead session, its
department agents and the "MergeCue launch work" routine all pick from here, lock what they take, and check it off
with the commit hash.

Sources: `docs/launch/security-audit.md` (S), `bug-perf-audit.md` (BP), `ux-audit.md` (B = launch blocker,
D/N = nice to have), `market-and-business.md` (M), `access-modes.md` (AM). Each item names its source.

Rules for whoever picks an item:
- Read `CLAUDE.md` and the item's source section first. Verify the finding in code before fixing it.
- **Lock first.** Put the item under "In progress" with your name (lead, a department agent, or routine) and the
  date-time before starting. Don't take a locked item; a lock older than 8 hours with no commit is free again.
- **One writer per area.** Lanes below say which files each lane owns. Sources/ has ONE writer at a time (the app
  build and test suite are shared); the website (`../mergecue-web`, its own repository since D145) has one
  owner per section. If `git status` shows uncommitted
  changes you didn't make in an area, that area is busy: pick something else.
- One item (or a few small related ones) per commit. Tests first-class: Swift Testing, deterministic, no network,
  never the real `~/Library/Application Support/MergeCue` or Keychain.
- `scripts/test.sh` must pass before committing app code. Commit and push straight to `main` (owner's choice, no
  PRs). Stage only your own files: other sessions share this checkout.
- Owner-visible behaviour changes get a `DECISIONS.md` entry (next free D number).
- Never use an em dash in user-facing copy. No new third-party dependencies. No analytics (owner decision 2026-12-21).
- Items under "Owner only" are never done by an agent: list them in the run summary instead.
- **Code freeze from Wed 2026-12-23:** only fixes, copy, docs and release work. No new features or refactors until after launch; post-launch ideas go under "Later".

## Critical path to launch (in order)
1. Owner: domain (mergecue.app), host for the static site, Paddle seller account (verification needs the live
   site with pricing, terms, privacy and refund pages), support email. **Fallback if Paddle isn't approved by
   Mon 2027-01-04: launch v1.0 free (licensing is off unless keys are configured) and turn Pro on in an update.**
2. Legal pages live on the site (privacy, terms, refund, EULA, acknowledgements) — Legal lane.
3. Paddle hosted checkout links on the pricing page + license activation verified end to end with test keys —
   Release lane (code behind config) + owner keys.
4. Release build: version 1.0.0, notarized DMG, download URL, update-check JSON — Release lane.
5. Website complete (all sections) and published — Website lane + owner publish.
6. Launch kit ready (Show HN, Product Hunt, Reddit r/macapps, X, directories) — GTM lane; owner posts.
7. Final QA pass on macOS 15 and 26, fresh-install walkthrough, App-level audit — QA lane.

## Lanes (who owns which files)
- **App (Sources/, Tests/, DECISIONS.md)**: one writer at a time. Queue = "Next: app" below.
- **Website (`../mergecue-web`, D145)**: hero = site/demo/; sections = site/sections/<name>.* + their index.html markers.
  Older items below say `website/…` for what is now `site/…` there.
- **Legal (`../mergecue-web/site/legal/`, docs/legal/)**.
- **Release & payments (docs/launch/release/, scripts/release*, the website's version.json and deploy tool)**.
- **Go-to-market (docs/launch/gtm/)**.
- **QA & design (docs/launch/qa/, docs/evidence/)**: reports and screenshots; fixes go through the App lane.

## Done
- [x] CI hang on 3-core runners (blocking pipe reads, SDK client spin) — 03990f0
- [x] Audits: security, bugs/perf, UX, market and business — 03990f0

- [x] Licensing core (`MergeCueLicensing`, D96) — a251d10
- [x] CI: runs on main finish instead of being cancelled — b7f7afa
- [x] Access-mode audit (`docs/launch/access-modes.md`) — ec8d355
- [x] B2 em dashes in app copy + source-scanning test — 8e0657f
- [x] Security fixes S-H1, S-M1..M3, S-L1, L2, L4, L6 (D98) — 8e0657f
- [x] Bug/perf fixes BP-H1 (D97), M1, M2, M3, M4 (sheen), M5, M8..M10 — 8e0657f
- [x] CI: process-timing tests in their own pass — fcc32d8

- [x] Lane A: review findings as draft inline comments (D101); paste the agent's answer (D102) — 298ebae
- [x] Lane B: AgentIntegration modes, token capabilities, SSO, bot warnings, licensing wired in (D103, D104) — 298ebae
- [x] Lane C: one needs-you count, no focus ring, 0-failures fix, keyboard triage, Fix all feedback (D99, D100) — 298ebae
- [x] Naming check: keep MergeCue — eee6956
- [x] Website redesign, Harborline marketing data, renders and hero clips — 48a1ae7
- [x] AM1-AM6 access modes, token-aware writes, SSO, bot warnings (D103); licensing wired in (D104) — 298ebae
- [x] B1 setup assistant in three steps (D105) — c05d51d
- [x] Release & payments plan: payments, distribution, updates, checklist (docs/launch/release/), release-verify/version-json/deploy scripts, website/version.json, dry run — 42667d7
- [x] Skills in custom prompts: Claude Code and Codex skills after consent, `/` suggestions, details, guarded SKILL.md edits (D106)
- [x] Legal pages (privacy, terms, refund, EULA, acknowledgements), Paddle checklist, in-app notices spec (docs/legal/) — 7b0625a
- [x] B3 Plain-language agent registration status, "Fix Registration" primary, paths behind Details (D107) — 666866f
- [x] Send Back with Notes in task review; notes reach the agent via get_task owner_feedback and the prompt (D108) — e8cfb17
- [x] Approval buttons read as the action (Post Comment, Post 4 Comments, Resolve Thread, Post 4 Replies) — 09fc234
- [x] Legal notices in the app: bundled acknowledgements, legal links, Paddle consent, Manage Subscription (D109) — 32cdf57
- [x] B11 About / Help / Check for Updates (version.json feed, weekly automatic check, banner) (D110) — 472653b
- [x] Release config P1: version 1.0.0 (100), Info.plist values from `$(MC_…)` build settings, `XCCONFIG` in build-app.sh (D111) — 2c90043
- [x] Licensing P2 (look for the purchase for 30 min after Buy Pro) and P3 (Manage Subscription via management_url, Paddle fallback) (D112) — b094ce0
- [x] Go-to-market launch kit: plan (Show HN Sun 12-27, PH Tue 1-12), HN/PH/Reddit/X/Bluesky/LinkedIn drafts, MCP directories, newsletters, press kit, SEO, asset list + capture-loops.mjs (docs/launch/gtm/) — 60e3d08


- [x] Website sections wave: Attio-style hero, features 1-10, day, agents, Signal Gravity, legal links — 284ca3f

- [x] CI: generated scheme no longer depends on the XcodeGen version (CI's 2.49 wrote `buildArchitectures`) — bffa087; CI green on fa9ee90
- [x] B7 + B8 soft scroll edges, empty inbox, AI panel overflow, shadow room, clip-before-glass (D113) — 3fdff17, 7b7b3ea
- [x] BP-M7 heartbeat without history rows, batched history, finished-task cache; snapshot 120 ms → 24.5 ms (D114) — b9986f0
- [x] File splits: AppModel, InboxList, SettingsPanes, ChangeRequestPanel, TaskReview, PopoverView, AgentHandoffPanel, snapshots main (pure moves) — dde8c48
- [x] AM7 provider x setup matrix tests (+ reply write-denial test) — b51058d
- [x] README / TESTING / DECISIONS refresh (features, setups, release pointers, blocked lists) — b221e82
- [x] B10 curated snapshots regenerated (+ tabbed popover, License, coach, Prompts only, No AI) — 629cd0d
- [x] Website follow-ups: SEO title/meta/OG/JSON-LD, sitemap.xml + robots.txt, og-image + PH/X/square stills (website/tools/make-social.mjs), /press page, channel short paths /hn /ph /r /x /li /mcp, CSP checked on the staged site, launch captures (capture-loops.mjs, dist/launch-assets/), dead CSS/JS removed, agents CLS + overflow fixes — 07d83dd, 032c7c7
- [x] Website: approval button labels match the app (Post Reply, Post Comment / Post N Comments, Apply Patch, Post N Replies) — 8f04381
- [x] Test flake: AutoSync pause test and other yield/counted-sleep polling loops now wait by time with a bounded deadline (`Tests/MergeCueSyncTests/Support/Waiting.swift`); 10x under load green — 55cd274
- [x] BP-M7 (c): sync-status-only changes re-read just the statuses in `EngineBackend` (loadState 1.93 ms → 0.13 ms on demo data; full path grows with history, this one doesn't) (D115) — 4b15c56
- [x] M feature 5: morning digest (on at 9:00, Settings › Notifications), keyboard settings lists triage keys and a taken global shortcut (D116) — c57bbd6
- [x] N7, N8, N12, N14 UX nice-to-haves (D117); N3 already met; N4, N5, N6, N9, N10, N11, N13 deferred (D117 says why) — 9b8a289
- [x] M feature 2: browser sign-in (OAuth device flow) for GitHub.com and GitLab.com behind `MC_GITHUB_OAUTH_CLIENT_ID` / `MC_GITLAB_OAUTH_CLIENT_ID`, token renewal, device-code step (D118) — 8dbacba (ships once the owner registers the OAuth apps)
- [x] S2-H1 approved diffs follow hunk counts, split on the newline byte, show mode/symlink/binary notes; `git apply --numstat` guard blocks mismatched previews (D119) — 807770e
- [x] S2-H2 app part + S2-L2: update links trust only the configured site (+ www twin, feed host) and github.com/thiagocenturion/mergecue-app/releases/; feed streamed with a 64 KB cap; empty site/feed values hide checks and links (D120) — 22f0e40 (owner part stays in Owner only)
- [x] S2-M1 skills: unsafe folder names skipped, global before repository, only the handed-off checkout's repository skills, no "follow it" for repository files, prompt controls stripped, paths revealed (D121) — d40a05a
- [x] S2-L1 bounded skill diff computed once; S2-L3 no MCP registration from a DMG or translocated copy (D122) — a6c7861; S2-L4 stale MergeCue.app untracked — 075360a
- [x] Bundle audit F1: Files and Folders purpose strings (Documents, Desktop, Downloads, removable and network volumes) + usage-string test — 7ca538a
- [x] Bundle audit F2: move-to-Applications banner (window, popover, setup assistant; Show in Finder, no self-move), manual mcp add command uses the /Applications helper, Launch at login `notInstalled` (D123) — f541da6
- [x] Bundle audit F3: Release binaries stripped (DEPLOYMENT_POSTPROCESSING), dSYMs zipped privately to dist/MergeCue-<v>-dSYMs.zip with UUID check, release-verify fails on unstripped binaries; app 118 MB → 53 MB — b42e4e9
- [x] Bundle audit F4: mergecue-mcp signed with an explicit empty entitlements file (no com.apple.application-identifier); build-app (developerid), release.sh and release-verify.sh fail on any helper entitlement — c870b05
- [x] Bundle audit F5: build-app.sh checks team, hardened runtime and Developer ID authority for SIGNING=developerid — 369fffb
- [x] Bundle audit F6: no Command Line Tools → "Install the Command Line Tools" notice (no Apple dialog), git never run then, demo starts without git (D124) — ab9c107
- [x] Bundle audit F7: http:// instance URLs refused in the connect form and the engine, no ATS exceptions (D125) — 1e1e117
- [x] Bundle audit F8: the two literal force unwraps use URL(staticString:) — 0adf419; F9: the 7 release-build warnings fixed (Developer ID Release build: 0 warnings) — 1c117b1
- [x] Help center at website/help/ (index, getting started, GitHub, GitLab, Bitbucket, agents, notifications, license and billing, privacy and security, troubleshooting), linked from the homepage nav and footer, in sitemap.xml and rename.sh (see the commit "Website: help center")
- [x] App wave 8: MergeCue Help opens `<site>/help/`, hidden without a site URL — 42da1d1
- [x] App wave 8: bot-token warning in each provider's words (GitHub bot or machine account, GitLab group or project access token, Bitbucket workspace or repository token) — 78b249b
- [x] App wave 8: one label per AI action; the CI action is "Investigate with AI" on cards, menus, popover and the board's Failing button; board signals wrap in narrow stack rows (D126) — bf78ced. Website sections/help/demo already matched; homepage screenshot alt text (website/index.html) and the popover/inbox screenshots still show "Investigate" until they are regenerated
- [x] App matches the website (owner request): Fix all as a list you choose from, everything without MCP, audit fixes (D127 to D129); With / Without MCP tabs replaced by automatic detection (D130); website 1:1 rule (D131)
- [x] Tests: the integration suite hung once (2026-12-22). `runProcess` waited only for Foundation's termination callback; it now checks the process itself, stops at its timeout whatever happens, and never waits on a pipe a grandchild holds (RunProcessTests)
- [x] QA: release bundle re-checked at 7b635a4 (F1, F3, F4, F5 confirmed in the bundle, isolated demo run, helper over MCP): docs/launch/qa/bundle-recheck.md, no blocker — 8751992
- [x] QA: security review of D118 to D139 (docs/launch/qa/security-review-d118-d139.md): no blocker, three Low findings queued — 22f63bf
- [x] CI: the screen guide video test failed in every run since c4ac2b4 because GitHub's runners have Reduce Motion on; the
  tests set it themselves now and cover both modes — 381e958. CI is green on GitHub with it
  (run 51167598456, 2026-12-22)
- [x] Release: `release-deploy.sh site --publish` refuses while any placeholder is left (`[COMPANY LEGAL NAME]`,
  `[SUPPORT EMAIL]`, example.com) — 24d6a72. Site check the same day: no broken page link, anchor or asset, no em dash
- [x] QA: launch kit fact-checked against the shipped app and the rivals' READMEs (docs/launch/qa/launch-kit-fact-check.md):
  15 wrong or outdated claims corrected in the drafts and on the site; K16 to K18 left open — 3e592cb
- [x] Press page video and poster show the current design (3d8ad78); all 18 light launch clips re-recorded into
  dist/launch-assets/captures-2026-12-23/ (local, not committed). The dark set followed the same day,
  with versions of the four clips that say Pro for a free launch (`free-launch/`)
- [x] Security: a review opened from Tasks or the popover starts the agent read-only, like the side panel (gap in audit M3
  since D101) (D140) — 26c3f31
- [x] QA: release build of 72e4769 re-checked and all help pages compared with the app
  (docs/launch/qa/release-candidate-check.md): no bundle blocker, three help pages corrected — 26c3f31
- [x] QA: staged website audited as a paid and as a free launch (docs/launch/qa/website-audit.md): added the missing 404 page, and
  three help pages no longer sell Pro when `launch = free` — d57d39a
- [x] App: a damaged database no longer leaves MergeCue unable to open; too new data and a full disk get a plain message (D141),
  help page section, docs/launch/qa/damaged-data-check.md. `scripts/test.sh`: 1,963 passed. CI has been red since
  51209690169 only because GitHub assigns no macOS runner — b30a985
- [x] QA: review of D140 to D143 (docs/launch/qa/review-d140-d143.md): three defects fixed. The release's domain check passed
  offline and for any `.com.br` name, a checkout link written with `//` lost its address without a word, and a damaged demo
  database could still leave only Quit. 1,964 tests passed. CI's red run 51354142381 was GitHub assigning no macOS runner
- [x] App: the Inbox detail no longer covers the list in a small window, and every split screen keeps both columns whole in
  every text size (D146, `SplitFitTests`). 1,967 tests passed
- [x] App: a grid scrolls sideways to the cards under an open panel, only while some are covered (D147,
  `BoardSidewaysScrollTests`); a review with no findings offers Approve (D148, `CleanReviewTests`). 1,975 tests passed
- [x] App: every split view on one layout, every line draggable, nothing overlaps at any size (D149, `SplitLayoutTests`,
  `SplitWindowTests`). 1,986 tests passed. Left: a hand check of the resize cursor and VoiceOver on the line
- [x] Release + website: Apple silicon only (owner, D150); the app is 41 MB instead of 68
- [x] QA: review of D146 to D152 (docs/launch/qa/review-d146-d152.md): the Merge conflicts filter missed GitHub pull requests
  with green CI, two lists claimed to be empty under a filter, and the site promised conflict alerts the app doesn't have. 2,005 tests passed — 2a474ec (site: 5dac708)
- [x] QA: Prompts only and No AI checked on clean macOS 15 and 26 (docs/launch/qa/fresh-install.md, run 51474698352);
  D153 read again, nothing to fix — 839715d
- [x] App: with scroll bars that always show (macOS does this with a mouse connected), a grid could be pushed 17 pt sideways
  with no panel open (D147). Found by GitHub's Macs, which show them; tested with both settings here
- [ ] App, IN PROGRESS (lead, 2026-12-24): on macOS 26 the split lines could not be dragged in Rules, the Inbox, Reviews,
  Pull requests and Tasks. Cause: a SwiftUI drag gesture gets no events there while a list can take the keyboard. The
  lines use AppKit's mouse events now (D154). Open: CI on macOS 26, and hover with a real pointer

## In progress

## Next: app (one at a time, in order)
- [x] One filter button with a panel and removable chips for Reviews, Pull requests and the Inbox (owner's request, D152)
- [x] Press page video recorded again with D152's filter button (mergecue-web 5dac708; the poster shows a task, so it stays). The other launch clips from 2026-12-23 that show the Inbox still have the smaller icon
- [x] First scroll down after opening the Inbox: dropped frames went from 29 to 32% to 1 to 4% (three rounds each, sample
  data, 2026-12-22). Cause: the author pictures faded in as they loaded, and SwiftUI redraws all the text around a view
  that fades. A picture now appears at once while the list scrolls and still fades in when it is still (D139)
- [ ] Later (post-launch): Reviews drops 10 to 15% of frames with the pointer on the list, 1 to 6% with it away (measured
  2026-12-22). Cause: once any card in a list has `.onHover`, SwiftUI looks for the pointer in the whole card tree on
  every scrolled frame; an empty handler costs the same, and glass that follows the pointer is not the cause. The fix is
  one pointer tracker per list instead of one per card and button (`SettledHover.swift`). Not `allowsHitTesting(false)`
  while the list moves: that swallows clicks and card drops. Left out before the freeze because every list depends on it
- [ ] Later (post-launch): a heavy conversation thread stalls the detail panel for about 50 ms once
- [x] S3-L1, S3-L2, S3-L3 (qa/security-review-d118-d139.md): a renewal's answer is dropped when the account was disconnected
  or signed in again meanwhile (also a refusal, which would have stopped the new sign-in's renewals); a diff too long to
  compare keeps the worktree; excerpts, names and titles in notifications lose invisible characters
- [x] S3-I1: a picture download stops at 2 MB instead of being checked afterwards. S3-I2 needed nothing: Disconnect's
  message and the GitHub help page already say to revoke the token at the provider
- [x] CI: the three suites that ran out of time run in the one-at-a-time pass, and the grandchild test has room. Not seen
  on GitHub yet: no macOS runner was available (two runs on 2026-12-22 gave up after 15 minutes of waiting). Found on the way: checking the MCP helper lost its last error message
  about one time in three when it quit at once (`MCPServerVerifier` now reads its output to the end)
- [x] R1 (qa/bundle-recheck.md): two compiler warnings at Presentation.swift:118, drop the two `?? .distantPast`
- [ ] (needs owner access; skip unless the owner granted Screen Recording) B8 follow-up (QA lane + owner): 2× crops of the live app on macOS 26 (Liquid Glass shadows). Use `swift run mergecue-snapshots --app standard` (preview data); capturing its window needs Screen Recording or computer-use access, which the 2026-12-22 run did not have

## Next: other lanes
- [x] Website: phone-fallback and press screenshots regenerated from the marketing renders (Investigate with AI, no MCP tabs)
- [x] Website: "Send Back with Notes…" exists in task review now (D108); the features-b patch-review footer (website/sections/features-b.js) still shows only Discard. Done: row 5 loop case 6 (footer, sheet, "Sent back with your notes" handoff, improved result), plus the morning digest card in the day sequence (D116)
- [x] (lead) Legal: canonical links in website/legal/*.html end in `.html`, but Cloudflare Pages 308-redirects `/legal/x.html` to `/legal/x`; point canonicals (and og:url) at the extensionless URLs, as website/sitemap.xml does
- [x] (lead) Release: `scripts/release-deploy.sh` warns about `example.com` only in *.html; include sitemap.xml and robots.txt (or substitute SITE_URL there); `website/rename.sh NAME https://domain` already rewrites them
- [ ] Website (Jan 26): Product Hunt badge on the site; "Compare" footer link once the seo.md comparison pages exist
- [x] Release: the 1.0 build takes its site address, update feed, support address, seller name and paid or free launch from
  `config/site.local.conf`, the website's file, and stops when the domain isn't registered or a paid launch has no keys (D142)
- [x] Website: pricing copy for a paid or a free launch (release/payments.md §7; free block in a comment, swap step in release/checklist.md), `/thanks/` page showing `?app_user_id=` as the license code (§6); `/buy/` skipped (optional); Download buttons keep `download/MergeCue.dmg` — c68cccf
- [x] Legal: privacy must cover the weekly update check (GET mergecue.app/version.json, app version + IP to Cloudflare) and the RevenueCat check at every launch; host log retention: Cloudflare keeps no per-request logs unless retention/Logpush is turned on (owner: keep them off) — c68cccf
- [x] Repository: 1.7 GB of old app builds and pictures out of the history, the test build on a private draft release, a check
  that stops large files (D144); the website in its own repository `mergecue-web` (D145)
- [ ] Release (after owner keys): sandbox end-to-end purchase test, release/payments.md §5; record in release/sandbox-test.md
- [x] Website: every owner detail comes from one private file when the site is staged (`config/site.example.conf` →
  `config/site.local.conf`, `scripts/release-fill-site.py`), and `launch = free` swaps all prices at once. The owner fills it in
- [x] CI: a push to main runs once, not again for PR #1; a Linux job stages the site for both launches
- [x] Header blur: the owner still saw a tint, from a window opened before the fix; the new build measures none (light, dark,
  scrolled, Reviews), and a test keeps it out as the window or theme changes (D138)
- [ ] Release + App, only if the owner makes this repository private (K16): move the download redirects, `version.json`,
  `GH_REPO` and `UpdateFeed.githubReleasesPath` to the public repository before the 1.0.0 build, or every download breaks
- [ ] QA: fresh-install walkthrough on macOS 15 and 26, report in docs/launch/qa/fresh-install.md. Install, helper and demo passed on both (2026-12-23), Prompts only and No AI on 2026-12-24. Left (owner or a person): connecting a live account
- [x] Pre-launch audit of the app bundle (entitlements, hardened runtime, privacy strings, crash-free first run): docs/launch/qa/bundle-audit.md; no bundle blocker, S2-H2 (domain) still open
- [x] QA, on this Mac (2026-12-22): release bundle has no helper entitlements, is stripped (67 MB, 13 MB of it the screen
  guides' videos) and carries the prompt texts; the guide opens on the first launch only. Rest needs a clean Mac or VM:
- [x] Free launch: Reddit, X, press kit and directory texts have a free version like Show HN and Product Hunt, and
  `release-deploy.sh dmg` picks the release notes' free paragraph by itself when the app has no licensing keys
- [x] App: the `?` shortcut list calls F "Fix with your agent", like Settings and the help page (K18)
- [ ] QA (a person, 1 minute): start Review with AI, open that task from Tasks in Claude Code, check it says plan mode (D140)
- [ ] QA (fresh install): add bundle-audit.md's four checks (launch from the mounted DMG, Documents prompt text, helper under Gatekeeper on macOS 15 after registering with an agent, helper entitlements/app size, now 41 MB), and play a screen guide video on macOS 15

## Later (post-launch, not before 2027-01-08)

- [ ] App: an Inbox item and notification when your pull request gets merge conflicts (`AttentionReason.mergeConflict` exists,
  nothing creates it; qa/review-d146-d152.md). Put it back on the site and the help page then
- [ ] App: under No AI the Inbox still shows an "In progress" tile that is always 0; hide it, on the site too if it is drawn there
- [ ] App: notice damage in the middle of the database (K1), and clear tokens left in the Keychain after starting over (K2):
  qa/damaged-data-check.md
- [ ] App: once Claude Code's channels leave research preview, consider pushing tasks into an open session (no pasted command); check MCP revision 2026-07-28 support in the Swift SDK first (D130)
- [ ] Later (post-launch): M feature 5 rest: age badges on cards and a digest line in the popover header (D116)
- [ ] Later (post-launch): licensing P5 trial start as RevenueCat attribute; P6 receipt import only if sandbox step 5 fails; styled DMG background; Founder package removal on 2027-02-06
- [ ] N4, N6 (navigation and panel design), N5, N9, N11 (layout rework), N10 (copy pass with the website), N13 (Settings window): ux-audit.md §8, skipped in D117
- [ ] Comparison pages (gtm/seo.md), Claude Code plugin wrapper, Homebrew tap

## Owner only (agents list these, never do them)
- Buy/confirm the domain (mergecue.com is registered by an unknown party since 2026-06-30; mergecue.app / .dev were free on 2026-12-21) and the `mergecue` GitHub handle.
- **Notification pictures (D133, before the site and 1.0 go out: the site shows them):** Apple Developer portal, App ID
  `com.thiagocenturion.MergeCue`: turn on Communication Notifications, create a "Developer ID" provisioning profile for
  it, save it as `release.local.provisionprofile` in the repository root (gitignored). `scripts/build-app.sh` does the
  rest. Then check one real notification of each kind on macOS 15 and 26: the title must stay the action.
- **S2-H2 (launch blocker, owner part):** register `mergecue.app` before any build with the project.yml defaults (`MC_WEBSITE_URL`, `MC_UPDATE_FEED_URL` = mergecue.app) ships; otherwise leave `site_url` empty in `config/site.local.conf` (that hides update checks, help and legal links; tested in D120). `scripts/release.sh` now refuses a build whose domain nobody has registered (D142).
- Paddle seller account (confirm Brazil onboarding), RevenueCat project + public key, put keys in the app config.
- Approve final pricing (proposed: Free 1 account; Pro $6/mo or $48/yr; 14-day trial; $99 Founder lifetime for 30 days).
- Publish the website (host choice) and set up the support email; legal review of privacy, terms, refund and EULA drafts.
- Register the OAuth apps for browser sign-in (D118; until then the option stays hidden):
  - **GitHub**: github.com › Settings › Developer settings › OAuth Apps › New OAuth App. Application name `MergeCue`;
    Homepage URL `https://mergecue.app` (or the GitHub repo URL until the domain is live); Authorization callback URL
    `https://mergecue.app/oauth/callback` (required by the form, never used by the device flow); tick **Enable Device
    Flow**; Register. Copy the **Client ID**. Do not generate a client secret (not needed, never ship one). Apps
    registered from 2027-01-05 get expiring tokens only; the app renews them either way.
  - **GitLab.com**: gitlab.com › Edit profile › Applications › Add new application. Name `MergeCue`; Redirect URI
    `https://mergecue.app/oauth/callback` (required, unused); **untick Confidential**; scopes **read_api** and **api**
    (the app asks for one of them); Save. Copy the **Application ID** (ignore the secret).
  - Put both in `config/release.local.xcconfig` as `MC_GITHUB_OAUTH_CLIENT_ID = …` and `MC_GITLAB_OAUTH_CLIENT_ID = …`
    (docs/launch/release/payments.md P-E), build, and sign in once with each on a test account. For GitLab, check the
    account still syncs after 2 hours (confirms the refresh token works without a secret).
- Connect live GitLab and Bitbucket accounts for the live acceptance gate; authorize live test writes.
- Decide on an auto-updater (Sparkle would be a new dependency, which CLAUDE.md forbids today).
- Approve the automatic update check default (recommended: on, weekly, toggle in Settings; release/updates.md).
- Remove the Founder package from the RevenueCat offering and archive the Paddle price on 2027-02-06 (launch + 30 days).
- Formal trademark search (USPTO, EUIPO, INPI) before paid marketing.
