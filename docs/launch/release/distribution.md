# Distribution: site, downloads, support e-mail (release lane)

Status 2026-12-21. Nothing here has been bought or published. Found on this Mac: `wrangler` 4.107 is installed and
**already logged in to the owner's Cloudflare account**; `gh` is logged in as `thiagocenturion`; the repo
`thiagocenturion/mergecue-app` is **public**; `mergecue.app` has no DNS (NS) records today, consistent with it being
unregistered (BACKLOG says it was free on 2026-12-21).

## Recommendation

| Need | Choice | Why |
| --- | --- | --- |
| Domain | **mergecue.app at Cloudflare Registrar** | At-cost (third-party price check: about $8 first year, $14 renewal), same account as hosting and e-mail, DNS set up automatically. `.app` is HSTS-preloaded: HTTPS only, which Pages gives for free. |
| Static site | **Cloudflare Pages, direct upload** (`scripts/release-deploy.sh site --publish`) | Free, unlimited static requests, custom domain + certificate in one click, `_headers` and `_redirects` files, no cookies unless you turn on bot products. Direct upload (not Git integration) so a push to `main` by any agent never publishes the site: the owner decides when. |
| DMG | **GitHub Releases on the public repo** behind `mergecue.app/download/...` redirects | Free bandwidth, 2 GiB per file (DMG is 38 MB, too big for Pages' 25 MiB file limit), immutable versioned URLs, `releases/latest/download/<name>` gives a stable "latest" URL, `gh` already logged in. The redirect keeps our own URL in every link so we can move to R2 later without touching the site or old app builds. |
| Support e-mail | **Cloudflare Email Routing**: `support@mergecue.app` and `hello@mergecue.app` forward to the owner's inbox | Free, 2 minutes once the domain is on Cloudflare. Replies go out from the personal address; for replying *as* support@, add Gmail "Send mail as" later (needs an SMTP service) or accept replying from the personal address at launch. |

Alternatives considered:
- **GitHub Pages**: free and simple, but no `_headers` (no CSP/HSTS control, no cache control for `version.json`),
  redirects only through meta-refresh, and the site would publish from a branch every agent pushes to.
- **Netlify**: equivalent features, but the free plan meters bandwidth (100 GB/month historically) and credits;
  a launch spike plus a DMG mirror could hit it. No advantage over Cloudflare here.
- **Cloudflare R2 for the DMG** (`downloads.mergecue.app`): 10 GB storage and zero egress free; worth it only if we
  want download counts in our own logs or GitHub becomes a problem. Needs a bucket, a custom domain and an upload
  step per release. Kept as plan B; the `/download/*` redirects make the switch invisible.

## URL scheme

| URL | Goes to | Used by |
| --- | --- | --- |
| `https://mergecue.app/` | Pages | site |
| `https://mergecue.app/download/MergeCue.dmg` (and `/download`) | 302 to `https://github.com/thiagocenturion/mergecue-app/releases/latest/download/MergeCue.dmg` | every Download button (the site already links `download/MergeCue.dmg`, so no HTML change) |
| `https://mergecue.app/download/1.0.0` | 302 to `.../releases/download/v1.0.0/MergeCue-1.0.0.dmg` | release notes, support |
| `https://mergecue.app/version.json` | Pages, `Cache-Control: max-age=300`, CORS `*` | "Check for Updates" (`updates.md`) |
| `https://mergecue.app/releases` | 302 to GitHub Releases | changelog link |
| `https://mergecue.app/thanks/` | Pages (Website lane page) | RevenueCat success redirect (`payments.md`) |
| `https://mergecue.app/legal/...` | Pages (Legal lane) | Paddle review, app links |

Every release uploads three assets: `MergeCue-<v>.dmg`, `MergeCue-<v>.zip`, and a copy named `MergeCue.dmg` (the
stable "latest" name), plus `SHA256SUMS`. Checksums are also in `version.json` (`sha256` of the versioned DMG) and
printed by `scripts/release-verify.sh`.

Config files (release lane): `mergecue-web/deploy/_redirects` and `mergecue-web/deploy/_headers`.
`scripts/release-deploy.sh site` runs `mergecue-web/tools/deploy.sh`, which copies `site/` into its `dist/site`, adds those
two files, computes the CSP hash of every inline `<script>` (today one, the reduced-motion check), checks
`version.json`, lists unfilled placeholders (`example.com`, `[SUPPORT EMAIL]` and the like; `--publish` refuses them), warns on em
dashes, and refuses files over 25 MiB. Headers: nosniff,
`Referrer-Policy`, `X-Frame-Options: DENY`, `Permissions-Policy`, HSTS, COOP and a strict CSP
(`default-src 'self'`, scripts only from the site plus the hashed inline block, no third-party anything).

**No cookies:** Pages sets none. Keep these Cloudflare features **off** for the zone: Bot Fight Mode (sets `__cf_bm`),
Web Analytics / RUM beacon (owner decision: no analytics), Zaraz, Rocket Loader, Email Address Obfuscation (it
injects a script, which the CSP would block).

## Owner steps, click by click

### D1. Domain (15 min, ~$8-14)
1. `dash.cloudflare.com` (you are already logged in on this Mac's wrangler; use the same account) › **Domain
   Registration › Register Domains** › search `mergecue.app` › **Purchase** (1 year, auto-renew on, WHOIS
   redaction on by default).
2. Nothing else: the zone and DNS appear automatically.
   (Also grab the `mergecue` GitHub handle if you want it; not needed for downloads.)

### D2. Site on Pages (10 min, after D1; an agent can run the deploy once you say "publish")
1. Terminal in the repo: `scripts/release-deploy.sh site` (dry run, read the warnings), then
   `scripts/release-deploy.sh site --publish`. The first run asks wrangler to create the Pages project `mergecue`:
   answer **Yes**, production branch `main`. If wrangler says the token lacks Pages permission, run `wrangler login`
   once and repeat.
2. Dashboard › **Workers & Pages › mergecue › Custom domains › Set up a custom domain** › `mergecue.app` ›
   **Activate domain**. Repeat for `www.mergecue.app` (then **Rules › Redirect Rules** › template "Redirect from WWW
   to root").
3. Dashboard › the `mergecue.app` zone › **Security › Bots**: Bot Fight Mode **off**. **Analytics & Logs › Web
   Analytics**: leave **disabled**. **Scrape Shield › Email Address Obfuscation**: **off**.
4. Check: `curl -sI https://mergecue.app/ | grep -i -E "content-security|strict-transport|set-cookie"` shows CSP and
   HSTS, and **no** `set-cookie`.

### D3. Support e-mail (5 min, after D1)
1. Zone `mergecue.app` › **Email › Email Routing › Get started** › add **support@mergecue.app** -> your personal
   address; **Add records and enable** (Cloudflare adds MX + SPF).
2. Confirm the verification e-mail Cloudflare sends to your personal inbox.
3. **Routing rules › Create address**: `hello@mergecue.app` -> same inbox (Paddle and the site may use either).
4. Put the addresses in `mergecue-web/config/site.local.conf` (`support_email`, `privacy_email`, `contact_email`; see
   `mergecue-web/config/site.example.conf`): staging prints them on the site.

### D4. First download (2 min, at release, agent can run after your "publish")
`scripts/release-deploy.sh dmg 1.0.0` (dry run) then `... --publish`. Check
`curl -sIL https://mergecue.app/download/MergeCue.dmg | grep -i -E "^(HTTP|location|content-length)"` ends in
`200` with the DMG size.

## Costs at launch scale
Domain ~$8-14/year. Pages, Email Routing, GitHub Releases: $0. 5,000 downloads x 38 MB = 190 GB from GitHub, free.
Paddle 5% + $0.50 per sale; RevenueCat free under $2.5k monthly tracked revenue.
