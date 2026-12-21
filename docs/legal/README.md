# MergeCue legal pack

Drafted by the Legal lane on 2026-12-21 for the public launch on 2026-12-27. **Not legal advice.** These drafts were
written by an AI agent from the product's actual code and from Paddle's published seller requirements, not by a
lawyer. Have them reviewed (section 4) before or soon after launch, and at the latest before paid marketing.

## 1. What lives where

| File | What it covers |
| --- | --- |
| `website/legal/index.html` | Legal hub: links to every page, company details block, the Paddle merchant-of-record sentence. |
| `website/legal/privacy.html` | Privacy policy. On-device data (table), every network connection the app makes (table), the personal data we receive with purpose, legal basis and retention (table), recipients (Paddle, RevenueCat, host, email provider), cookies (none), international transfers, GDPR / UK GDPR / LGPD / CCPA rights, security, children, changes, contact. |
| `website/legal/terms.html` | Terms of service: contracting party, Paddle as reseller and merchant of record, plans (Free, 14-day trial, Pro subscription, Founder), renewals and price changes, cancellation, acceptable use, third-party services, coding agents and their output, IP, availability, suspension and termination, disclaimer, liability cap, governing law, export and sanctions, changes, contact. |
| `website/legal/refund.html` | Refund policy: 30 days from any payment (first, renewal, Founder), no reason needed, how to ask (paddle.net or us), what happens after, EU/UK 14-day withdrawal and Brazil CDC art. 49 7-day right, chargebacks. |
| `website/legal/eula.html` | License to the app: Free, trial, Pro (one named person, any of their Macs), restrictions, how license checks work (exact data sent, 7-day offline grace), Founder license continuity, updates, open-source components, third-party services, termination, warranty and liability by reference to the terms. |
| `website/legal/acknowledgements.html` | Open-source notices with full license texts (verbatim from `.build/checkouts`), trademarks. |
| `website/legal/legal.css` | Small additions to `styles.css` (placeholder highlight, legal nav pills, summary box, license text blocks). |
| `website/privacy.html` | **Now a redirect** (meta refresh, `noindex`, canonical) to `legal/privacy.html`, so the existing links in `index.html` keep working. One source of truth. |
| `docs/legal/app-notices.md` | Spec for the App lane: About window, Settings › License consent line, Privacy links, bundled notices, Help menu. |
| `docs/legal/THIRD-PARTY-NOTICES.txt` | Plain-text notices for the app bundle. Regenerate with `python3 -I docs/legal/gen-notices.py` after `swift build`. |

Every page is static, uses `../styles.css` plus `legal.css`, makes no external requests (verified in the browser's
network log: only same-origin HTML, CSS and the icon), has a "Summary in plain words" box at the top, and contains no
em dash. Checked at 1280 px (headless Chrome, dark) and 375 px (built-in browser, mobile preset, no horizontal
overflow on any page) and in light mode.

## 2. Placeholders the owner must fill

Placeholders are visible on the pages as highlighted `[LIKE THIS]` chips, so nothing ships unnoticed. Find them all:

```sh
grep -rnoE '\[[A-Z][A-Z0-9 ,.:/()-]*\]' website/legal docs/legal/app-notices.md | sort | uniq -c
grep -rn 'example.com' website/legal website/privacy.html
```

| Placeholder | Where | What to put |
| --- | --- | --- |
| `[COMPANY LEGAL NAME]` | all pages, footer | The exact legal name on the Paddle account. Paddle rejects domains whose terms use only the product name. If you sell as an individual (no CNPJ), Paddle requires your personal legal name here; that is your decision (the agents never write it). |
| `[CNPJ]` | privacy, terms, EULA, hub | Company registration number. If selling as an individual, remove the "registered in Brazil under" phrase rather than publishing a CPF. |
| `[ADDRESS]` | all pages | Registered business address (Paddle and GDPR require a contact address for the controller). A virtual office or registered agent address is common for home businesses. |
| `[SUPPORT EMAIL]` | all pages (`mailto:support@example.com` behind it) | The support address. Replace both the visible text and the `mailto:` target. |
| `[PRIVACY EMAIL]` | privacy, hub (`mailto:privacy@example.com`) | Can be the same as support. It is also the LGPD data-subject channel. |
| `[EFFECTIVE DATE]` | top of every page | The publication date, e.g. "27 December 2026". |
| `[DOMAIN]` | privacy (update check row), terms §1 | e.g. `mergecue.app`. |
| `https://example.com` | `<link rel="canonical">` and `og:` tags | The site URL; same placeholder `website/rename.sh` swaps (see section 6, that script does not cover `legal/` yet). |
| `[CITY, STATE]` | terms §14 | Courts of the seller's domicile, e.g. "São Paulo, SP". |
| `[HOSTING PROVIDER]` | privacy §5 | e.g. Cloudflare Pages, Netlify, GitHub Pages. |
| `[HOST LOG RETENTION]` | privacy §4 | From the host's docs, e.g. "30 days". |
| `[EMAIL PROVIDER]` | privacy §5 | e.g. Fastmail, Google Workspace, Zoho. |
| `[CONFIRM WITH ACCOUNTANT]` | privacy §4 | How long purchase records are kept (Brazil: generally 5 years). Remove the chip once confirmed. |
| `[OWNER: CONFIRM THIS COMMITMENT]` | EULA §5 | Founder license continuity promise (see decision 3.4). Remove the chip once decided. |
| `<!-- UPDATE_CHECK -->` row | privacy §3 | Keep the row once "Check for Updates" (B11) ships; delete it if it doesn't ship at launch. |
| `<!-- EU_REPRESENTATIVE -->` | privacy §1 | Only if a lawyer advises appointing a GDPR Art. 27 representative. |
| `NSHumanReadableCopyright` | app, see `app-notices.md` | Same legal name. |

