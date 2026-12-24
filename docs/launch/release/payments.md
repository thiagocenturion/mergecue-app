# Payments: Paddle + RevenueCat (release lane)

Status 2026-12-21. Owner: release & payments lane. Sources: `Sources/MergeCueLicensing` (D96), `AppModel+License.swift`
and `LicenseSettings.swift` (D104), `docs/launch/market-and-business.md` §4-§5, RevenueCat and Paddle docs (links at
the end). Nothing here has been bought, created or published.

## 1. Architecture in five lines

1. Every Mac gets a random **license code** (`mc_` + UUID, Keychain item `dev.mergecue.license`); it is the RevenueCat
   *app user ID*. The 14-day trial starts at first launch of a licensed build, no card, no account.
2. **Buy Pro** opens a **RevenueCat Web Purchase Link** `https://pay.rev.cat/<token>/<license code>` in the browser.
   RevenueCat hosts the page and opens **Paddle Checkout** in it (Paddle = merchant of record: tax, receipt, refunds).
   No Paddle.js on our site, no server of ours.
3. Paddle's webhooks reach RevenueCat ("automatic purchase tracking"); RevenueCat maps the Paddle *price* to a product
   that grants the entitlement **`pro`** to that app user ID.
4. The app asks `GET https://api.revenuecat.com/v1/subscribers/<license code>` with the **public** key at launch, on
   "I've Paid", every 24 h and on wake. `entitlements.pro` active = Pro; 7 days of offline grace; only a successful
   "no pro" answer downgrades.
5. New Mac = paste the license code in Settings › License. Cancel/refund = Paddle (receipt e-mail link, paddle.net);
   when the subscription ends or is refunded, RevenueCat's entitlement expires and the next check drops to Free.

**Licensing is off** (no network, everything free, Settings › License hidden) unless the built Info.plist has both
`MCLicensingRCPublicKey` and an https `MCLicensingCheckoutURL`. That is the free-launch fallback (section 7).

## 2. What the code does today (verified 2026-12-21)

| Piece | Where | Matches the Paddle/RevenueCat flow? |
| --- | --- | --- |
| Config keys `MCLicensingRCPublicKey`, `MCLicensingCheckoutURL`, optional `MCLicensingRCAPIBaseURL` | `LicensingConfiguration.fromInfoDictionary` | Yes. Empty, missing, non-https or an unexpanded `$(...)` = off. |
| Checkout URL = link + `/` + license code (or `{app_user_id}` placeholder) | `LicensingConfiguration.purchaseURL` | Yes: RevenueCat requires the URL-encoded app user ID as the **last path segment**; without it the link is a 404. |
| Entitlement check | `RevenueCatEntitlementClient` (`GET /v1/subscribers/{id}`, `Authorization: Bearer <public key>`) | Yes. Parses `subscriber.entitlements.pro.{expires_date, grace_period_expires_date, product_identifier, purchase_date}`. `expires_date: null` = lifetime (Founder). |
| Entitlement identifier | `LicensingConfiguration.entitlementID = "pro"` | The RevenueCat entitlement **must be named exactly `pro`**. |
| Trial, grace, recheck | `LicenseService` (14 d, 7 d, 24 h) | Yes. |
| Restore on a new Mac | Settings › License › paste code (`adoptLicenseCode`) | Yes. Keeps the new Mac's trial start. |
| Return from checkout | Only the "I've Paid" button and the hourly/24 h timer | **Gap P2** (no automatic check when the buyer comes back). |
| Manage / cancel subscription | Nothing in the app | **Gap P3** (`subscriber.management_url` is not read). |
| Info.plist values | Literal empty strings in `App/Info.plist` | **Gap P1** (no way to inject keys at release time without editing a tracked file). |
| Trial start mirrored to RevenueCat | Not done (D96 note) | Gap P5, post-launch. |

Data that leaves the Mac when licensing is on: the random license code and the public key, to `api.revenuecat.com`,
plus the buyer's details typed into Paddle's checkout. **Legal lane:** the privacy policy must name RevenueCat
(entitlement check, every launch and daily) and Paddle (merchant of record) as processors.

## 3. Products and prices (from market-and-business.md §4, pending owner approval)

