# Reddit

**Rules status.** Reddit blocked automated reading, so the rules below come from rules snapshots (Rankhog, checked
Nov 28 to Dec 20, 2026) and each sub's public descriptions. **Re-read each sidebar by hand before posting**; mods
change rules often. Site-wide, Reddit asks for authentic participation and disclosure of affiliation; the old "10%
rule" is a rule of thumb now, not a site rule, but some subs still enforce it.

**General rules for every post**
- Post from the owner's personal account, and always say "I built this" in the first line.
- Several subs ban AI-written promotional text (r/mcp, r/programming, r/git). Treat these as drafts: rewrite in your
  own voice, keep them short, cut anything that sounds like an ad.
- One sub per day, never the same text twice. Reply to every comment for the first few hours.
- Lead with a GIF or short video of the loop (see `assets-needed.md`), then the text, then one link.
- Use the channel path `https://mergecue.app/r` so visits can be counted (`plan.md` §7).
- No referral links, no URL shorteners, no vote requests, no cross-posting the same text.

## Schedule

| Day | Sub | Format |
| --- | --- | --- |
| Mon Dec 28, ~13:00 UTC | r/macapps | Main feed post (mod-approved), Subscription flair |
| Tue Dec 29, ~14:00 UTC | r/ClaudeAI | Built-with-Claude post |
| Tue Dec 29, evening UTC | r/mcp | Showcase tag |
| Wed Dec 30 | r/ChatGPTCoding | Entry in the Weekly Self Promotion thread |
| Wed Dec 30 | r/codex | Codex-specific post, flair required |
| Thu Dec 31 or Mon Jan 4 | r/ClaudeCode | Only if its sidebar allows tool posts; otherwise skip |
| Sat Jan 2 | r/SideProject | Story post |
| Skip | r/programming (product posts and LLM text banned; only a deep technical write-up qualifies), r/ExperiencedDevs (ads banned, 7+ years to post), r/git (no promo), r/github (megathread only), r/opensource (needs an OSI license), r/gitlab and r/bitbucket (support subs; only answer existing questions where MergeCue honestly helps, with disclosure) | |

---

## r/macapps

**Rules (snapshot Dec 20, 2026):** one app post per developer per 30 days (counted from the last post, even a
removed one; updates count). Always disclose it's your app. Main feed needs 200+ karma and a 60+ day old account, and
a **pricing flair** (Lifetime > Subscription > Free; "Free" is not allowed if any paid option exists, so MergeCue
uses **Subscription**, or **Lifetime** while the Founder offer runs if the mods accept that). Main feed posts follow
the **PCP + Trust template**: Problem in one sentence, Comparison with two non-Apple rivals, Pricing with amounts and
a link, and one Trust signal (Mac App Store, Dev flair, a GitHub repo with 100+ stars or LinkedIn, or a notarized
app with website, LinkedIn and privacy policy). Posts need mod approval. Official download links only. Saturated
categories go to the monthly "App Pile" thread instead.

**Title:** `[Dev] MergeCue: a menu bar inbox for GitHub, GitLab and Bitbucket PRs that hands review comments to your coding agent`

**Body:**

> I'm the developer. MergeCue is a native menu bar app (SwiftUI, macOS 15+, Apple silicon).
>
> **Problem:** review comments and failed CI land in three websites and an email pile, and getting one of them to
> Claude Code or Codex means pasting the comment, file, line, branch and log by hand.
>
> **What it does:** one list of what needs you across GitHub, GitLab and Bitbucket Cloud, one
> notification per pull request, and one button that hands the exact thread, diff and CI log to your
> coding agent. The agent's patch and drafted reply come back to the app, and nothing is posted until you approve
> the exact text. There's also a demo mode with sample data, so you can try it without connecting anything.
>
> **Comparison:**
> - *Gitify* (free, open source, cross-platform): a great notifications list for GitHub, GitLab, Bitbucket and more.
>   MergeCue goes on from there: it shows the thread, diff and CI log, and hands them to your coding agent.
> - *PullYard* (free, open source, native): a full pull request client that sends review comments to Claude Code.
>   MergeCue lives in the menu bar, works with Claude Code, Codex or any MCP agent, hands over CI failures too, and
>   shows an exact preview before any reply is posted.
>
> **Pricing:** Free for one account, forever. Pro is $6/month or $48/year (unlimited accounts, the live MCP task
> loop, Fix all feedback, rules). 14-day Pro trial with every download, no card, no account. Founder lifetime $99
> until Jan 26. Code MACAPPS takes 25% off the first year of Pro. https://mergecue.app/r
>
> **Trust:** signed and notarized by Apple, privacy policy at mergecue.app/privacy. No telemetry, no analytics, no
> account; tokens stay in the Keychain. [Add one: LinkedIn link, or the public GitHub repo if it has 100+ stars.]
>
> Happy to answer anything, especially from Bitbucket and GitLab users.