## 3. Decisions I recommend (owner to confirm)

1. **Refund window: 30 days from any payment, no questions asked**, including renewals and the Founder license.
   Paddle's seller handbook asks for at least 30 days; its developer guidance accepts 14 to 90. 30 passes either
   reading, covers the EU/UK 14-day withdrawal right and Brazil's 7-day CDC right without needing a waiver flow,
   and costs little for a $6/month product. 14 days would match the trial length but risks rejection.
2. **Governing law: Brazil, courts of the seller's city**, with an explicit carve-out that consumers keep the
   mandatory protections of their country and may sue at home. This is what EU (Rome I art. 6, Brussels I bis)
   and Brazilian consumer law would impose anyway, so promising it avoids an unenforceable clause.
3. **Pro is a named-user license** (one person, any Macs they use; companies buy one per person). This matches the
   license-code design (the code can be pasted on several Macs, no device count is enforced).
4. **Founder license continuity**: if the license service or the product is discontinued, make reasonable efforts
   to ship an update that unlocks Pro for Founder holders. Today a verified Pro falls back after 7 days offline
   (`LicenseService.evaluate`), so without this promise "lifetime" could end if RevenueCat goes away. Recommended,
   since "lifetime" sales attract complaints otherwise. Alternatively remove the sentence and define lifetime as
   "for as long as we offer MergeCue Pro".
5. **Price changes on subscriptions: 30 days' notice**, cancel any time. Removal of a core Pro feature mid-period:
   pro-rata refund.
6. **Liability cap**: the amount paid in the last 12 months, or US$50 for free users, with the usual consumer and
   gross-negligence carve-outs.
7. **Age**: not directed at under-16s (covers GDPR's highest digital-consent age and LGPD's child/adolescent rules).

## 4. What a lawyer should review (honest list)

I am not a lawyer. These are the points where I made a judgment call or the law is unsettled:

1. **Seller identity and the Paddle contract.** Whether to sell as an individual or a company (CNPJ, e.g. ME/LTDA
   or MEI if the activity code allows software licensing), and how that interacts with Paddle's payout and tax
   forms (W-8BEN or W-8BEN-E) and Brazilian income tax on Paddle payouts (export of services, câmbio).
2. **GDPR Art. 27 EU representative / UK representative.** As a non-EU controller selling to EU residents we may need
   one unless processing is "occasional" and low risk. The data is minimal (email, country, order), but sales are
   continuous. Get a view; services cost roughly €100-300/year.
3. **Controller vs processor roles** stated in the privacy policy: Paddle as independent controller, RevenueCat as our
   processor (sign RevenueCat's DPA in its dashboard, and Paddle's DPA if offered for the seller side).
4. **International transfers** wording: EU→Brazil relies on the Commission's adequacy decision (Implementing Decision
   (EU) 2026/179, adopted January 2026); UK and Brazil→US transfers rely on providers' SCCs / ANPD clauses (ANPD
   Resolution 19/2024). Confirm the UK position for Brazil.
5. **LGPD**: small-agent regime (ANPD Resolution 2/2022) exempts appointing an encarregado (DPO) but requires a
   communication channel, which `[PRIVACY EMAIL]` is. Confirm eligibility.
6. **Liability cap and disclaimer enforceability** for consumers in the EU, UK and Brazil (CDC art. 25 and 51 void
   clauses that exclude supplier liability for consumers). The drafts carve out consumer rights, but wording matters.
