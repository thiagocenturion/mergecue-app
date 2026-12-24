# MergeCue go-to-market plan: Dec 22 to Jan 26

Prepared 2026-12-21 by the Go-to-market lane. Nothing here has been posted, submitted, signed up for or emailed.
Every "OWNER" line is an action only the owner can take (accounts, posting, money, identity). Research is current to
2026-12-21; facts marked *secondhand* came from third-party summaries and should be rechecked on the day.

Files in this folder:

| File | What it is |
| --- | --- |
| `plan.md` | This file: positioning, ICP, launch sequence, channels, metrics |
| `show-hn.md` | Title options, first comment, prepared answers |
| `product-hunt.md` | Listing fields, maker comment, gallery shot list, replies |
| `reddit.md` | One tailored post per subreddit, with each sub's rules |
| `x-thread.md`, `bluesky.md`, `linkedin.md` | Social drafts |
| `mcp-directories.md` | Registry and directory submissions with every field filled |
| `newsletters.md` | Pitch emails per newsletter |
| `press-kit.md` | Boilerplate, fact sheet, quotes, asset list |
| `seo.md` | Keywords, homepage title/meta, comparison page outlines, launch blog post |
| `assets-needed.md` + `capture-loops.mjs` | Every image and video per channel, and how to record them from the site |

