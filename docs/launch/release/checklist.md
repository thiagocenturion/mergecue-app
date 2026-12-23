# Release checklist: MergeCue 1.0.0 (release lane)

Target: public on Sunday 2026-12-27. Companion docs: `payments.md`, `distribution.md`, `updates.md`.
Scripts: `scripts/release.sh` (build, sign, notarize, staple, DMG + zip, then verify), `scripts/release-verify.sh`
(read-only checks), `scripts/release-version-json.sh` (update feed), `scripts/release-deploy.sh` (stage; publishes
only with `--publish`, and only on the owner's word).

## A. Before release day
- [ ] Owner: pricing approved; Paddle live decision by **Thu 12-24** (paid build) or fallback (free build,
      `payments.md` §7). Write the decision in DECISIONS.md.
- [ ] Owner: domain, Pages, support e-mail (`distribution.md` D1-D3).
- [ ] App lane: P1 (keys/feed via build settings), P2 (auto-check after checkout), B11 (Check for Updates) merged,
      `scripts/test.sh` green. P3 should; P5/P6 can wait.
- [ ] Legal lane: privacy (names RevenueCat, Paddle, the update check, Cloudflare/GitHub as hosts), terms, refund
      (unconditional window), EULA, acknowledgements (swift-sdk MIT) live under `/legal/`.
- [ ] Website details: `cp config/site.example.conf config/site.local.conf` and fill it in (domain, seller, address,
      emails, dates; never committed, the repository is public). `scripts/release-deploy.sh site` puts the values into
      the staged copy and says "no placeholders" (`--publish` refuses them).
- [ ] If launching free, write `launch = free` in that file: the pricing section, the FAQ, the hero, the day section, the
      structured data, the press page and the billing help page change together. The dry run prints which launch it
      staged. `/thanks/` can stay (unlinked, noindex).
- [ ] Paid launch only: sandbox end-to-end test passed (`payments.md` §5), results in `sandbox-test.md`.

## B. Version and build
- [ ] `project.yml` › `settings.base`: `MARKETING_VERSION: 1.0.0`, `CURRENT_PROJECT_VERSION: 100` (then +1 every
      release; `version.json` compares `build`). Run `scripts/generate-project.sh`, commit both `project.yml` and
      `MergeCue.xcodeproj` ("Release 1.0.0 (100)").
- [ ] `scripts/release.sh` takes the app's site address, update feed, support address, seller name and paid or free launch
      from `config/site.local.conf`, the same file as the website (D142). It stops when the domain isn't registered and
      when the launch is paid but the keys are missing. With no site address the app has no update check or help links.
- [ ] Paid launch: `config/release.local.xcconfig` holds the **production** RevenueCat public key and the
      **production** `pay.rev.cat` link (never the sandbox link). Free launch: `launch = free` leaves them out of the build.
- [ ] Release notes: `docs/launch/release/notes/1.0.0.md` (draft exists; `release-deploy.sh dmg` uses the free
      launch's Plans paragraph by itself when the app has no licensing keys; no em dashes).

## C. Build, notarize, verify (agent can run; ~15 min; needs the Mac unlocked)
- [ ] Working tree clean for Sources/ (no other lane's WIP in the build): `git status --short Sources App`.
- [ ] Notary profile present: `xcrun notarytool history --keychain-profile mergecue` (if missing, restore it as in the
      owner's memory note, never ask the owner for the password in chat).
- [ ] `scripts/release.sh` -> `dist/MergeCue-1.0.0.dmg` + `.zip`, app and DMG notarized and stapled, and it ends by
      running `scripts/release-verify.sh 1.0.0`:
  - Developer ID (TTSKDZ455K), secure timestamp, hardened runtime, no `get-task-allow` (app + `mergecue-mcp`)
  - stapled tickets, `spctl` accepts app (`execute`) and DMG (`open`, primary signature), `hdiutil verify`
  - universal binaries, DMG has `MergeCue.app` + `/Applications` link, same build inside
  - **licensing ON/OFF line matches the A decision**; fails if the checkout URL looks like a sandbox link
- [ ] `scripts/release-version-json.sh` -> `website/version.json` (1.0.0, 100, sha256 of the DMG, GitHub URLs).
- [ ] Keep `dist/MergeCue-<v>-dSYMs.zip` (made by release.sh, UUIDs checked) in a private place with each release, never uploaded: it is what symbolicates crash reports users send.
      `scripts/release-verify.sh 1.0.0` again: the version.json section says "matches".

## D. Smoke test on a clean macOS user (owner or QA, 20 min)
System Settings › Users & Groups › add a Standard user "Fresh", log in as Fresh (or a macOS 15 VM):
- [ ] Download from the **real** URL once it's live (D4) or copy the DMG; open it: the window shows MergeCue and
      Applications; drag; eject.
- [ ] First launch from /Applications: Gatekeeper shows only the standard "downloaded from the internet" prompt
      (no "unidentified developer", no "damaged"). `xattr -p com.apple.quarantine /Applications/MergeCue.app` exists
      before first launch.
- [ ] Menu bar icon appears; setup assistant (3 steps) runs; demo mode works with no accounts.
- [ ] Connect one real GitHub account (read-only token is fine); inbox loads; a notification arrives.
- [ ] MCP: register with Claude Code or Codex from Settings; `mergecue-mcp --version` runs from the bundle.
- [ ] About shows "Version 1.0.0 (100)"; Check for Updates says up to date (needs the live `version.json`).
- [ ] Paid build: Settings › License shows the 14-day trial; Buy Pro opens `pay.rev.cat/<token>/mc_…` (don't pay).
      Free build: Settings › License is hidden.
- [ ] Quit, relaunch, log out and back in: state kept; no Keychain prompts beyond the first.
- [ ] Repeat the first-launch check on macOS 26 (QA lane covers both).

## E. Publish (owner's explicit go, then agent or owner)
- [ ] `scripts/release-deploy.sh dmg 1.0.0` (dry run) -> `--publish`: GitHub release `v1.0.0` with
      `MergeCue-1.0.0.dmg`, `MergeCue-1.0.0.zip`, `MergeCue.dmg`, `SHA256SUMS`.
- [ ] Stop tracking the repo-root `MergeCue.app` (test builds, D143): `git rm -r -q --cached MergeCue.app`, add
      `/MergeCue.app/` to `.gitignore`, fix the README line.
- [ ] Commit `website/version.json` (and the release commit) and push.
- [ ] `scripts/release-deploy.sh site` -> `--publish` (site + `version.json` + redirects + headers).
- [ ] Checks: `curl -sIL https://mergecue.app/download/MergeCue.dmg` ends 200 with ~40 MB;
      `curl -s https://mergecue.app/version.json` is 1.0.0/100; download + `shasum -a 256` equals `SHA256SUMS`;
      `curl -sI https://mergecue.app | grep -ci set-cookie` is 0; `curl -sI https://mergecue.app/help/nope` is 404.
- [ ] Paid: one real purchase with the owner's own card (Monthly), confirm Pro, then refund it in Paddle.

## F. Rollback plan
- **Bad build found after publishing:** `gh release edit v1.0.0 --draft` hides it (then `/download/MergeCue.dmg`
  follows "latest" back to the previous release; for 1.0.0 there is none, so instead put the site's Download buttons
  on a "back soon" anchor and redeploy). Fix, bump to 1.0.1 (101), release normally. Never re-upload a different
  file under the same version: checksums and caches would disagree.
- **Bad version.json** (people told to update to a broken build): restore the previous `website/version.json` from
  git and redeploy the site; clients only ever see "newer build" prompts, so a lower build silences the prompt
  within 5 minutes of cache.
- **Licensing misconfigured in the shipped build** (wrong key, sandbox link): the app never downgrades on 401/5xx,
  trials keep running; ship 1.0.1 quickly. If paying users are locked out, grant `pro` manually in RevenueCat ›
  Customers › the license code › Grant entitlement (their code from support e-mail).
- **Paddle/RevenueCat outage:** nothing to do in the app (7-day offline grace, trial unaffected). Remove the
  checkout link from the site only if Paddle suspends the account.
- **Notarization revoked / certificate problem:** Apple revocation blocks launches of that build. Re-sign with a new
  Developer ID, re-notarize, ship 1.0.1; post a note on the site.

## G. Dry run on 2026-12-21 (existing `dist/MergeCue-0.1.0.*`, nothing published)
Ran `scripts/release-verify.sh 0.1.0`, `scripts/release-version-json.sh --check`, `scripts/release-deploy.sh site`
and `scripts/release-deploy.sh dmg 0.1.0` (dry runs; staged folders deleted afterwards). No rebuild: the shared
checkout had another lane's uncommitted Sources/ changes, and `scripts/build-app.sh` would overwrite the notarized
`dist/MergeCue.app`.

| Check | Result |
| --- | --- |
| Bundle | MergeCue 0.1.0 (1), LSMinimumSystemVersion 15.0, universal arm64 + x86_64 (app and `mergecue-mcp`) |
| Signatures | Developer ID Application: Thiago R. Centurion (TTSKDZ455K), timestamp, hardened runtime, no get-task-allow; app entitlement only `personal-information.calendars` |
| Notarization | app stapled, `spctl` "accepted, source=Notarized Developer ID"; DMG signed, stapled, accepted; notary history: last submission Accepted 2026-12-21 (profile `mergecue` present) |
| DMG | UDZO, contains `MergeCue.app` (same build, stapled) + `/Applications` symlink; **no background image** (plain Finder window, acceptable for launch; styled DMG is a post-launch nice-to-have) |
| Sizes / SHA-256 | DMG 38,059,597 B `c309f7060843dfe49b2a8277f18a4b12a0737fedea9bbff9e28499200d01d828`; zip 32,613,269 B `cfd35c861f099f633cd2f6662c0d0f4849dc6ea98f995d22ab9ccacfdafe5d87` |
| Licensing | OFF (Info.plist keys empty), as expected today |
| Update feed | `MCUpdateFeedURL` absent (B11/P1 not done yet) |
| version.json | 1.0.0 placeholder, correctly reported as not matching 0.1.0 |
| Site staging | 61 files, 1.9 MB, one inline script hashed into the CSP; warns `example.com` placeholders in `index.html`, `privacy.html` and `legal/*.html` (Website/Legal lanes) |
| Signing setup | 1 Developer ID identity in the keychain; nothing changed |