7. **Retention periods**: purchase records (tax law), support email (24 months chosen), RevenueCat retention.
8. **Auto-renewal law** (US state laws such as California's, EU): Paddle's checkout handles most disclosures and the
   cancel flow; confirm the in-app consent line in `app-notices.md` plus Paddle's checkout are enough.
9. **Trademarks**: the "MergeCue" name has no formal USPTO/EUIPO/INPI search yet (owner-only backlog item).
10. **Agent output clause** (terms §8): adequate allocation of responsibility for AI-generated code and replies.

## 5. Paddle domain-approval checklist, mapped

Sources: Paddle help "What is domain approval", Paddle's seller-policy guidance (developer.paddle.com
`draft-seller-policies`), the Paddle seller handbook. Re-check Paddle's current list at signup.

| Paddle requirement | Where it is satisfied | Status |
| --- | --- | --- |
| Live site on the approved domain, HTTPS | Owner publishes the site | **Owner** |
| Clear description of the product | `index.html` (hero, features) | Website lane, done |
| Pricing details or a pricing page | `index.html#pricing` | Website lane; must show final prices and plans |
| Key features included with the purchase | `index.html#pricing`, terms §3 | Done |
| Terms and Conditions reachable from site navigation | `legal/terms.html` | Page done. **Footer link missing in `index.html`** (Website lane, section 6) |
| Refund policy reachable from navigation | `legal/refund.html` | Page done. **Footer link missing** |
| Privacy policy reachable from navigation | `legal/privacy.html` (footer `privacy.html` redirects) | Done; better to link `legal/privacy.html` directly |
| Legal name in the Terms (and Privacy notice), matching the Paddle account | terms §1, privacy §1, every footer | `[COMPANY LEGAL NAME]` **Owner** |
| Merchant of Record wording: "Our order process is conducted by our online reseller Paddle.com. Paddle.com is the Merchant of Record for all our orders." (plus "Paddle provides all customer service inquiries and handles returns.") | terms summary and §2, refund §1, hub, every footer (short form) | Done |
| Terms: user contracts with the seller; continued use means acceptance | terms §1 | Done |
| Terms: prohibitions (unlawful use, fraud/spam, IP infringement, security interference) | terms §6 | Done |
| Terms: seller owns the service and its IP | terms §9 | Done |
| Terms: no guarantee of uninterrupted or error-free service | terms §10 | Done |
| Terms: payment and subscription terms (renewal, cancellation, fees, taxes, frequency) or reference to Paddle's buyer terms | terms §2-§4 (both) | Done |
| Terms: suspension/termination for breach, non-payment, fraud/security, repeated violations | terms §11 | Done |
| Terms: contact method | terms §17 | `[SUPPORT EMAIL]` **Owner** |
| AI category additions (user responsible for prompts/outputs, accuracy disclaimer, human oversight) | terms §8 | Done (MergeCue runs no model, but hands work to agents; included to be safe) |
| Refund window between 14 and 90 days (handbook: at least 30), no "all sales final" | refund §2 (30 days) | Done |
| Refund: how to request (paddle.net) | refund §3 | Done |
| Buyer accepts terms and refund policy before purchase | Paddle checkout + consent line next to Buy Pro (app, `app-notices.md` §4) + **pricing section line** (Website lane, section 6) | Pending App and Website lanes |
| Privacy: legal name and registered address, privacy contact | privacy §1, §12 | Placeholders **Owner** |
| Privacy: controller status | privacy §1 | Done |
| Privacy: categories, purposes, legal bases | privacy §4 | Done |
| Privacy: recipients, Paddle named | privacy §5 | Done |
| Privacy: retention | privacy §4 | Done (two confirmations pending) |
| Privacy: user rights; full GDPR set incl. complaint and one-month response | privacy §8 | Done |
| Privacy: security commitment | privacy §9 | Done |
| Privacy: cookie notice if cookies are used | privacy §6 (none used) | Done |
| Privacy: international transfer safeguards | privacy §7 | Done |
| Pages public, no login, return 200 | Static files | Verified locally (all 200) |
| Domain only sells products sold through Paddle; product complies with Paddle AUP | Developer tool, no restricted category | OK |

## 6. Follow-ups for other lanes (I did not edit their files)

**Website lane (`index.html`, `styles.css`, `rename.sh`):**
- Footer: replace the single privacy link with
  `Privacy` → `legal/privacy.html`, `Terms` → `legal/terms.html`, `Refunds` → `legal/refund.html`,
  `License` → `legal/eula.html`, `Legal` → `legal/`, and add the line
  "Orders are processed by our reseller Paddle.com, the merchant of record."
- Pricing section, under the buy buttons: "Payments are handled by Paddle.com, our reseller and merchant of record.
  By buying you agree to the <a href=legal/terms.html>Terms</a> and the <a href=legal/eula.html>License
  Agreement</a>. Full refund within 30 days (<a href=legal/refund.html>Refund policy</a>)."