| Plan | Paddle product | Paddle price | Billing | RevenueCat product | Package in offering `default` |
| --- | --- | --- | --- | --- | --- |
| Pro monthly | `MergeCue Pro` | $6.00 USD | every 1 month, no Paddle trial | imported price `pri_…` | `$rc_monthly` |
| Pro yearly | `MergeCue Pro` | $48.00 USD | every 1 year, no Paddle trial | imported price `pri_…` | `$rc_annual` |
| Founder lifetime | `MergeCue Founder (lifetime)` | $99.00 USD | one-time | imported price `pri_…` | `$rc_lifetime` |

- All three products attach to the entitlement **`pro`**.
- **No Paddle trial**: the 14-day trial lives in the app (no card). A Paddle trial would ask for a card.
- Tax: Paddle adds sales tax/VAT on top of USD prices by default (tax category "Standard digital goods" or "SaaS";
  pick **Software as a service** for subscriptions and **Standard digital goods** for the lifetime license if asked).
  The site already says "Prices in USD; sales tax is handled by our payment provider."
- Founder window: launch 2027-01-07 + 30 days = **remove the `$rc_lifetime` package on 2027-02-06** (RevenueCat ›
  Offerings › default) and archive the Founder price in Paddle. Existing Founder buyers keep `pro` forever
  (non-consumable, `expires_date` null). Calendar reminder for the owner.
- Discounts (students/OSS 50%): Paddle discount codes; the Web Purchase Link accepts `?discount_code=CODE`.

## 4. Owner steps, click by click

Order matters: Paddle **live** approval needs the public site with pricing, terms, refund and privacy pages first
(see `distribution.md` steps D1-D3). Sandbox needs nothing and can start today.

### P-A. Paddle sandbox (today, 10 min, no approval)
1. Go to `https://sandbox-login.paddle.com/signup`, sign up with the support e-mail you will use (any e-mail works).
2. **Catalog › Products › New product**: name `MergeCue Pro`, tax category *Software as a service*, description
   "Pro plan for MergeCue, a macOS menu bar app for code review." Save.
   - In it, **New price**: $6.00 USD, *Recurring*, billing period 1 month, no trial, name `Monthly`. Save.
   - **New price**: $48.00 USD, *Recurring*, 1 year, no trial, name `Yearly`. Save.
3. **New product** `MergeCue Founder (lifetime)`, tax category *Standard digital goods*; **New price** $99.00 USD,
   *One-time*, name `Founder`. Save.
4. **Checkout › Checkout settings**: set *Default payment link* to `https://pay.rev.cat` and save.
   **Checkout › Website approval** (sandbox does not enforce approval, add it anyway so live mirrors it):
   add `pay.rev.cat` and `signup.cat`.
5. **Checkout › Checkout settings**: turn **off** abandoned-cart / checkout recovery e-mails (RevenueCat can't reopen
   a checkout it started).
6. **Developer tools › Authentication › New API key**: name `RevenueCat`, expiry **never**, permissions: tick
   *Select all*, then also tick the three it leaves out: **Client-side tokens (Read and Write)**, **Customer portal
   sessions (Write)**, **Customer authentication tokens (Write)**. Copy the key (shown once) into your password
   manager. Never paste it in chat, the repo or the app.

### P-B. RevenueCat project (today, 20 min; the RevenueCat MCP connected to this machine can do steps 1, 4 and 5 for you if you say so)
You already have a RevenueCat account (14 projects, none for MergeCue yet).
1. `app.revenuecat.com` › **Projects › + New project** › name `MergeCue`.
2. **Project settings › Apps & providers › + New › Web › Paddle**. Name `MergeCue (Paddle)`. Under **Sandbox**,
   paste the sandbox Paddle API key with **Set secret**, click **Connect to Paddle**. Purchase tracking:
   **Automatic**. Save.
3. **Product catalog › Products › Import** from the Paddle config: the three prices appear as three products.
4. **Product catalog › Entitlements › + New**: identifier **`pro`** (exactly), description "MergeCue Pro". Attach all
   three products.
5. **Product catalog › Offerings › + New**: identifier `default`, mark *current*. Packages: `$rc_monthly` -> monthly
   product, `$rc_annual` -> yearly, `$rc_lifetime` -> Founder.
