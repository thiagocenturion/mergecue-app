# MergeCue launch backlog

**Target: public launch by Sunday 2026-12-27.** The single list the launch work runs from: the lead session, its
department agents and the "MergeCue launch work" routine all pick from here, lock what they take, and check it off
with the commit hash.

Sources: `docs/launch/security-audit.md` (S), `bug-perf-audit.md` (BP), `ux-audit.md` (B = launch blocker,
D/N = nice to have), `market-and-business.md` (M), `access-modes.md` (AM). Each item names its source.

Rules for whoever picks an item:
- Read `CLAUDE.md` and the item's source section first. Verify the finding in code before fixing it.
- **Lock first.** Put the item under "In progress" with your name (lead, a department agent, or routine) and the
  date-time before starting. Don't take a locked item; a lock older than 8 hours with no commit is free again.
- **One writer per area.** Lanes below say which files each lane owns. Sources/ has ONE writer at a time (the app
  build and test suite are shared); website/ sections each have one owner. If `git status` shows uncommitted
  changes you didn't make in an area, that area is busy: pick something else.
- One item (or a few small related ones) per commit. Tests first-class: Swift Testing, deterministic, no network,
  never the real `~/Library/Application Support/MergeCue` or Keychain.
- `scripts/test.sh` must pass before committing app code. Commit and push straight to `main` (owner's choice, no
  PRs). Stage only your own files: other sessions share this checkout.
- Owner-visible behaviour changes get a `DECISIONS.md` entry (next free D number).
- Never use an em dash in user-facing copy. No new third-party dependencies. No analytics (owner decision 2026-12-21).
- Items under "Owner only" are never done by an agent: list them in the run summary instead.

## Critical path to launch (in order)
1. Owner: domain (mergecue.app), host for the static site, Paddle seller account (verification needs the live
   site with pricing, terms, privacy and refund pages), support email. **Fallback if Paddle isn't approved by
   Thu 12-24: launch v1.0 free (licensing is off unless keys are configured) and turn Pro on in an update.**
2. Legal pages live on the site (privacy, terms, refund, EULA, acknowledgements) — Legal lane.
3. Paddle hosted checkout links on the pricing page + license activation verified end to end with test keys —
   Release lane (code behind config) + owner keys.
4. Release build: version 1.0.0, notarized DMG, download URL, update-check JSON — Release lane.
5. Website complete (all sections) and published — Website lane + owner publish.
6. Launch kit ready (Show HN, Product Hunt, Reddit r/macapps, X, directories) — GTM lane; owner posts.
7. Final QA pass on macOS 15 and 26, fresh-install walkthrough, App-level audit — QA lane.

## Lanes (who owns which files)
- **App (Sources/, Tests/, DECISIONS.md)**: one writer at a time. Queue = "Next: app" below.
- **Website (website/)**: hero = website/demo/; sections = website/sections/<name>.* + their index.html markers.
- **Legal (website/legal/, docs/legal/)**.
- **Release & payments (docs/launch/release/, scripts/release*, website/version.json)**.
- **Go-to-market (docs/launch/gtm/)**.
- **QA & design (docs/launch/qa/, docs/evidence/)**: reports and screenshots; fixes go through the App lane.

## Done
- [x] CI hang on 3-core runners (blocking pipe reads, SDK client spin) — b8ea0f4
- [x] Audits: security, bugs/perf, UX, market and business — b8ea0f4

- [x] Licensing core (`MergeCueLicensing`, D96) — 7881159
- [x] CI: runs on main finish instead of being cancelled — fac5d2b
- [x] Access-mode audit (`docs/launch/access-modes.md`) — 6a59d10
- [x] B2 em dashes in app copy + source-scanning test — 5efd3fa
- [x] Security fixes S-H1, S-M1..M3, S-L1, L2, L4, L6 (D98) — 5efd3fa
- [x] Bug/perf fixes BP-H1 (D97), M1, M2, M3, M4 (sheen), M5, M8..M10 — 5efd3fa
- [x] CI: process-timing tests in their own pass — 9eba3d6

- [x] Lane A: review findings as draft inline comments (D101); paste the agent's answer (D102) — fcd7100
- [x] Lane B: AgentIntegration modes, token capabilities, SSO, bot warnings, licensing wired in (D103, D104) — fcd7100
- [x] Lane C: one needs-you count, no focus ring, 0-failures fix, keyboard triage, Fix all feedback (D99, D100) — fcd7100
- [x] Naming check: keep MergeCue — 1cf9b5b
- [x] Website redesign, Harborline marketing data, renders and hero clips — 7cad2d4
- [x] AM1-AM6 access modes, token-aware writes, SSO, bot warnings (D103); licensing wired in (D104) — fcd7100
- [x] B1 setup assistant in three steps (D105) — 7297ae3
- [x] Release & payments plan: payments, distribution, updates, checklist (docs/launch/release/), release-verify/version-json/deploy scripts, website/version.json, dry run — 96b453a
- [x] Skills in custom prompts: Claude Code and Codex skills after consent, `/` suggestions, details, guarded SKILL.md edits (D106)
- [x] Legal pages (privacy, terms, refund, EULA, acknowledgements), Paddle checklist, in-app notices spec (docs/legal/) — 01925fb
- [x] B3 Plain-language agent registration status, "Fix Registration" primary, paths behind Details (D107) — 0dc8a33
- [x] Go-to-market launch kit: plan (Show HN Sun 12-27, PH Tue 1-12), HN/PH/Reddit/X/Bluesky/LinkedIn drafts, MCP directories, newsletters, press kit, SEO, asset list + capture-loops.mjs (docs/launch/gtm/) — db099c2


