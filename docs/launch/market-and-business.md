# MergeCue: market, business model and launch plan

Prepared 2026-12-21 by the CEO/strategy agent. Decision-ready: every section ends with a recommendation.
Sources are linked inline; aggregator figures are marked as such. Reddit and X could not be fetched from this
environment (crawler blocked), so pain evidence comes from GitHub Community, Atlassian Community/Jira, Hacker News,
vendor changelogs and published industry reports. Nothing was bought, registered or published.

---

## 0. Executive summary

- **The market moved toward us in 2026, and so did the giants.** GitHub shipped a PR inbox (GA July 2026), the Codex
  app shipped a cross-repo PR inbox with "Fix" on failing checks, Claude Code desktop monitors CI on PRs it opened, and
  Claude Code's `/autofix-pr` fixes CI and review comments in the cloud. **All of them are GitHub-first.** Codex has
  GitLab in preview and no Bitbucket; Claude autofix is GitHub-only; GitHub's inbox is GitHub-only by definition.
- **MergeCue's defensible wedge is the combination nobody else ships:** one native menu bar inbox across
  **GitHub + GitLab + Bitbucket Cloud**, handing work to **whichever agent the developer already pays for**, locally,
  with approval-gated writes. Bitbucket and multi-account users are the most underserved segment.
- **Closest direct competitor: PullYard** (free, MIT, macOS/Windows/Linux, GitHub/GitLab/Bitbucket, "Fix with agent"
  for Claude Code only). It proves demand and sets a free baseline: MergeCue must win on menu-bar ambience, agent
  choice (MCP, any agent), the task/approval loop and polish, not on "it exists".
- **Pricing:** freemium. Free = 1 account + inbox + copy-prompt handoff. **Pro $6/month or $48/year**, 14-day
  no-card trial, plus a time-boxed **Founder lifetime $99** at launch. No team plan in V1.
- **Payments:** **RevenueCat as the entitlement layer + Paddle as merchant of record**, called from the app over plain
  HTTPS (no SDK, so no new dependency). RevenueCat alone is not a merchant of record and leaves a solo Brazilian
  seller with global tax liability; Stripe Managed Payments and Polar exclude Brazil-based sellers; Lemon Squeezy is
  shutting down. Fallback if Paddle onboarding stalls: Gumroad license keys.
- **Analytics:** Mixpanel via its HTTP API, **opt-in, off by default**, 12 anonymous events, never any identifier
  that ties to code, repos, people or tokens.
- **Name:** keep **MergeCue**. No product, company or trademark conflict found. `mergecue.com` is registered by an
  unknown party (2026-06-30, parked); `mergecue.app` and `mergecue.dev` are free. Run a formal USPTO/EUIPO/INPI search
  before paid marketing.

---

## 1. Competitive landscape

### 1.1 The big platform players (free or bundled; the real threat)