6. **Web › Purchase Links** (in some dashboards **Funnels › Purchase Links**) › **+ New**: offering `default`,
   payment provider = the Paddle config. Appearance: MergeCue icon, accent = the site's primary color from `mergecue-web/site/styles.css`.
   Success behaviour: **Redirect to a custom success page** = `https://mergecue.app/thanks/` (RevenueCat adds
   `?app_user_id=…`). Save. Copy the **sandbox URL** (`https://pay.rev.cat/sandbox/…` or as shown) and later the
   **production URL** `https://pay.rev.cat/<token>`.
7. **Project settings › API keys**: copy the **public** app-specific key of the Paddle app (not a secret `sk_` key).

### P-C. Paddle live (as soon as the site is public; 30 min of your time, then usually minutes to a few days of review)
1. `https://login.paddle.com/signup`. Seller type: individual / sole proprietor, country **Brazil** (Brazil is a
   supported seller country; confirm in the form). Business name exactly as it will appear in the site's Terms
   (e.g. "Thiago R. Centurion" or your trading name). Identity verification: passport or RG/CNH + selfie.
2. **Checkout › Website approval › Add domain**: `mergecue.app`. Reviewers check: product description, visible
   pricing, Terms, Refund Policy and Privacy Policy linked from the navigation/footer, HTTPS, the seller name in the
   Terms. Refund policy must be unconditional within its window (the Legal lane drafts a 30-day no-questions policy;
   never "all sales final"). Then add `pay.rev.cat` and `signup.cat` too.
   - If Paddle questions `pay.rev.cat` ("not your domain"), reply that checkout is launched through RevenueCat's
     official Paddle integration (`developer.paddle.com/integrations/revenuecat`) and link that page.
3. **Payouts**: bank account for USD wire (a Brazilian bank that receives SWIFT in USD, or a USD account such as
   Wise/Payoneer in your name). Fill the tax form Paddle asks for (W-8BEN for a non-US individual).
4. Repeat P-A steps 2-6 in **live** (same names and prices; live and sandbox are separate accounts).
5. RevenueCat › the Paddle config › **Production**: set the live API key, **Connect to Paddle**, import the live
   prices, attach them to `pro` and put them in the `default` packages (replace or add, per the dashboard).
6. Ask Paddle support in writing (dashboard chat): "Brazil-based sole proprietor selling a macOS developer tool
   (direct download, MCP server bundled) through RevenueCat Web Purchase Links: any blocker?" Keep the answer.

Brazil, outside Paddle (not legal advice): Paddle pays you as a foreign customer; the income is taxable in Brazil
(individual: carnê-leão monthly; or a company under Simples Nacional, where software export revenue has lower tax).
Talk to an accountant in January; it does not block the launch.

### P-D. Keys into the build (5 min, after Gap P1 lands)
Create `config/release.local.xcconfig` (gitignored, see P1) with:
```
MC_LICENSING_RC_PUBLIC_KEY = <RevenueCat public key>
MC_LICENSING_CHECKOUT_URL = https:/$()/pay.rev.cat/<production token>
```
(`/$()/` stops xcconfig from reading `//` as a comment.) Use a separate `config/sandbox.local.xcconfig` with the
sandbox link for test builds. Both values are public by design; they still stay out of git so a forgotten sandbox
link can't ship.