- **Factual fix** in the "What leaves your Mac" table (`index.html` around line 508): the row "Our payment and license
  provider / Your license key and the minimum device details needed to validate it / When you activate or renew Pro"
  is not what the code does. Correct text: **To:** "RevenueCat, our license service". **What:** "A random license code
  made on your Mac, and nothing else about you". **When:** "At launch, about once a day, and when you press I've Paid".
  Same fix in the FAQ answer around line 648 ("to our payment and license provider" → "to our license service").
  No device details are sent (`RevenueCatEntitlementClient.request`).
- `rename.sh` only rewrites `index.html`, `privacy.html` and `README.md`; add `legal/*.html` so the name and
  `https://example.com` are swapped there too.
- Link `privacy.html` users directly to `legal/privacy.html` once the footer changes (the redirect stays for old links).

**App lane:** everything in `docs/legal/app-notices.md`.

**Release lane:** the Paddle product names and prices must match the pricing page and terms §3 (Pro monthly, Pro
yearly, Founder lifetime). The checkout is the RevenueCat Web Purchase Link backed by Paddle, opened in the browser,
so the website itself stays cookie-free.

## 7. Facts verified in code (2026-12-21) that the pages rely on

- Tokens only in the Keychain; database in `~/Library/Application Support/MergeCue/`; logs in
  `~/Library/Logs/MergeCue/` (`MergeCuePaths`); avatar cache in `~/Library/Caches/<bundle id>/Avatars`, 25 MB cap,
  any https URL the provider returns (`AvatarImageStore`).
- No analytics, telemetry or crash-reporting code or dependency in `Sources/` (only "No telemetry" copy strings).
- Network hosts in shipping code: the three providers' APIs, avatar URLs they return, and `api.revenuecat.com`.
- License check: `GET {base}/subscribers/{app_user_id}` with the RevenueCat **public** key; app user ID is
  `mc_` + random UUID stored in the Keychain (service `dev.mergecue.license`) with trial start and last answer; checked
  at launch, when due every 24 h (hourly timer + on wake), on "I've Paid" and when a code is pasted; 7-day offline
  grace; network failures never downgrade (`MergeCueLicensing`, D96, D104). Licensing is off unless Info.plist has
  the key and checkout URL.
- MCP server: stdio to the agent, Unix socket to the app, no network port.
- GitHub CLI import runs `gh auth token` once on explicit user action. Skills (D106, in progress) read
  `~/.claude/skills`, `~/.agents/skills`, `$CODEX_HOME/skills` and checkout skill folders only for allowed scopes and
  write only a reviewed `SKILL.md`.
- History pruned after 90 days; Export Database (no tokens) and Reset Local Data in Settings.
- Linked open-source code: MCP swift-sdk 0.12.1, swift-system 1.8.1, swift-log 1.15.1, eventsource 1.5.1
  (swift-nio, swift-atomics, swift-collections are resolved but not linked: no NIO symbols in `mergecue-mcp`).
  Simple Icons path data (CC0) for brand marks (`Design/THIRD-PARTY-MARKS.md`).
- "Check for Updates" (version JSON on the website) is **not implemented yet** (backlog B11); the privacy row is
  marked to confirm.

## 8. Research notes and sources

- Paddle domain approval requirements: https://www.paddle.com/help/start/account-verification/what-is-domain-approval
- Paddle seller-policy guidance (MoR wording, 14-90 day refunds, privacy contents):
  https://developer.paddle.com/embedded-billing-partner-skills/.well-known/skills/draft-seller-policies/SKILL.md
- Paddle seller handbook (30-day minimum guidance): https://www.paddle.com/seller-guides/seller-handbook
- Paddle buyer terms (14-day withdrawal, immediate-supply consent, supplier licenses the product):
  https://www.paddle.com/legal/invoiced-consumer-terms ; refund policy: https://www.paddle.com/legal/refund-policy
- EU-Brazil adequacy: Implementing Decision (EU) 2026/179, https://eur-lex.europa.eu/eli/dec_impl/2026/179/oj ;
  Brazil's reciprocal Resolution CD/ANPD 32/2026.
- RevenueCat DPA and subprocessors: https://www.revenuecat.com/dpa , https://www.revenuecat.com/subprocessors
- CCPA/CPRA: applies to for-profit businesses above about $26M in annual revenue (inflation-adjusted), or handling 100,000+
  consumers' data, or earning half their revenue from selling or sharing data; MergeCue is far below, but the policy states the no-sale/no-share position anyway.
- EU ODR platform: discontinued in July 2025 (Regulation (EU) 2024/3228), so no ODR link is included.
- Export: the app uses only macOS-provided encryption (HTTPS, Keychain); mass-market software; the seller is in
  Brazil. Paddle screens sanctioned countries at checkout.