- [x] Website sections wave: Attio-style hero, features 1-10, day, agents, Signal Gravity, legal links — 6f199b6

## In progress
- lead (2026-12-21 22:00): Website follow-ups: SEO meta, /press, channel short paths, launch captures, dead CSS — website/ (except demo/, sections/)
- lead (2026-12-22 00:30): App wave 3: B3, Send back with notes, approval copy, legal in-app notices, B11, version 1.0.0 config — Sources/ (App lane busy)

## Next: app (one at a time, in order)
- [ ] B11 About / Help / Check for Updates menu items. Spec: `docs/launch/release/updates.md` (feed schema, build compare, host allowlist, About pane + menu item, weekly automatic check on by default with a toggle, banner not alert, tests)
- [ ] Release config (payments.md P1): Info.plist `MCLicensingRCPublicKey`=`$(MC_LICENSING_RC_PUBLIC_KEY)`, `MCLicensingCheckoutURL`=`$(MC_LICENSING_CHECKOUT_URL)`, new `MCUpdateFeedURL`=`$(MC_UPDATE_FEED_URL)`; project.yml defaults (licensing empty, feed `https:/$()/mergecue.app/version.json`); `scripts/build-app.sh` passes `-xcconfig "$XCCONFIG"` when set (gitignored `config/*.local.xcconfig`, already in .gitignore). Version 1.0.0 / build 100 is bumped on release day (checklist.md B)
- [ ] Licensing P2 (payments.md §8): after Buy Pro, re-check on app activation, popover open and every 20 s for 30 min until Pro; optional `mergecue://license/refresh` URL scheme (no parameters read)
- [ ] Licensing P3: read `subscriber.management_url` (https only) and show "Manage Subscription…" (secondary) in Settings › License for paid Pro; fallback https://paddle.net
- [ ] Copy: approval button reads "Approve Post comment" (`Approve \(action.displayName)`); make it read naturally ("Approve and Post", "Post Comment")
- [ ] Task review: "Send back with notes" (engine `rejectResult(note:)` exists, the UI only offers Discard / Run Again without a note; the website used to promise it)
- [ ] B7 Clipped content in tabs, empty inbox, AI panels, narrow board, task review
- [ ] B8 shadowRoom/shadowRail on the 12 scroll views; 2× crop review on macOS 26
- [ ] AM7 Provider x setup test matrix (access-modes.md test matrix)
- [ ] BP-M7 Reload cost grows with task history (prune terminal tasks, cheaper heartbeat)
- [ ] M feature 5: morning digest notification + global hotkey polish
- [ ] README/TESTING/DECISIONS: refresh the stale "Blocked by access or platform" lists
- [ ] B10 Regenerate docs/evidence/snapshots
- [ ] BP Split files over 600 lines (AppModel, InboxList, SettingsPanes, ChangeRequestPanel, TaskReview, PopoverView, mergecue-snapshots)
- [ ] M feature 2: browser sign-in (OAuth device flow) for GitHub and GitLab, behind config (needs owner OAuth apps to ship)
- [ ] N3..N14 UX nice-to-haves (see ux-audit.md §8)

## Next: other lanes
- [ ] Website: pricing copy for a paid or a free launch (release/payments.md §7), `/thanks/` page showing `?app_user_id=` as the license code (§6), optional `/buy/` page; Download buttons keep `download/MergeCue.dmg` (redirected by release/site/_redirects)
- [ ] Legal: privacy must cover the weekly update check (GET mergecue.app/version.json, app version + IP to Cloudflare) and the RevenueCat check at every launch; host log retention: Cloudflare Pages keeps no per-request logs on the free plan (verify)
- [ ] Release (after owner keys): sandbox end-to-end purchase test, release/payments.md §5; record in release/sandbox-test.md
- [ ] Later (post-launch): licensing P5 trial start as RevenueCat attribute; P6 receipt import only if sandbox step 5 fails; styled DMG background; Founder package removal on 2027-01-26
- [ ] Website: fill placeholders (domain, contact, DMG link) once the owner gives them
- [ ] QA: fresh-install walkthrough on macOS 15 and 26 (demo, live GitHub, Prompts only, No AI), report in docs/launch/qa/
- [ ] Pre-launch audit of the app bundle (entitlements, hardened runtime, privacy strings, crash-free first run)

## Owner only (agents list these, never do them)
- Buy/confirm the domain (mergecue.com is registered by an unknown party since 2026-06-30; mergecue.app / .dev were free on 2026-12-21) and the `mergecue` GitHub handle.
- Paddle seller account (confirm Brazil onboarding), RevenueCat project + public key, put keys in the app config.
- Approve final pricing (proposed: Free 1 account; Pro $6/mo or $48/yr; 14-day trial; $99 Founder lifetime for 30 days).
- Publish the website (host choice) and set up the support email; legal review of privacy, terms, refund and EULA drafts.
- Register GitHub/GitLab OAuth apps for browser sign-in.
- Connect live GitLab and Bitbucket accounts for the live acceptance gate; authorize live test writes.
- Decide on an auto-updater (Sparkle would be a new dependency, which CLAUDE.md forbids today).
- Approve the automatic update check default (recommended: on, weekly, toggle in Settings; release/updates.md).
- Remove the Founder package from the RevenueCat offering and archive the Paddle price on 2027-01-26 (launch + 30 days).
- Formal trademark search (USPTO, EUIPO, INPI) before paid marketing.