### P-E. Browser sign-in client IDs (optional, D118)
"Sign in with GitHub / GitLab" (OAuth device flow) appears only when the build has client IDs. After registering
the two OAuth apps (BACKLOG "Owner only"), add to the same `config/release.local.xcconfig`:
```
MC_GITHUB_OAUTH_CLIENT_ID = <GitHub OAuth app Client ID, e.g. Ov23li...>
MC_GITLAB_OAUTH_CLIENT_ID = <GitLab.com application ID (64 hex characters)>
```
Client IDs are public; never put a client secret anywhere (the device flow doesn't use one). Leaving either empty hides
that provider's browser option and token paste works as before. Check: the connect sheet of a release build shows
"Sign in with GitHub" first, and a sign-in on a test account ends with the account connected and writes off.

## 5. Sandbox end-to-end test (45 min, owner + agent)

Needs: P-A, P-B, Gap P1 merged, a build made with `config/sandbox.local.xcconfig`. Use a **real-domain e-mail** at
checkout (`.test`, `.invalid`, `.localhost` addresses are silently not recorded) and real sandbox purchases (Paddle's
webhook simulator is ignored by RevenueCat).

| # | Step | Expected |
| --- | --- | --- |
| 1 | Fresh macOS user account (or `security delete-generic-password -s dev.mergecue.license` on a test account). Launch the sandbox build. | Settings › License: "Pro trial, 14 days left". Banner none. |
| 2 | Settings › License › Copy license code. Terminal: `curl -s -H "Authorization: Bearer $RC_PUBLIC" https://api.revenuecat.com/v1/subscribers/<code> \| python3 -m json.tool` | 200/201, `subscriber.entitlements` is `{}`. |
| 3 | Buy Pro… | Browser opens `https://pay.rev.cat/<sandbox token>/mc_…` with Monthly, Yearly, Founder. |
| 4 | Pick Monthly. Card `4242 4242 4242 4242`, any future expiry, any CVC, name, real e-mail, a US ZIP (e.g. 10001). | Paddle success; redirect to `https://mergecue.app/thanks/?app_user_id=mc_…` (404 is fine before the page exists). Sandbox receipt e-mail arrives. |
| 5 | Within 1 minute, repeat the curl from step 2. | `entitlements.pro` with `product_identifier` = the monthly price, `expires_date` about 1 month ahead. **If missing:** the purchase landed on another customer (known community report). Find the transaction in RevenueCat › Customers by e-mail, note its app user ID, report it; fallback is Gap P6. |
| 6 | App: I've Paid. | "Pro, renews or ends <date>." Banner gone, Fix all works, rules can be enabled. |
| 7 | Second macOS user (or VM): launch, Settings › License › paste the code. | "Pro is active on this Mac." |
| 8 | Cancel: open the receipt e-mail's "Manage subscription" link (or Paddle sandbox dashboard › Customers › subscription › Cancel *immediately*). | Within minutes the curl shows `expires_date` in the past. App after Check Again: "Free." |
| 9 | Buy Founder with the same code. | `entitlements.pro.expires_date` = null; app: "Pro, lifetime." |
| 10 | Refund the Founder transaction (Paddle sandbox › Transactions › Refund full; sandbox auto-approves). | `pro` disappears or expires within minutes; app drops to Free on the next check. Record the actual delay. |
| 11 | Turn Wi-Fi off, relaunch while Pro (repeat 4 on a fresh code). | Stays Pro ("not verified recently" only after 24 h); never downgrades offline. |
| 12 | Paddle's 3-D Secure test card (`4000 0038 0000 0446`, check Paddle's current test-card list) | Challenge page appears, purchase completes. |

Record results (date, build, pass/fail, delays) in `docs/launch/release/sandbox-test.md`.

## 6. Website purchase without the app (optional, Website lane)