House rules for every draft here: no em dash in anything meant for publishing, examples use only the fictional
Harborline data (Sofia, Tomás, Mei; harborline/checkout-api #1287, harborline/ledger !214, harborline/web-dashboard
#912, harborline/mobile-app #356), no personal name or email of the owner, demo data is always labeled as demo data.

> **Dates moved on 2026-12-24:** the owner postponed the launch from Sunday Dec 27 to **Thursday Jan 7, 2027**. Product Hunt
> moves from Jan 12 to **Tuesday Jan 26**, so there are still over two weeks of fixes and quotes before it.

---

## 1. Recommendation in one paragraph

**Launch publicly on Thursday Jan 7 with Show HN in the evening US slot, Reddit and the MCP directories over the
following working days, and hold Product Hunt for Tuesday Jan 26.** Sunday evening US time (Mon 00:00 UTC) is the
single best Show HN slot in a 188k-post analysis (about 10.8% of posts there reach 50+ points, versus about 6% on
average; *secondhand*), so Sunday Jan 10 is the backup, or the better pick if the owner can wait three days with the
post after the download is public. Product Hunt: the holiday week
is the easiest week to rank but the lowest-reach week of the year (vote ceilings around 600 to 700, dips on Dec 24 and
Dec 30-31; *secondhand*), and a product gets one launch every two months without a relaunch request. Launching on HN
first also gives us two weeks of fixes, real user quotes and download numbers to put in the PH gallery and maker
comment. Thursday Jan 21 is the PH fallback; Saturday Jan 23 is the "easy
rank, low reach" option.

## 2. Positioning

- **Category:** the pull request inbox for the agent era.
- **One-liner (homepage, directories):** Review comments and red CI from GitHub, GitLab and Bitbucket, handed to the
  coding agent you already use. You approve what ships.
- **Slogan:** PRs move forward. You stay in flow.
- **The wedge, in one sentence:** Claude's auto-fix, Codex review and GitHub's new pulls dashboard all watch GitHub for
  their own agent; MergeCue watches all three forges, from your menu bar, for whichever agent you pay for, and posts
  nothing until you approve it.
- **Three proof points, always in this order:**
  1. **Any forge:** GitHub.com, GitLab.com and Bitbucket Cloud, as many accounts as you have, in one menu bar list.
  2. **Any agent, your subscription:** Claude Code and Codex CLI over a bundled local MCP server, or a self-contained
     prompt for any other agent (or for companies that ban MCP). No model inside, no AI key, nothing resold.
  3. **You stay in control:** tokens in the Keychain, no telemetry, no backend, review text passed as untrusted data,
     every reply and patch waits for an exact preview. Push and merge are never offered.
- **What we never say:** "AI-powered", "revolutionary", "10x", "autonomous", "set and forget". We do not claim support
  for self-managed GitLab, GitHub Enterprise Server or Bitbucket Data Center. We do not imply endorsement by GitHub,
  GitLab, Atlassian, Anthropic or OpenAI.

### Competitive messaging (say it plainly, never FUD)

| They ask "why not..." | What it is (Dec 2026) | Our honest answer |
| --- | --- | --- |
| **Claude Code auto-fix / `/autofix-pr`** | Cloud session watches a PR, pushes fixes for CI and comments; needs the Claude GitHub App; can reply on your behalf; GitLab/Bitbucket can't push back. Separately, a beta GitLab CI integration answers `@claude` in your runners | "Great if you live on GitHub and want it fully hands-off in the cloud. MergeCue is for GitLab and Bitbucket too, runs your agent locally, and nothing is posted or pushed until you approve it." |
| **Codex app review pane** | Codex's own GitHub PR inbox with a Fix button; GitLab in beta; no Bitbucket | "If Codex is your only agent and GitHub your only forge, use it. MergeCue is the same loop for any agent and any of the three forges, living in the menu bar instead of a big window." |
| **GitHub pulls dashboard** (GA Jul 2026) | Free web inbox: review requests, PRs needing fixes, ready to merge | "It's a good inbox for GitHub. It's a browser tab, GitHub only, and it doesn't hand anything to your agent." |
| **Graphite** (Cursor-owned) | Stacked PRs, PR inbox, AI review, merge queue; $20 to $40 per user per month; GitHub only | "Graphite is a team workflow your org buys. MergeCue is a personal $6 tool that works on top of whatever your team already uses, including Bitbucket and GitLab." |
| **CodeRabbit / Copilot code review** | AI reviewers that post comments (usage-priced) | "They write review comments; MergeCue is where those comments land and get handed to your agent. More AI review means more threads to triage, which is our job." |
| **PullYard, Diffity, PRReviewBar, Unblockd, Gitify** | Free/OSS: PullYard (multi-forge, Claude Code only), Diffity (GitHub, many agents), Unblockd/Gitify (notifiers, no agent) | "Nice projects, and free. MergeCue is the menu bar inbox that hands comments and CI failures from any of the three forges to any agent, and shows an exact preview before anything is posted." Never say Gitify is GitHub only (it covers GitLab, Bitbucket and Gitea now) or that PullYard isn't native or multi-forge (it is both); checked 2026-12-23. |

## 3. ICP

**Primary: the agent-forward IC on a Mac with more than one forge.** Senior or staff engineer at a 20 to 500 person
company, on macOS, uses Claude Code or Codex daily, has 5 to 20 open PR conversations a week, and holds two or more
forge accounts (typically Bitbucket Cloud or GitLab at work, GitHub for personal and open source). Pays $5 to $10 a
month personally or expenses it. Distrusts cloud agents with company code and browser tabs full of notifications.

**Secondary:** consultants and agency developers with several client orgs across providers; engineers at companies
that ban MCP (the Prompts only mode is their way in); Bitbucket users who have no desktop notifier at all.

**Where they are:** r/ClaudeAI, r/ClaudeCode, r/codex, r/macapps, Hacker News, X dev circles, Claude Discord, MCP
directories, Atlassian Community threads asking for a Bitbucket notifier.

**Not for V1:** managers wanting metrics, teams wanting a shared queue, GitHub-only users already happy in Codex or
Claude's own PR features.

## 4. Launch gates (must be true before the Show HN goes up)

| Gate | Owner of the fix | If not met by Wed Jan 6 |
| --- | --- | --- |
| Website live on the real domain with download, pricing, privacy, terms, refund | OWNER (domain, host) + Website/Legal lanes | Do not post. Move Show HN to Sun Jan 10, same slot. |
| Notarized 1.0.0 DMG at a stable URL, fresh-install walkthrough passed on macOS 15 and 26 | Release + QA lanes | Do not post. |
| GitLab.com and Bitbucket Cloud verified on live accounts at least once (sync, threads, CI, a handoff) | OWNER connects accounts, QA runs it | Post anyway but say "GitHub verified daily; GitLab and Bitbucket are newer, tell me what breaks" in the first comment. Never claim more than was tested. |
| Paddle approved and checkout tested | OWNER | Launch v1.0 free (licensing off), say "free during launch; Pro arrives in an update in January". Don't promise launch users a special price: the site only says the Founder license opens the day Pro does, for everyone, for 30 days. Prepared variants are in `show-hn.md` and `product-hunt.md`. |
| Support email live and answered | OWNER | Use GitHub issues on a public repo only. |
| Decision on the current public source repository (see §8) | OWNER | Ask it before HN does. |

## 5. Day by day, Dec 22 to Jan 26

Times are UTC with US Eastern in brackets. The owner is in WET (UTC+0 in winter).

| Day | What happens | Who |
| --- | --- | --- |
| **By Tue Dec 29** | OWNER: buy `mergecue.app` (and `.dev`), pick the host, create the support address, create the `mergecue` GitHub org. OWNER: confirm the Reddit account to post from is 60+ days old with 200+ karma (r/macapps main feed requirement) and the Product Hunt and HN accounts exist (brand accounts can't launch on PH). GTM: final review of these drafts against the shipped build. | OWNER, GTM |
| **By Wed Dec 30** | OWNER: make the decision on the public source repo (§8). Website lane fills domain and contact placeholders. GTM: record the first loops with `capture-loops.mjs` once the sections are merged (see `assets-needed.md`). | OWNER, Website, GTM |
| **Mon Jan 4** | **Paddle go/no-go** (BACKLOG fallback date). Pick the copy variant (paid or free-during-launch) in every draft. | OWNER |
| **Tue Jan 5** | Nothing public. Release lane builds the release candidate. | Release |
| **Wed Jan 6** | Final DMG and site live. OWNER: fresh install on a clean user account, run demo mode, connect one real account. Three to five friends try it privately (no voting asks). OWNER rewrites the Show HN text in their own words (HN asks for hand-written text). | OWNER, QA |
| **Thu Jan 7 (launch)** | Morning: site and download double-checked; X, Bluesky and LinkedIn launch posts ready but not posted. **~23:30 UTC (6:30pm ET): post Show HN.** OWNER stays for at least the first 3 hours and answers every comment. Post X and Bluesky threads after the HN post is up (they link the site, never the HN post with a vote ask). | OWNER |
| **Fri Jan 8** | Morning Lisbon: keep answering HN. OWNER: LinkedIn post (EU and US morning). OWNER: r/macapps post (needs mod approval; post ~13:00 UTC so it is reviewed in the US morning). OWNER: publish the official MCP Registry entry (`mcp-publisher`), submit to mcpservers.org, AlternativeTo and MacUpdate (now a released app). | OWNER |
| **Sun Jan 10** | Backup Show HN slot if Jan 7 slipped (same time). | OWNER |
| **Mon Jan 11** | OWNER: r/ClaudeAI post (Built with Claude rules), r/mcp Showcase post. GTM: collect HN questions into the FAQ for the website lane; first bug list to the App lane. | OWNER, GTM |
| **Tue Jan 12** | OWNER: r/ChatGPTCoding weekly self-promotion thread entry, r/codex post. OWNER: Claude "Submit your build" form. Release: 1.0.1 with the first fixes if needed. | OWNER, Release |
| **Wed Jan 13 to Fri Jan 15** | Quiet. Answer comments and email. | OWNER |
| **Sat Jan 16** | OWNER: r/SideProject post. GTM: update the launch blog post with real numbers and quotes. | OWNER, GTM |
| **Sun Jan 17** | Publish the blog post "Why we built MergeCue" on the site. | OWNER |
| **Mon Jan 18** | Newsletters: send Console.dev, iOS Dev Weekly, TidBITS, MacStories pitches (`newsletters.md`). Submit Ben's Bites. Create the PH draft and schedule it for Jan 26. | OWNER |
| **Tue Jan 19** | OWNER: share the blog post on X, Bluesky, LinkedIn. Optional: r/programming only with a technical write-up (the untrusted-text MCP design), owner-written. | OWNER |
| **Wed Jan 20** | GTM: PH gallery images final (1270x760), thumbnail GIF, maker comment updated with real quotes. OWNER: personal, one-to-one notes to people who already used it, telling them the PH date (no vote ask). | GTM, OWNER |
| **Thu Jan 21** | Fallback PH day. Otherwise: YouTube creator outreach (two or three, personal email with a 60 second clip and a free Pro code). | OWNER |
| **Fri Jan 22** | 1.0.2 or 1.1 with the HN/Reddit fixes, so PH visitors get the best build. Changelog entry on the site. | Release |
| **Sat Jan 23** | Rest. Optional easy-rank PH day. | |
| **Sun Jan 24** | Week-two review: numbers in §7, which channel brought sales (discount codes), decide what to double down on. | OWNER, GTM |
| **Tue Jan 26** | **Product Hunt, 12:01am PT (08:01 UTC).** OWNER answers every comment all day. X/Bluesky/LinkedIn posts link the PH page with "try it and tell me what you think". | OWNER |

## 6. Channels ranked by expected impact

| # | Channel | Why | Expected (honest range) |
| --- | --- | --- | --- |
| 1 | **Show HN** | The ICP reads HN; local-first, no telemetry and the untrusted-text MCP design are exactly what HN rewards; free tier with no sign-up fits the Show HN rules. | 70% of Show HNs get little traction. Front page (50+ points) is a ~10% shot in the best slot. If it hits: 3,000 to 15,000 site visits, 500 to 2,000 downloads in 48 h. |
| 2 | **r/ClaudeAI + r/ClaudeCode + r/codex** | Largest concentrations of people who already pay for the agent we hand work to. r/ClaudeAI allows promotion for things built with Claude Code if the post explains how. | 100 to 1,000 downloads across the three if one post lands. |
| 3 | **Product Hunt (Jan 26)** | Mac and AI tool audience, a permanent backlink, a badge for the site, and newsletter pickup. Needs "featured" (editorial, decided before launch). | Featured top 5: 500 to 2,000 visits, 200 to 800 downloads. Not featured: under 100. |
| 4 | **r/macapps** | Native Mac utility buyers who pay for small tools; strict template, but a good post stays visible for days. | 100 to 500 downloads. |
| 5 | **MCP directories (official registry, mcpservers.org) + Claude "Submit your build"** | Long-tail discovery by people searching for MCP servers; the Claude form can lead to a feature on Claude's own channels. | Small but steady: 5 to 30 downloads a week from directories; the Claude form is a lottery ticket with a big payoff. |
| 6 | X / Bluesky / LinkedIn | Only as strong as the owner's existing following; native video does best. | 10 to 200 downloads unless a large account reshares. |
| 7 | Newsletters (Console.dev, iOS Dev Weekly, TidBITS/MacStories, Ben's Bites) | Editorial pickup is rare and slow; TLDR and Changelog are paid-only for commercial products. | 0 to 500 per pickup, weeks later. |
| 8 | SEO comparison pages and the blog post | Slow, compounding; Bitbucket and GitLab notifier queries are thin and winnable. | Weeks to months. |
| 9 | YouTube creators | One video from IndyDevDan-class channels would beat everything above, but it's a cold pitch. | 0 or a lot. |
| Skip | r/programming (bans product posts and LLM text), r/ExperiencedDevs (ads banned, 7+ years rule), r/git (no promo), r/github outside its megathread, Smithery (closed to new submissions), PulseMCP form (paused), Setapp (licensing and payout model fit poorly; revisit later) | | |

## 7. Measuring without analytics

The app and site have no analytics (owner decision 2026-12-21). Everything below is aggregate, comes from systems we
already need, and never identifies a person.

| Metric | Where it comes from | How |
| --- | --- | --- |
| **Downloads** | GitHub Releases download counts if the DMG is hosted there (recommended), or the host's per-path request totals | `gh api repos/mergecue/mergecue/releases --jq '.[] | {tag: .tag_name, assets: [.assets[] | {name, download_count}]}'` once a day into a small table in this folder. |
| **Active installs (rough)** | Request count for `version.json` (the update check) on the host dashboard | Requests per day divided by how often the app checks. Mention in the privacy policy that the update check fetches one file. No identifiers, no query strings. |
| **Trials and paid** | Paddle dashboard (transactions by price: monthly, yearly, Founder) and the RevenueCat customer list (if licensing is on, each install that checks a license is one customer ID, which is random and anonymous) | Trial starts ≈ new customer IDs; trial-to-paid = paid / trials 14+ days old. |
| **Which channel sold** | One Paddle discount code per channel (see below) | Codes appear on each transaction. |
| **Which channel visited** | Per-channel short paths on the site that redirect to `/` (e.g. `/hn`, `/ph`, `/r`, `/x`, `/li`, `/mcp`), counted as request totals per path by the host | Use the short path in every post. A path is not a tracker: no cookie, no ID, no query string. |
| **Engagement** | HN points and comment count, PH rank and comments, Reddit votes and comments, GitHub stars and issues, support emails | Logged once a day in a table. |

**Channel discount codes** (Paddle, Pro yearly, first year, 25% off, valid to Feb 14; Founder lifetime stays $99 with
no stacking): `PRODUCTHUNT` (PH promo field allows 15 chars), `MACAPPS`, `CLAUDECODE`, `MCPLAUNCH`. Do not use a code
on HN (it reads like marketing there); HN sales show up as "no code" plus the `/hn` path count.

**Targets by Jan 24 (from a standing start, no audience):**

| Metric | Floor | Good | Great |
| --- | --- | --- | --- |
| Downloads | 400 | 1,500 | 4,000+ |
| Show HN | 10+ points, 5+ comments | front page, 50+ points | 150+ points |
| Paid (Founder + Pro) | 10 | 40 | 120 |
| Directory listings live | 3 | 5 | 7 |
| Issues/emails with real bugs | any (good sign) | | |

Revenue sanity: 1,500 downloads at 4% eventual trial-to-paid with $48 ARPU is about $2.9k ARR, plus Founder
licenses. Launch week alone does not make a business; §6 items 5 and 8 are the steady top of the funnel.

## 8. Owner decisions this plan depends on

1. **The source repository is public today with no license file.** HN readers will find it within minutes and ask "is
   this open source?". Choose before Jan 7: (a) make it private and link only a public `mergecue/mergecue` repo for
   issues, releases and docs; (b) keep it public and add a license that says what people may do (source-available,
   or open source); (c) leave it and answer "source is visible, not open source" on HN. **Recommendation: (a)**, plus
   the public `mergecue/mergecue` repo, which also unlocks GitHub Releases download counts, the MCP registry
   `repository` field, mcp.so, Glama, the awesome-mcp-servers list and a Claude Code plugin listing
   (`mcp-directories.md`). The current repo also shows the owner's personal account name, which the launch copy
   otherwise keeps out.
2. Pricing final (Free / Pro $6 or $48 / Founder $99 for 30 days from Jan 7 = ends Feb 6, which covers PH on
   Jan 26).
3. Founder lifetime window: 30 days from launch day (recommended) rather than "first 500".
4. Who appears as the maker on HN and PH (a person is required on both; a brand account can't launch on PH). The
   drafts here are written first-person singular and name no one.
5. Channel discount codes (§7): yes or no.

## 9. Follow-ups for other lanes (not done here)

- **Website:** add the `/hn`, `/ph`, `/r`, `/x`, `/li`, `/mcp` redirects; add a "Compare" footer link when the pages
  in `seo.md` exist; use the homepage title and meta in `seo.md`; add the PH badge on Jan 26.
- **Release:** host the DMG on GitHub Releases of a public `mergecue/mergecue` repo (download counts, Homebrew tap,
  MCP registry `repository`).
- **App:** a Claude Code plugin wrapper (skills that teach the claim, report, submit flow plus `.mcp.json`) would make
  MergeCue installable from Claude's plugin directory; see `mcp-directories.md` §6 for the path constraint.
- **QA:** live GitLab and Bitbucket verification is a launch gate for the multi-forge claim.
