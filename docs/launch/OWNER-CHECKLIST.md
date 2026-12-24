# Owner checklist: what only you can do before launch

Launch plan: **Show HN Thursday 2027-01-07 ~23:30 UTC**, Product Hunt Tuesday 2027-01-26 (docs/launch/gtm/plan.md).
Everything else is built, tested and pushed; these steps are the remaining gates. Click-by-click detail lives in
the linked docs. Tell the lead session when each is done and it takes over from there.

## Decisions (5 minutes, any time today)
- [ ] **Free launch fallback:** if Paddle isn't approved by Mon 01-04, launch v1.0 free and turn Pro on in an update? (recommended: yes)
- [ ] **Repository:** make `thiagocenturion/mergecue-app` private before launch, with a public `mergecue/mergecue` repo for issues and releases? (recommended: yes; the audits and source are public today)
  **Tell the lead before you change it:** every download and update link points at this repository's releases, so making it
  private on its own breaks them. The links and one line in the app have to move first, before the 1.0.0 build. (qa/launch-kit-fact-check.md K16)
- [ ] **Copyright / seller name:** your personal name (current default) or a company legal name; it must match the Paddle account (docs/legal/README.md placeholders).
- [ ] **Pricing:** approve Free 1 account; Pro $6/mo or $48/yr; 14-day trial; Founder $99 lifetime for 30 days.
- [ ] **RevenueCat:** may the lead create the "MergeCue" project, `pro` entitlement and offering in your account via the connected RevenueCat tools? (you paste the Paddle key yourself)
- [ ] Close the old PR #1 (main → feature/test). It no longer doubles the CI runs, so there is no hurry.

## By Tuesday 12-29, the sooner the better (critical path: Paddle needs the live site)
1. [ ] **Buy `mergecue.app`** (and `.dev` if you like) at Cloudflare Registrar, ~15 min, ~$10. **Security blocker S2-H2**: the app trusts this domain for updates; until you own it, release builds must ship with the update check off. (release/distribution.md D1)
2. [ ] **Cloudflare Pages + custom domain**, ~10 min. Then say "publish the site" and the lead runs `scripts/release-deploy.sh site --publish`. (distribution.md D2)
3. [ ] **Email routing** for `support@` / `hello@`, ~5 min. (distribution.md D3)
4. [ ] **Paddle sandbox**: account, products and prices, payment link `https://pay.rev.cat`, API key, ~10 min. (release/payments.md P-A)
5. [ ] **RevenueCat**: Paddle web config with the sandbox key, then copy the public key (or let the lead create the project first), ~20 min. (payments.md P-B)
6. [ ] **Paddle live signup** as soon as the site is up (identity check, website approval for mergecue.app + pay.rev.cat, payout, W-8BEN), ~30 min + review wait. (payments.md P-C)
7. [ ] Create the `mergecue` GitHub org; check your Reddit account (60+ days, 200+ karma), HN and Product Hunt personal accounts.

## By Wednesday 12-30
- [ ] **OAuth apps** for browser sign-in (optional for launch; token paste and CLI login work without them), ~10 min:
  GitHub OAuth App with **Enable Device Flow**, GitLab application **not confidential** with `read_api` + `api`;
  put both client IDs in `config/release.local.xcconfig`. (BACKLOG "Owner only", D118)
- [ ] Fill in `mergecue-web/config/site.local.conf` (copy it from `mergecue-web/config/site.example.conf`): domain, legal name, CNPJ or `none`, address,
  emails, city, date, and `launch = free` if Paddle isn't approved. One file, ~10 min; it stays on your Mac and fills every
  page when the site is staged, and the app when the release is built. (docs/legal/README.md explains each value)
- [ ] Grant Screen Recording (or computer-use) access so the lead can check Liquid Glass shadows on the live app (B8 follow-up), ~2 min.

## Monday 01-04
- [ ] **Paddle go / no-go.** Live keys into `config/release.local.xcconfig`, or launch free: write `launch = free` in
  `mergecue-web/config/site.local.conf`. If you launch free, the site and the posts say "Pro arrives in an update in
  January": confirm that still holds with the 7 January launch, or tell the lead the new month.
- [ ] Sandbox purchase test together with the lead, ~45 min. (payments.md §5)

## Wednesday 01-06
- [ ] Say "build the release": the lead bumps nothing (1.0.0 build 100 is set), runs `scripts/release.sh` (notarized DMG) and `release-version-json.sh`.
- [ ] Fresh-install smoke test on a clean macOS user account, ~20 min. (release/checklist.md)
- [ ] Say "publish": the lead uploads the DMG and publishes the site.
- [ ] Rewrite the Show HN first comment in your own words (HN asks makers not to post AI-written text). (gtm/show-hn.md)

## Thursday 01-07
- [ ] Post Show HN ~23:30 UTC, stay 3 hours for comments; then the X and Bluesky threads. (gtm/)

## After launch
- Fri 01-08 to Tue 01-12 (not the weekend): LinkedIn, Reddit one sub per day, MCP Registry + directories (gtm/mcp-directories.md).
- Mon 01-18: newsletter pitches; schedule Product Hunt. Tue 01-26: Product Hunt.
- Live GitLab and Bitbucket accounts for acceptance testing (until then the HN comment says they are newer and less tested).
- Formal trademark search before paid marketing; accountant for Paddle payouts (January).