A Web Purchase Link without an app user ID is a 404, so the pricing page cannot link to checkout directly.
Recommended for launch: **"Start the 14-day trial" downloads the app; buying happens in Settings › License**
(already the site's copy). If the owner wants a "Buy Founder now" button on the site, the page can mint a code
itself (no cookies, no storage, no server), and the buyer pastes it into the app later:

```html
<!-- /buy/ : the code is shown before checkout and again on /thanks/ (RevenueCat passes ?app_user_id=). -->
<script>
  const code = "mc_" + crypto.randomUUID();           // same format as LicenseRecord.makeAppUserID()
  document.querySelector("#license-code").textContent = code;
  document.querySelector("#buy").href =
    "https://pay.rev.cat/PRODUCTION_TOKEN/" + encodeURIComponent(code) + "?package_id=$rc_lifetime";
</script>
```
`/thanks/` reads `app_user_id` from the query string, shows it big with a Copy button and "Open MergeCue › Settings ›
License › paste this code". Paddle's receipt does not contain the code, so support recovers lost codes via
RevenueCat › Customers (search by the buyer's e-mail or the Paddle `txn_` ID) and e-mails it back.

## 7. Fallback: Paddle live not approved by Mon 2027-01-04

Ship 1.0.0 **free** and turn Pro on in 1.1:
- **Code: nothing.** Write `launch = free` in `mergecue-web/config/site.local.conf`; `scripts/release.sh` then leaves the licensing keys
  out, whatever `config/release.local.xcconfig` holds (D142): licensing is off, no
  network call to RevenueCat, Settings › License hidden, every feature open (`LicenseState.licensingOff`).
  `scripts/release-verify.sh` prints "licensing: OFF" so it can't happen by accident in the other direction.
- When 1.1 turns licensing on, every existing user's 14-day trial starts at their first launch of 1.1 (the record is
  only created when licensing is configured), so early users are not cut off on day one.
- **Pricing section copy** (Website lane; no em dashes):
  - Heading: "Free while we launch."
  - Body: "MergeCue 1.0 is free, with every feature. Pro arrives in an update in January: $6 a month or $48 a year,
    with a 14-day trial. Founder lifetime licenses ($99 once) open the same day, for the first 30 days."
  - One primary button "Download for Mac", no checkout links. Keep Terms/Refund/Privacy pages live (Paddle reviews
    them anyway).
- Release notes line: "Free during launch. Pro and the Founder license arrive in an update."
- Keep the Paddle application going; when approved, do section 5, then a 1.1.0 release with keys.

## 8. Gaps found in the code (filed in BACKLOG "Next: app")

- **P1 (must, before a paid build).** Keys can only be set by editing tracked `App/Info.plist`. Change
  `MCLicensingRCPublicKey` to `$(MC_LICENSING_RC_PUBLIC_KEY)`, `MCLicensingCheckoutURL` to
  `$(MC_LICENSING_CHECKOUT_URL)`, add `MCUpdateFeedURL` = `$(MC_UPDATE_FEED_URL)` (see `updates.md`); in
  `project.yml` add the three settings to `settings.base` (licensing ones empty, feed
  `https:/$()/mergecue.app/version.json`); in `scripts/build-app.sh` pass `-xcconfig "$XCCONFIG"` when the `XCCONFIG`
  env var names an existing file; add `/config/*.local.xcconfig` to `.gitignore`. Test: an app built without the file
  has licensing off (existing `fromInfoDictionary` test covers the empty/`$(` cases; add one for an
  `https:/$()/…`-expanded value).
- **P2 (must).** After Buy Pro, nothing checks until "I've Paid" or the 24 h timer. Record `checkoutOpenedAt` when
  `buyPro()` runs; while it is under 30 minutes old and the license is not paid Pro, call `refreshLicense()` on
  `NSApplication.didBecomeActiveNotification`, on popover open, and every 20 s (stop on Pro or after 30 min). Banner
  on success: "Pro is active. Thank you!" Optional: register URL scheme `mergecue` (Info.plist `CFBundleURLTypes`) and
  handle only `mergecue://license/refresh` (no parameters read) so `/thanks/` can offer "Open MergeCue".
- **P3 (should).** No way to manage or cancel. Parse `subscriber.management_url` (RevenueCat fills it with a Paddle
  customer-portal URL when the API key has *Customer portal sessions (Write)*); accept https only; show
  **Manage Subscription…** (secondary button) in Settings › License for paid Pro with an `expiresAt`; when absent,
  open `https://paddle.net` (Paddle's buyer self-service: find the order, cancel, refund; the Legal lane's refund page already points there). Store it in the license record's last answer (not secret).
- **P5 (post-launch).** Mirror the trial start as a subscriber attribute (`POST /v1/subscribers/{id}/attributes`,
  public key) so deleting the Keychain item doesn't restart the trial (D96 note).
- **P6 (only if sandbox step 5 fails).** "Restore with order number": paste the Paddle `txn_…`/`sub_…` ID, app calls
  `POST /v1/receipts` with `X-Platform: paddle`, `fetch_token`, `app_user_id`, public key (documented manual import).

## Sources
- RevenueCat Paddle integration: https://www.revenuecat.com/docs/web/integrations/paddle
- RevenueCat Web Purchase Links: https://www.revenuecat.com/docs/web/web-billing/web-purchase-links
- RevenueCat Paddle app-to-web guide: https://www.revenuecat.com/docs/web/guides/paddle-app-to-web
- Paddle's RevenueCat page: https://developer.paddle.com/integrations/revenuecat
- Paddle domain approval: https://www.paddle.com/help/start/account-verification/what-is-domain-approval
- Paddle hosted checkouts are limited to approved mobile app companies on live accounts (why we use pay.rev.cat):
  https://developer.paddle.com/paddle-js/about/hosted-checkout
- Community report of purchases landing on the wrong app user ID (why sandbox step 5 matters):
  https://community.revenuecat.com/third-party-integrations-53/paddle-web-purchase-link-not-assigning-purchase-to-correct-app-user-id-7088