| Product | What it does | Price | Platform | Gap vs MergeCue |
| --- | --- | --- | --- | --- |
| **GitHub pull requests dashboard** ([GA changelog, 2026-07-09](https://github.blog/changelog/2026-07-09-new-pull-requests-dashboard-is-now-generally-available)) | Inbox sections: review requests, PRs that need fixing (CI failures, new comments), ready to merge; saved views; agent-authored PRs filterable. | Free | Web | GitHub only. A browser tab, not ambient; no notifications of its own; no handoff to a non-Copilot agent; no Bitbucket/GitLab. |
| **Codex app Code Review** ([docs](https://learn.chatgpt.com/docs/code-review.md?surface=app), [launch post](https://openai.com/index/codex-for-almost-everything/)) | Personal inbox of GitHub PRs across repos (assigned to me / my team / authored), checks with a **Fix** button that attaches failing checks to a chat, AI review drafts posted only on submit, "address this feedback" as author. | Included with ChatGPT plans | Desktop app | **Locked to Codex.** GitHub GA, **GitLab preview**, **no Bitbucket**. Not a menu bar app. This is the product the owner referenced; MergeCue is "that, for any agent and any forge". |
| **Claude Code desktop + `/autofix-pr`** ([desktop docs](https://code.claude.com/docs/en/desktop.md), [preview/review/merge post](https://claude.com/resources/articles/preview-review-and-merge-with-claude-code), [autofix write-up](https://wmedia.es/en/tips/claude-code-autofix-pr-fix-failing-ci)) | Monitors CI on PRs a session opened; cloud auto-fix watches a PR and pushes fixes for CI failures and clear review comments. | Included with Claude plans | Desktop / cloud | Session-scoped (only PRs Claude opened), **GitHub only** (requires the Claude GitHub App), no inbox of review requests from teammates, no GitLab/Bitbucket. |
| **Graphite** ([pricing](https://graphite.com/pricing)) | Stacked PRs, PR inbox ("email client for PRs"), AI review, merge queue. Owned by Cursor since Dec 2025 ([TechCrunch](https://techcrunch.com/2025/12/19/cursor-continues-acquisition-spree-with-graphite-deal)). | Hobby free (personal repos), Starter $20, Team $40 per user/month (annual) | Web, CLI, VS Code | GitHub only; team tool bought by orgs; no native Mac app; needs org repos on paid plans. |
| **Linear Reviews** ([Linear Diffs](https://linear.app/changelog/2026-05-27-linear-diffs), [stacked PRs](https://linear.app/changelog/2026-10-08-stacked-pull-requests)) | Review requests in the Linear inbox, diffs, guided reviews, team review sections. | Part of Linear plans | Web/desktop/mobile | Only for teams on Linear; GitHub-centric; no agent handoff to local agents. |
| **GitHub Copilot code review** ([billing change](https://github.blog/changelog/2026-04-27-github-copilot-code-review-will-start-consuming-github-actions-minutes-on-june-1-2026/)) | AI reviewer on PRs. | Usage-based AI credits + Actions minutes since June 2026 | Web | A reviewer, not an inbox; complements MergeCue (its comments become MergeCue tasks). |
| **Atlassian Code Reviewer (ex Rovo Dev)** ([credits doc](https://support.atlassian.com/rovo/docs/how-code-reviewer-uses-rovo-credits/)) | AI review on Bitbucket PRs, billed in Rovo credits from 2026-12-03; needs a Jira site. | Rovo credits | Web | A reviewer, Atlassian-only; no local agent loop. |

### 1.2 AI code review bots (complements, also price anchors)

| Product | Price | Note |
| --- | --- | --- |
| **CodeRabbit** ([docs](https://docs.coderabbit.ai/management/plans), [aggregator](https://www.augmentcode.com/guides/coderabbit-pricing-costs-limits)) | Aggregators: ~$24-30/dev/month entry; docs show different figures; agent minutes extra | Posts review comments; its comments are exactly what MergeCue routes to the user's agent. |
| **Greptile** ([pricing](https://www.greptile.com/pricing.md), [usagepricing note](https://www.usagepricing.com/blueprint/activity/greptile-2026-10-23-pro-seat-fee-dropped)) | Moved to $1 credits per review (Oct 2026, per aggregator) | Same: a comment source, not a competitor. |

These tools increase comment volume. Industry data says review, not writing, is now the bottleneck (section 2),
which is MergeCue's tailwind: **every AI reviewer creates more threads for someone to triage and hand off.**

### 1.3 Git clients (adjacent; set Mac price expectations)

| Product | What it does | Price | Gap |
| --- | --- | --- | --- |
| **GitButler** ([site](https://gitbutler.com)) | "Version control for your agents": parallel/virtual and stacked branches, unlimited undo, agent-friendly CLI. Its built-in Claude tab was announced ([blog](https://blog.gitbutler.com/agents-tab)) and later reported removed by a maintainer ([discussion](https://github.com/gitbutlerapp/gitbutler/discussions/13903)). | Free and open source per its site | Local branch management, not a review inbox. **Why its users want something lighter:** GitButler changes how you use git itself (workspace branch, virtual branches); people who just want "what needs me on my PRs, hand it to Claude" do not want to adopt a new VCS model. MergeCue sits on top of any workflow, including GitButler's (the plan already handles GitButler workspaces). |
| **Tower** ([pricing](https://www.git-tower.com/pricing)) | Full git GUI, PR support. | €59/yr Basic, €99/yr Pro, 30-day trial | Heavy client, no agent loop, no cross-provider inbox. |
| **Fork** ([site](https://fork.dev)) | Fast git GUI. | $59.99, free evaluation | Same. |
| **GitHub Desktop** | Basic git GUI. | Free | GitHub only, no review inbox. |
| **GitKraken / GitLens Launchpad** ([Launchpad docs](https://help.gitkraken.com/gitlens/gl-launchpad/), [pricing](https://www.gitkraken.com/pricing)) | PR "Launchpad" inside VS Code across GitHub, GitLab, Bitbucket (+ self-hosted), Pro tier required. | Paid per seat (prices not shown on page) | Lives inside VS Code; not ambient; no MCP task loop. The best multi-provider precedent, and proof people pay for a cross-forge PR list. |
| **Kaleidoscope** ([store](https://cloud.kaleidoscope.app/store)) | Diff/merge tool. | $8/month individual, $10/user/month team, 7-day trial | Price anchor for a single-purpose Mac dev tool. |

### 1.4 Menu bar PR apps (the "notifier" tier, cheap or free)

| Product | Providers | Price | Gap |
| --- | --- | --- | --- |
| **Gitify** ([repo](https://github.com/gitify-app/gitify)) | GitHub (+ Enterprise), multi-account | Free, MIT, Mac/Win/Linux | Notifications list only; no CI/thread context; no agent. |
| **Trailer** ([SourceForge](https://sourceforge.net/app/trailer/mac/)) | GitHub | Free, open source | PR tracker; no agent. |
| **PullBar Pro** ([App Store](https://apps.apple.com/us/app/pullbar-pro/id6462591649?mt=12)) | GitHub | ~$1.99 | GitHub only. |
| **Pulltodo** ([App Store](https://apps.apple.com/app/id1614217899)) | GitHub, GitLab, Bitbucket | Free + $1.99/month or $14.99/year | Closest on providers; to-do lists, ready-to-merge detection; **no agent handoff**. Shows multi-forge users pay, but at a low price. |
| **Pullwalla** ([App Store](https://apps.apple.com/us/app/id1447158795)) | GitHub, Bitbucket | Pro $3.99/month | Review/approve behind paywall; no agent. |
| **Source Notify** ([repo](https://github.com/SourceNotify/macOS-App)) | GitHub, GitLab, Bitbucket, self-hosted | Free (1 GitHub account) / ~€24.99 paid (README, likely dated) | Free tier gated on **number of accounts and providers**: the same lever we recommend. |
| **Git Glance, PRs MenuBar, Pull Request Pilot** ([App Store](https://apps.apple.com/app/git-glance/id6760653851), [PRs MenuBar](https://apps.apple.com/ch/app/prs-menubar/id6754046899?mt=12), [PR Pilot](https://apps.apple.com/fr/app/pull-request-pilot/id6760570544)) | GitHub/GitLab (Gitea) | Free | Notifiers. |

**Takeaway:** a pure notifier is a commodity priced at $0-15/year. MergeCue must be sold as the **agent loop**
(see, hand off, verify, approve), not as a notifier.

### 1.5 Apps that already connect review comments / CI to agents

| Product | What | Price | Gap vs MergeCue |
| --- | --- | --- | --- |
| **PullYard** ([repo](https://github.com/4bdulla/pullyard)) | Native review app; "Fix with agent" sends review comments to Claude Code in an isolated worktree, then replies to and resolves fixed threads; GitHub/GHES/GitLab/Bitbucket; menu bar badge; stacks. | **Free, MIT**, donations | **The most direct competitor.** Claude Code only (no MCP, no Codex/Cursor); a full review app rather than a menu bar inbox; Electron-class cross-platform. MergeCue's answer: native, menu-bar-first, any agent via MCP with truthful status, approval previews, rules. |
| **PRReviewBar** ([repo](https://github.com/dniklewicz/PRReviewBar)) | Menu bar GitHub review queue; "Review with Claude" opens Terminal running `/code-review`. | Free, MIT | GitHub only, `gh`-based, no task loop. |
| **hark** ([README](https://raw.githubusercontent.com/dukex/hark/HEAD/README.md)) | CLI that streams PR/CI events so Claude Code's Monitor wakes on each. | Free, OSS | CLI plumbing, no UI. |
| **orc**, **gtg** ([Show HN gtg](https://hn.svelte.dev/item/46656759)) | Agent feedback loops; "is this PR good to go" deterministic check. | Free, OSS | Developer plumbing; prove the pain. |
| **Claude/Codex skills** ([pr-review-fixer](https://skills.lc/4IRL/urls4irl/4irl-urls4irl-claude-skills-pr-review-fixer-skill-md), [subagent gist](https://gist.github.com/dfed/38189db88bce59599707ecdd9c5725d9)) | Prompts that read comments and fix them. | Free | No inbox, no notifications, no approval layer. |

**Landscape verdict.** Free GitHub-first tools are good enough for a GitHub-only user who lives in one agent.
MergeCue's paying customer is someone those tools leave out: **multi-forge (especially Bitbucket/GitLab at work),
multi-account, agent-agnostic, and wanting ambient awareness without a browser tab.** Lead every message with that.

---

## 2. The user's real pain and the ICP

### 2.1 Evidence

1. **Review is the bottleneck now.** LeadDev's 2026 report: 45% name review capacity as the biggest bottleneck;
   Faros telemetry: PR volume +98%, review time +91% on high-AI teams; LinearB: AI PRs wait 4.6x longer for a
   reviewer (figures as summarized by [DZone](https://dzone.com/articles/ai-code-review-bottlenecks),
   [The New Stack](https://thenewstack.io/ai-code-review-burnout/),
   [VentureBeat](https://venturebeat.com/technology/nearly-half-of-surveyed-engineers-and-leaders-say-the-ai-agents-that-write-their-code-also-review-it);
   secondhand, treat as directional). GitHub itself rebuilt its PR inbox because of it
   ([GitHub changelog](https://github.blog/changelog/2026-03-26-new-pull-requests-dashboard-is-in-public-preview/)).
2. **Notifications are both too noisy and miss what matters.** GitHub Community: team review requests notify
   everyone, "spammed with useless notifications or miss important notifications"
   ([#15747](https://github.com/orgs/community/discussions/15747), 118 upvotes, still open in 2026); review requests
   missing from notifications ([#189938](https://github.com/orgs/community/discussions/189938),
   [#173820](https://github.com/orgs/community/discussions/173820)).
3. **Bitbucket users have nothing.** Atlassian Community request for a Gitify-like Bitbucket desktop notifier, zero
   answers ([thread](https://community.atlassian.com/t5/Bitbucket-discussions/Request-Bitbucket-desktop-notifications-tool/td-p/1700205));
   "notifications are unusable" ([thread](https://community.atlassian.com/t5/Bitbucket-discussions/Bitbucket-Notifications-are-Unusable-in-their-Current-State/m-p/1662839));
   Jira: "you either get way too many, or essentially none" ([BCLOUD-10615](https://jira.atlassian.com/browse/BCLOUD-10615)).
4. **Handing comments and CI to agents is manual and unreliable.** HN: developers pipe review comments into Claude
   Code by hand and fight CLI gaps ("a nightmare to get right" for inline comments via API,
   [HN 45960789](https://news.ycombinator.com/item?id=45960789)); the gtg Show HN (45 points) lists agents polling CI
   in loops, missing actionable comments among bot noise and declaring victory with unresolved threads
   ([gtg](https://hn.svelte.dev/item/46656759)); a wave of DIY tools (hark, orc, PullYard, PRReviewBar, skills) shows
   people are building this themselves.
5. **Security worry is real.** The same HN thread warns PR comments are an attack vector for agents. MergeCue already
   treats comments/logs as untrusted data and never lets an agent publish: this is a selling point.

### 2.2 ICP (name it precisely)

**Primary: "the agent-forward IC on a Mac with more than one forge."** A senior or staff software engineer at a
20-500 person company, on macOS, who uses Claude Code or Codex CLI (or Cursor) daily, has **5-20 open PR
conversations a week**, and holds **two or more forge accounts** (typically work on **Bitbucket Cloud or GitLab** plus
personal/OSS on GitHub). Pays $5-10/month personally or expenses it. Hates browser tabs of notifications, distrusts
cloud agents with company code, will not switch VCS model.

**Secondary:** consultants and agency developers with several client orgs across providers (multi-account is
their daily pain and they expense tools easily). **Not the ICP for V1:** engineering managers wanting metrics, teams
wanting a shared queue (needs a backend), GitHub-only devs fully inside Codex or Claude desktop.

---

## 3. Differentiation: ranked features (revenue impact relative to effort)

Ranked by expected effect on trial-to-paid conversion and retention divided by effort. "Exists" notes what the
codebase already has (from `DECISIONS.md`).

| # | Feature | Why it makes money | Effort | Build notes |
| --- | --- | --- | --- | --- |
| 1 | **"Fix all feedback" on a PR: one task for every open thread + failing check, one approval sheet for all replies** | This is the "aha" demo and the GIF on the landing page: one click on a PR card, the agent addresses 6 comments and a red CI run, you approve 6 replies + resolves in one sheet. Nobody multi-forge does it. | M | D38 already lets one task cover several items of the same change request. Add: a PR-level **Fix all** action (card, popover row, PR detail) that attaches every unresolved, non-outdated thread where the user is author plus failing checks; MCP `submit_result` carries a per-thread outcome (`addressed` / `needs_human` / `declined` with reason); the approval screen lists each thread's proposed reply with checkboxes, sends approved replies and resolves in sequence with the existing fresh-state checks. Pro. |
| 2 | **Sign in with browser (OAuth device flow) for GitHub and GitLab** | Token creation is the biggest drop-off in onboarding; every trial that fails to connect is lost revenue. | M | GitHub device flow needs only a public client ID (no secret in the binary). GitLab.com OAuth with PKCE. Keep PAT path for Bitbucket (API token + email) and self-managed. README lists this as a current limitation. |
| 3 | **Bitbucket and GitLab verified live, then self-managed instances (GitLab self-managed, Bitbucket Data Center, GHES)** | Bitbucket/GitLab are the wedge; today both are fixture-verified only (README "Blocked by access"). A broken Bitbucket sync at launch kills the positioning. Self-managed support is what companies pay more for. | M (verify) / L (self-managed) | Get test accounts before launch (a free Bitbucket workspace and GitLab.com account suffice). Self-managed later behind Pro, after a design partner provides an instance. |
| 4 | **Auto-handoff rules that actually run the agent (opt-in)**: "when CI fails on my PR, start Claude Code/Codex headless in a worktree and bring me the result" | Matches Claude autofix and Codex "Fix", but for any forge and locally. Converts the app from "inbox" to "teammate". | L | Rules already create tasks; add an opt-in runner that launches the user's own CLI non-interactively (`claude -p`, `codex exec`) in the task worktree with the MCP server registered, with quiet hours, a per-day cap and a visible "running" state. Never push or post: result lands in Ready for approval. Respect each agent's terms; the user's own subscription/API usage, stated in the UI. |
| 5 | **Morning digest + aging** ("3 reviews waiting, oldest 26 h; 2 of your PRs red") as a local notification and a popover header; overdue badge on cards | Daily habit loop drives retention, which drives renewals. Low effort. | S | Local only, scheduled at a chosen time; age buckets on cards; snooze until tomorrow. No email, no server. |
| 6 | **Keyboard-first triage + global hotkey** (open popover, `j/k`, `e` done, `a` hand to agent, `s` snooze, `o` open in browser) | Power users evangelize keyboard tools (Superhuman/Linear effect); helps HN/PH reception. | S-M | Popover already exists; add a global shortcut setting and key handling with VoiceOver labels. |
| 7 | **Batch AI pre-review of review requests** (queue "Review with AI" for all PRs waiting on me; drafts land as pending comments to approve and post in one go) | Saves the reviewer side, the other half of the bottleneck. | M | D60/D72 exist for single PRs; add a queue and a batch-post approval sheet using the existing approve/reply capabilities. |

**Launch requirements that are not differentiators but block revenue:** in-app update check (Sparkle is excluded by
the no-dependency rule, so a small signed JSON appcast + notarized DMG download with signature check), licensing and
trial gate (section 5), privacy policy, terms/EULA, refund policy, support address, website.

**Weak ideas (be honest):**
- **Slack-free team review queue / team plan:** needs a shared backend, contradicts local-first, and GitHub/Linear/
  Graphite already own team review. Defer until 20+ paying users ask, then consider a thin relay.
- **Our own AI summaries or our own model:** commoditized (Copilot, CodeRabbit, Codex), adds API cost, breaks "bring
  your own agent". Skip.
- **Manager metrics dashboards (cycle time, DORA):** different buyer and sales motion (LinearB, Faros, Swarmia).
- **Windows/Linux port:** PullYard and Gitify cover it; native macOS is part of our identity. Not before
  product-market fit.
- **Mac App Store:** blocked by design (no sandbox: git worktrees, child processes, Unix socket; D6).
- **Merge button / push from the app:** low value vs risk; users merge on the provider. Keep it off.

---

## 4. Business model and pricing

### 4.1 Benchmarks

| Tool | Model | Price |
| --- | --- | --- |
| Raycast Pro ([pricing](https://www.raycast.com/pricing)) | Subscription | $10/month or $96/year |
| Kaleidoscope ([store](https://cloud.kaleidoscope.app/store)) | Subscription | $8/month; team $10/user/month |
| Tower ([pricing](https://www.git-tower.com/pricing)) | Subscription | €59-125/user/year, 30-day trial |
| Fork ([site](https://fork.dev)) | One-time | $59.99 |
| TablePlus ([pricing](https://tableplus.com/pricing)) | One-time + updates | $99 incl. 1 year updates, $59 renewal |
| CleanShot X ([pricing](https://cleanshot.com/pricing)) | One-time + updates / Pro sub | $35 + $19/year updates; Pro $10/user/month |
| Graphite ([pricing](https://graphite.com/pricing)) | Per seat | $20-40/user/month (annual) |
| CodeRabbit (aggregators) | Per seat | ~$24-30/dev/month |
| GitButler ([site](https://gitbutler.com)) | Free / OSS | $0 |
| Pulltodo / Pullwalla / Source Notify | Freemium | $14.99/yr; $3.99/mo; ~€25 |
| PullYard, Gitify, GitHub inbox, Codex inbox | Free / bundled | $0 |

### 4.2 Recommendation

- **Subscription, annual by default.** MergeCue depends on three provider APIs and two-plus agent CLIs that change
  monthly (this year alone: GitHub inbox, Copilot billing, Bitbucket app passwords deprecated, Codex review). Ongoing
  maintenance is the product; a subscription matches that cost. Developers accept subscriptions for tools that
  integrate with live services (Raycast, Kaleidoscope, Tower).
- **Free tier (forever):** 1 connected account (any provider), full inbox + menu bar + notifications, PR board,
  Without-MCP copy-prompt handoff, manual task status. Enough to love it and to tell a friend; not enough for the ICP.
- **Pro: $6/month or $48/year ($4/month).** Unlimited accounts and providers (the ICP's defining trait), MCP handoff
  with live task status, Fix all feedback (#1), rules and auto-handoff (#4), approval-gated replies/resolve/approve,
  prompt library, digest. Priced well under Raycast/Kaleidoscope and an order of magnitude under seat-priced review
  bots, but 3x the notifier tier because it does the work.
- **Founder lifetime: $99, launch window only (e.g. first 30 days or first 500).** Captures the anti-subscription Mac
  crowd and front-loads cash for a solo founder. Keep it time-boxed so it does not cannibalize recurring revenue.
- **Trial: 14 days of Pro, no card, no account,** starting at first launch; afterward the app drops to Free, it never
  locks the user out of their inbox. 14 days covers two sprint cycles of review traffic; 30 days (Tower) delays the
  decision without adding signal for a utility.
- **Gate on accounts and the agent loop, never on data correctness.** Do not degrade sync or hide notifications in
  Free: users who miss a review because of a paywall leave angry reviews.
- **Team plan:** not in V1. Revisit with a "Team Pro" bundle (central billing, $8/user/month, min 3 seats) only when
  companies ask to expense seats. It is a billing feature, not a backend feature.
- **Student/OSS maintainer discount:** 50% (Raycast does the same), handled with Paddle discount codes.

**Revenue sanity check:** at 4% trial-to-paid on 5,000 launch-quarter downloads and $48 ARPU, ~200 subs = ~$9.6k ARR
plus founder licenses. Meaningful income requires steady top-of-funnel (section 8), not just launch week.

---

## 5. Payments for a direct-download Mac app

### 5.1 Constraints

- Not sandboxed, so **no Mac App Store and no StoreKit** (D6).
- Solo developer, likely in **Brazil**: needs a **merchant of record (MoR)** so the provider collects and remits VAT/
  GST/US sales tax worldwide. Selling directly with Stripe means registering for VAT/OSS etc. personally.
- **Zero new Swift package dependencies:** everything must be plain HTTPS from the app.
- License/entitlement checks without running our own server.

### 5.2 Options

| Option | MoR? | Fees | Brazil-based seller | Licensing / entitlements | App integration | Verdict |
| --- | --- | --- | --- | --- | --- | --- |
| **RevenueCat Billing (Web Billing, Stripe-powered)** ([docs](https://revenuecat.com/docs/web/revenuecat-billing)) | **No.** The Arborist case moved off it to an MoR for this reason ([RevenueCat blog, 2026-07-20](https://www.revenuecat.com/blog/engineering/license-mac-app-merchant-of-record)) | RevenueCat free to $2.5k MTR then 1% ([pricing](https://revenuecat.com/pricing)) + Stripe | Stripe exists in Brazil, but you own global tax compliance | Entitlements, Web Purchase Links, Redemption Links | SDK or REST | **Not alone.** Tax liability is the problem. |
| **RevenueCat + Paddle** ([Paddle integration](https://www.revenuecat.com/docs/web/integrations/paddle.md)) | **Yes, Paddle** ("Paddle acts as the billing engine and merchant of record") | Paddle 5% + $0.50 ([pricing](https://www.paddle.com/pricing)) + RevenueCat 1% above $2.5k MTR | Brazil appears **not** on Paddle's unsupported-seller list per secondary sources ([founderpayouts](https://founderpayouts.com/provider/paddle/), [tagada](https://www.tagada.io/processors/paddle/supported-countries)); **confirm in Paddle signup** | RevenueCat entitlements from Paddle webhooks; Web Purchase Links accept an app user ID; Redemption Links listed as supported (one community thread says the toggle was missing for Paddle, [thread](https://community.revenuecat.com/general-questions-7/how-can-i-set-up-web-redemption-links-using-paddle-7106)) | `GET https://api.revenuecat.com/v1/subscribers/{app_user_id}` with the **public** key ([API v1](https://www.revenuecat.com/docs/api-v1/customers)); open the purchase link in the browser | **Recommended V1.** |
| **Paddle alone** | Yes | 5% + $0.50 | As above | Paddle Billing has no license keys; you need a webhook receiver and a store of entitlements (a server) | REST + your server | Good later, needs a backend. |
| **Stripe Managed Payments** ([docs](https://docs.stripe.com/managed-payments)) | Yes | Stripe fee + MoR fee | **Brazil-based businesses not eligible** ([Freemius](https://freemius.com/blog/stripe-merchant-of-record/), [Paddle](https://www.paddle.com/resources/stripe-managed-payments)); "35+ countries" ([Lemon Squeezy update](https://www.lemonsqueezy.com/blog/2026-update)) | No license keys | Needs RevenueCat or server | Revisit when Brazil is eligible. |
| **Lemon Squeezy** | Yes | 5% + $0.50 | n/a | Had a License API | Simple REST | **Dead end:** no new sign-ups, shutting down 2027-03-31 ([official](https://www.lemonsqueezy.com/blog/2026-update), [TechStartups](https://techstartups.com/2026/11/16/stripe-shuts-down-lemon-squeezy-just-two-years-after-acquisition-giving-businesses-until-march-2027-to-migrate)). |
| **Polar.sh** ([countries](https://polar.sh/docs/merchant-of-record/supported-countries), [license keys](https://polar.sh/docs/features/benefits/license-keys)) | Yes | ~4-5% + $0.40-0.50 (sources vary) | **Brazil not supported for payouts** | Good license-key API | REST | Excluded for a Brazil seller. |
| **Gumroad** ([fees](https://checkoutpage.com/blog/gumroad-fees), [license verify](https://dev.to/zsevic/license-key-verification-with-gumroad-api-58f9)) | Yes since 2025 (one competitor disputes it; verify) | 10% + $0.50 | Generally supported; minimum payout reportedly raised to $100 | License key per sale; `POST /v2/licenses/verify` | One REST call | **Fallback** if Paddle onboarding stalls. Double the fee, weaker subscription handling. |

### 5.3 Fair verdict on the owner's RevenueCat idea

RevenueCat **is viable outside the App Store**, and it is the right V1 entitlement layer: free until $2.5k/month,
dashboards, webhooks into Mixpanel later, and no server to run. What it is **not** is the payment processor or the
merchant of record. Use it **with Paddle**, not with RevenueCat Billing, and call its REST API instead of adding the
RevenueCat SDK (the project allows no new packages; the SDK's mac path also assumes StoreKit and does not supply web
purchase links for non-StoreKit apps, per the Arborist post).

### 5.4 V1 flow (small, no server)

1. First launch: generate a random **install/app user ID** (UUID, prefix `mc_`), store it in the Keychain. Trial
   start date stored locally (and mirrored as a RevenueCat subscriber attribute so reinstalling does not reset it).
2. **Buy Pro**: open the RevenueCat Web Purchase Link (Paddle checkout) in the default browser with the app user ID
   appended. Paddle shows prices in local currency, collects tax, emails the receipt.
3. Return via `mergecue://purchase-complete` (or the user clicks "I've paid") and the app calls
   `GET /v1/subscribers/{id}`; `entitlements.pro.expires_date` null or in the future = Pro. Cache the result with a
   timestamp; re-check every 24 h and on launch; **7-day grace period offline** so a dead network never downgrades a
   paying user mid-day.
4. **Move to another Mac:** Settings ▸ License shows a "license code" (the app user ID). Paste it on the new Mac to
   adopt it. That is the restore path without email lookup or a server. Allow up to 3 Macs on the honor system at
   first; count devices via a subscriber attribute if abuse appears.
5. Cancellation and refunds: Paddle's customer portal (link from Settings ▸ License).
6. Tamper resistance: deliberately light. The ICP is professionals; crackers are not our customers. Do not spend
   weeks on DRM.

**When to switch:** (a) RevenueCat fees pass ~$150/month (about $15k MTR), or you need seat-based team billing,
then move entitlement logic to a tiny Paddle-webhook server (Cloudflare Worker + D1) or keep RevenueCat if its
dashboards earn their fee; (b) Stripe Managed Payments opens to Brazil-based sellers and its all-in fee beats Paddle's
5% + $0.50; (c) Paddle rejects the account, then switch to Gumroad license keys the same week (the app-side code is
one REST call either way, so keep a `LicenseProvider` protocol with two implementations).

Before launch, confirm in writing with Paddle: seller onboarding from Brazil (CPF vs CNPJ), payout method (bank wire
or Payoneer), and that a developer tool with an MCP server passes their acceptable-use review (they review the
website, pricing page, terms and refund policy before approving).

---

## 6. Analytics (Mixpanel)

### 6.1 Developer expectations

Developers punish default-on telemetry. GitHub CLI turning on pseudonymous telemetry by default in April 2026 drew
a large backlash ([The Register](https://www.theregister.com/2026/04/22/github_opts_all_cli_users/),
[Techzine](https://www.techzine.eu/news/devops/140736/github-cli-now-collects-usage-data-by-default/)); Warp
retreated to optional telemetry ([Warp](https://warp.dev/blog/telemetry-now-optional-in-warp)); Homebrew shows a
notice before sending anything ([Homebrew](https://docs.brew.sh/Analytics)). MergeCue holds tokens to private code,
and its whole pitch is "local-first, no backend". A single privacy incident ends the product.

### 6.2 Recommendation

- **Opt-in, off by default.** One plain question in the setup assistant's last step ("Share anonymous usage counts
  to help improve MergeCue? You can see exactly what is sent."), toggle in Settings ▸ Privacy, and a **"Show what's
  sent"** log viewer. Expect a 15-35% opt-in rate; that is enough for funnel shape.
- **Transport:** Mixpanel's HTTP ingestion API (`/track`), plain `URLSession`, batched, no SDK (dependency rule).
  Send `ip: 0` on every event to disable geolocation ([Mixpanel geolocation docs](https://docs.mixpanel.com/docs/tracking-best-practices/geolocation)).
  Consider an EU-residency project if you market in the EU.
- **Identity:** `distinct_id` = a separate random analytics UUID, **not** the license/app user ID and not anything
  derived from the machine or the forge account. Reset on toggle-off. Revenue numbers come from RevenueCat/Paddle
  dashboards, not from joining them to behavior.
- **Super-properties only:** app version, macOS major version, CPU arch, mode (`live`/`demo`), plan (`free`/`trial`/
  `pro`/`founder`), days since install (bucketed).

### 6.3 Event set (12)

| Event | Properties (all enums or buckets) |
| --- | --- |
| `app_opened` (max once per day) | `launch_kind`: login_item / manual |
| `setup_step_completed` | `step`: welcome / accounts / repositories / agent / notifications / done |
| `account_connected` | `provider`: github / gitlab / bitbucket; `auth_method`: pat / gh_cli / oauth / api_token; `account_count_bucket` |
| `first_sync_completed` | `provider`; `open_pr_bucket`: 0 / 1-5 / 6-20 / 21+ |
| `inbox_viewed` (max once per hour) | `surface`: popover / window; `needs_you_bucket` |
| `task_created` | `type`: address_comment / investigate_ci / review / fix_all; `origin`: button / rule |
| `handoff_started` | `agent`: claude_code / codex / cursor / other; `channel`: mcp / copy_prompt / open_terminal / open_app |
| `task_claimed` | `time_to_claim_bucket`: <1m / 1-10m / 10-60m / 1h+ |
| `task_result_ready` | `outcome`: submitted / failed / stale |
| `remote_write_approved` | `kind`: reply / resolve / approve; `count_bucket` |
| `paywall_viewed` | `trigger`: second_account / mcp_handoff / rules / fix_all / settings |
| `purchase_started` | `plan`: monthly / yearly / founder |

### 6.4 Must never be sent

Tokens or any credential (even redacted); usernames, emails, display names, avatars; org/workspace/group/project/repo
names or IDs; hostnames of self-managed instances; PR/MR titles, numbers, URLs, branch names, commit SHAs; file
paths or names; comment, description, diff or CI log text; prompt text, custom instructions, agent output or task
summaries; local checkout paths; exact counts that could fingerprint a company (bucket everything); crash reports
containing paths or strings (if crash reporting is added later, strip to symbolicated frames only); the IP address
(`ip: 0`). Add a unit test that serializes every event and fails if any property value is not from an allow-listed
enum or bucket set, and run analytics payloads through `SecretRedactor` as a second guard.

---

## 7. Name check: "MergeCue"

| Check | Result |
| --- | --- |
| Web search for "MergeCue" / "Merge Cue" | Only this project's GitHub repo; a Java interface `MergeCue` in Crafter CMS core ([javadoc](https://javadoc.craftercms.org/4.6.0/core/org/craftercms/core/xml/mergers/impl/cues/MergeCue.html)); a Go function `MergeCue` for the CUE language ([pkg.go.dev](https://pkg.go.dev/github.com/hofstadter-io/structural)). These are code identifiers, not products or marks. Merge Cube/Merge Explorer (education AR) is a different name. |
| App stores | No "MergeCue" app found in search results. |
| Trademarks (web) | No MERGECUE mark in Justia/Trademark Elite results; nearby marks are "MERGE …" for unrelated goods ([Justia search](https://trademarks.justia.com/owners/merge-labs-inc-3063522)). A direct USPTO/EUIPO/INPI database query was not possible from this environment. |
| `mergecue.com` | **Registered** 2026-06-30 via Squarespace Domains, expires 2027-06-30, no website responds (RDAP, checked today). Owner unknown: **check whether you registered it.** If not, it is likely a parked/speculative registration. |
| `mergecue.app` / `mergecue.dev` / `mergecue.io` / `getmergecue.com` / `getmergecue.app` | **Available** (RDAP/whois "not found" today). |
| GitHub `mergecue` user/org | **Available** (GitHub API 404). |
| Similar names in the space | MergePilot and MergeMole (cited in PLAN.md) did not surface in search; Mergify, Merge.dev and many "Merge…" tools exist, so "MergeCue" is distinct but sits in a crowded prefix. Mild SEO overlap with the CUE config language. |

**Verdict: keep MergeCue.** No real conflict. Actions (owner, not done here): register `mergecue.app` (primary,
fits a Mac app) and `mergecue.dev` (redirect), claim the `mergecue` GitHub org and X/Bluesky handles, and run a
proper clearance search in USPTO (classes 9 and 42), EUIPO eSearch and **INPI Brasil** before paid marketing. If
`mergecue.com` is not yours, do not chase it; `.app` reads naturally for a Mac app. Backup only if clearance fails:
`prcue` (`.com` and `.app` both available today); other quick candidates checked (`reviewcue`, `mergebell`, `cuebar`,
`handoffhq`) are taken on `.com` and `.app`.

---

## 8. Go-to-market for launch week

### 8.1 Positioning

- **Category:** the PR inbox for the agent era.
- **One-liner:** *Every review, comment and red CI run across GitHub, GitLab and Bitbucket, one click from the coding
  agent you already use.*
- **Slogan (keep):** *PRs move forward. You stay in flow.*
- **Three proof points:** works with any agent (Claude Code, Codex, Cursor) via a local MCP server; GitHub, GitLab
  and Bitbucket in one menu bar; local-first (tokens in Keychain, no backend, nothing posted without your approval).
- **Against the giants, say it plainly:** "Codex and Claude watch GitHub PRs for their own agent. MergeCue watches
  all your forges for whichever agent you use."

### 8.2 Landing page (mergecue.app)

1. **Hero:** one-liner, slogan, `Download for macOS` (primary) + `See how it works` (secondary), a 20-second looping
   video of: menu bar badge, Fix all feedback, agent working, approve replies. Small line: "macOS 15+. Free tier.
   14-day Pro trial, no account."
2. **Logos strip of what it connects:** GitHub, GitLab, Bitbucket; Claude Code, Codex, Cursor (text, not trademarks
   implying endorsement).
3. **Pain → outcome, three cards:** "Never miss a review request" / "Hand comments and failing CI to your agent" /
   "Approve every reply before it posts".
4. **How it works:** 3 steps (connect, see what needs you, hand off and approve) with real screenshots (demo data,
   labeled).
5. **Privacy section:** local-first, Keychain, no backend, comments treated as untrusted data, telemetry opt-in.
   This is a feature for this audience; give it a full section.
6. **Comparison table:** MergeCue vs GitHub inbox vs Codex review vs a menu bar notifier (providers, agents,
   ambient, approval layer). Honest, no FUD.
7. **Pricing:** Free / Pro ($6 mo, $48 yr) / Founder lifetime $99 (launch only); FAQ (refunds, Macs per license,
   offline grace, what data leaves the Mac).
8. **FAQ + footer:** docs, changelog, privacy, terms, support email, GitHub (issues/roadmap).

### 8.3 Channels, in order

| Day | Channel | Notes |
| --- | --- | --- |
| T-14 to T-1 | Private beta of 20-50 ICP users (Claude Code and Codex Discords, Bitbucket-heavy friends, Atlassian Community thread asking for a Bitbucket notifier) | Collect 5 quotes and fix the top 3 bugs; verify Bitbucket/GitLab live. |
| Day 1 (Tue/Wed, ~8-9am ET) | **Show HN** | Title like "Show HN: MergeCue, a Mac menu bar inbox that hands PR feedback to your coding agent". First comment: why, architecture (local MCP over a Unix socket, untrusted-text handling), what is free, what is not. Founder answers every comment for 12 h. HN rewards technical honesty and local-first. |
| Day 1-3 | **r/ClaudeAI, r/ChatGPTCoding / Codex community, r/macapps** | Follow each sub's self-promo rules (r/macapps has a weekly/flair rule). Demo GIF, not a link dump. r/programming and r/ExperiencedDevs ban self-promotion: skip. |
| Day 2 or 3 | **Product Hunt** (separate day from HN) | Gallery from the landing video; maker comment; Founder lifetime as the PH offer. |
| Week 1 | **X / Bluesky / LinkedIn** dev audience; short clips per feature | Tag nothing you do not have permission to; no em dashes in copy. |
| Week 1 | **Directories:** official MCP registry, mcp.so-style lists, Homebrew Cask (`brew install --cask mergecue`), AlternativeTo (as alternative to Gitify, Trailer, PullYard) | Long-tail discovery. |
| Week 1-2 | **Newsletters:** Console.dev, TLDR, Changelog News, Pointer | Pitch the Bitbucket/GitLab + any-agent angle. |
| Ongoing | Content: "How we hand CI failures to Claude Code without letting it push", "Bitbucket PR notifications that don't flood your email" | SEO for the underserved Bitbucket/GitLab queries. |
| Later | **Setapp** as a second revenue channel | Fits a native Mac utility; revisit after launch metrics. |

### 8.4 Launch-readiness checklist (business side)

- [ ] Bitbucket Cloud and GitLab.com verified live (today fixture-only).
- [ ] Licensing + 14-day trial + paywall (section 5.4) and Paddle account approved.
- [ ] In-app update check + notarized DMG on the website.
- [ ] Opt-in analytics with the 12 events and the payload allow-list test.
- [ ] Domain, landing page, privacy policy, terms/EULA, refund policy (Paddle requires these), support email.
- [ ] Trademark clearance (USPTO/EUIPO/INPI) before paid ads.
- [ ] Demo video and screenshots from demo data, labeled as such.

---

## 9. Decisions for the owner (short list)

1. Approve pricing: Free / Pro $6 mo or $48 yr / Founder $99 for 30 days / 14-day trial.
2. Approve RevenueCat (REST, no SDK) + Paddle; open the Paddle seller account and confirm Brazil onboarding.
3. Approve opt-in Mixpanel with the event list in 6.3.
4. Register `mergecue.app` + `mergecue.dev`; confirm who owns `mergecue.com`.
5. Provide or approve creating test Bitbucket Cloud and GitLab.com accounts for live verification.
6. Build order: licensing + updates (blockers) → Fix all feedback (#1) → OAuth sign-in (#2) → digest + hotkeys
   (#5, #6) → auto-handoff runner (#4) after launch.