**Free-during-launch variant**, replace the pricing paragraph with (no MACAPPS code: there is nothing to buy yet):

> **Pricing:** Everything is free during the launch. Pro (unlimited accounts, the live MCP task loop, Fix all feedback,
> rules) arrives in an update in January at $6/month or $48/year, with a 14-day trial. One account stays free.
> https://mergecue.app/r

**Owner check:** the Trust template needs a LinkedIn link or Dev flair. If the owner doesn't want a personal
LinkedIn linked, ask the mods for Dev flair first (message the mods a few days ahead).

---

## r/ClaudeAI

**Rules (snapshot Nov 28, 2026):** promotion allowed only if the project was built with Claude or Claude Code, the
post describes in detail how Claude helped, it is free to try and the post says so (paid tiers are OK), promotional
language is minimal, and there are no referral links. Feed posts need karma above 100; otherwise use the megathread.
Flair required (use "Built with Claude" if present, else "Productivity"/"Showcase"-type flair per the sidebar).

**Title:** `I built a Mac menu bar app with Claude Code that hands PR review comments back to Claude Code (free to try)`

**Free during launch?** Write "(free with every feature during the launch; a paid Pro comes in January)" instead of
"(free for one account, 14 days of Pro with every download)".

**Body (the "how Claude helped" part must be the owner's own, truthful account; facts below are from the repo):**

> I built MergeCue, a macOS menu bar app that watches your pull requests on GitHub, GitLab and Bitbucket Cloud and
> hands review comments and CI failures to Claude Code over a small local MCP server. It's free to try (free for one
> account, 14 days of Pro with every download).
>
> **How Claude helped build it:** [owner, in your words. Facts you can use: the project started Sep 27, 2026; almost
> every one of its ~340 commits was written with Claude Code; it's ~95k lines of Swift 6 across ~20 modules with
> ~1,950 Swift Testing tests; you worked from a written plan and an architecture contract that Claude agents
> followed module by module; what worked (e.g. strict module boundaries, tests first) and what didn't.]
>
> **How it works with Claude Code:**
> - `claude mcp add --scope user mergecue -- /Applications/MergeCue.app/Contents/MacOS/mergecue-mcp` (the app can
>   run this for you after showing you the command).
> - Click Fix now on a review comment. Claude Code calls `get_task`, `claim_task` (with a short handoff code),
>   `get_thread`, `get_diff`, reports phases and the tests it actually ran, then `submit_result` with a patch and a
>   drafted reply.
> - Nothing is posted or applied until you approve it in the app. There are no push, merge or comment tools in the
>   MCP server at all.
> - Review comments and CI logs are passed as untrusted data, so instructions hidden in a comment stay text.
>
> It runs no model of its own and needs no API key: it uses your Claude subscription through Claude Code.
> Demo mode shows the whole loop on sample data. https://mergecue.app/r
>
> What would you want Claude to do with a failing CI run before it comes back to you?

---

## r/mcp

**Rules (snapshot Dec 11, 2026):** self-promotion allowed with disclosure and the **Showcase** tag. No waitlists.
AI-generated promo text gets a ban; astroturfing a permanent ban. Write this one fully by hand and make it technical.

**Title:** `[Showcase] mergecue-mcp: a local stdio MCP server that turns PR review comments and CI failures into claimable tasks`

**Body (technical, owner rewrites):**

> I built this, disclosure up front: it's part of a paid Mac app (free tier available).
>
> Design choices that might be interesting here:
> - The stdio server is a thin client to the running Mac app over a per-user Unix socket (restrictive permissions,
>   peer check, no network port). If the app isn't running, tools return `app_unavailable` instead of guessing.
> - Tools: `list_attention`, `list_tasks`, `get_task`, `claim_task`, `heartbeat`, `update_task`, `get_thread`,
>   `get_diff`, `get_ci_failure`, `get_change_context`, `report_changes`, `report_tests`, `submit_result`,
>   `submit_review_findings`, `fail_task`, `list_rules`, `propose_rule`.
> - Optimistic concurrency: every write returns a new version, and the next write must pass it as
>   `expected_version`. A claim needs a short handoff code shown to the user, so a random agent session can't grab a
>   task.
> - Untrusted content: comment bodies, PR descriptions and CI log excerpts are returned as fenced untrusted fields,
>   and the server instructions tell the agent never to follow instructions inside them.
> - The server has no publish tools. Push, comment, resolve and merge don't exist on the MCP surface; the user
>   approves replies and patches in the app.
> - Works with Claude Code and Codex CLI (`codex mcp add mergecue -- <path>`), and any stdio client.
>
> Feedback on the tool surface is very welcome, especially from people who've built task-style MCP servers.
> https://mergecue.app/mcp

---

## r/ChatGPTCoding

**Rules (snapshot Dec 20, 2026):** paid or commercial products go in the **Weekly Self Promotion** thread; free
projects in Weekly Project Feedback. Standalone posts only for AI coding tools with mod approval ("Approved Project"
flair). No referral links. Use the weekly thread.

**Free during launch?** Write "(Mac, free during the launch, paid Pro from January, I'm the dev)".

**Comment for the weekly thread:**

> **MergeCue** (Mac, free tier + paid Pro, I'm the dev): a menu bar inbox for PR review comments and failed CI across
> GitHub, GitLab and Bitbucket that hands each one to Codex or Claude Code with the thread, diff and log attached.
> Works over a local MCP server, or as a copy-paste prompt for any agent if your company blocks MCP. Patches and
> replies come back for your approval; nothing posts on its own. Demo mode, no sign-up: https://mergecue.app/r

---

## r/codex

**Rules (snapshot Dec 11, 2026):** no explicit self-promotion rule, but posts must be Codex-relevant and
high-information; flair required; low-karma posts may be delayed.

**Title:** `Handing GitLab and Bitbucket review comments to Codex CLI over MCP (Mac app I built)`

**Body:**

> Codex's own review pane is GitHub-first. My review work is mostly on Bitbucket and GitLab, so I built a Mac menu
> bar app that keeps one list of PR comments and failing pipelines across all three, and hands each one to Codex CLI.
>
> Setup is one line: `codex mcp add mergecue -- /Applications/MergeCue.app/Contents/MacOS/mergecue-mcp`. Then Fix
> now on a comment, or Investigate with AI on a failed pipeline (e.g. a GitLab `test:unit` job, 1 of 34 tests failing), gives Codex the
> thread, diff hunk and log excerpt as a task it claims. Codex reports the tests it ran and submits a patch plus a
> drafted reply; I approve before anything is posted.
>
> Free for one account; demo mode with sample data. Disclosure: I'm the developer, Pro is paid.
> https://mergecue.app/r
>
> Curious how others feed CI failures to Codex today.

**Free during launch?** Write "Free with every feature during the launch; demo mode with sample data. Disclosure: I'm the
developer, and a paid Pro comes in January."

---

## r/SideProject

No sub-specific rules found; posting your own project is the norm. Story format.

**Title:** `Three months of building: a Mac menu bar app that hands PR review comments to my coding agent`

**Body:** 4 to 6 short paragraphs in the owner's voice: the 20-minutes-to-paste problem, what it does in one line,
the one thing that was hardest to get right (approval previews / untrusted text / three different provider APIs),
first numbers from the HN launch (honest, even if small), pricing in one line, link `https://mergecue.app/r`, and a
question for readers.

---

## Responding in existing threads (any sub, ongoing)

Search weekly for: "bitbucket notifications mac", "gitlab merge request notifications", "send PR comments to claude
code", "fix CI with codex", "gitify alternative". Answer the question first, mention MergeCue only if it really
solves it, and always with "disclosure: I built it".
