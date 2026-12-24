# SEO

Goal: win the thin, specific queries the big players ignore (Bitbucket and GitLab notifications on Mac, PR comments
to Claude Code or Codex, menu bar PR apps), not the head terms owned by GitHub, Graphite and CodeRabbit. No paid
search. No analytics on the site, so measure with search engine webmaster consoles (Google Search Console, Bing
Webmaster Tools: OWNER verifies the domain; these report queries and clicks without any script on the page).

The name problem (from `naming.md`): spoken "MergeCue" sounds like "merge queue", and search engines autocorrect to
MergeQueue. Mitigate: always write MergeCue as one word with a capital C, put the domain in every visual, get the
brand query indexed fast (registry, directories, PH, HN all link `mergecue.app`), and include "MergeCue Mac app" in
the homepage title so the brand query has an exact match.

## Keywords

| Keyword / phrase | Intent | Competition | Target page |
| --- | --- | --- | --- |
| mergecue, mergecue mac, mergecue app | Navigational | Autocorrect to "merge queue" | Home |
| send pr review comments to claude code | Problem, high fit | Anthropic docs (`/autofix-pr`), blog posts | Home + vs page #2 + blog post |
| fix ci failures with claude code / with codex | Problem, high fit | Anthropic docs, GitHub Action posts | vs page #2 |
| claude code pr comments mcp / mcp server for pull requests | Solution-aware | MCP directories, GitHub MCP server | Home (MCP section) + docs page |
| codex code review gitlab / codex review bitbucket | Solution-aware, gap (Codex is GitHub-first) | Low | vs page #2 |
| claude code autofix gitlab / autofix bitbucket | Gap (auto-fix can't push back to GitLab/Bitbucket) | Low | vs page #2 |
| bitbucket pull request notifications mac | Problem, underserved | Thin, old results (Pullwalla, Unblockd, Source Notify) | vs page #1 |
| bitbucket desktop notifications / bitbucket notifier | Problem | Atlassian Community threads with no answer | vs page #1 |
| gitlab merge request notifications mac / gitlab menu bar | Problem | Low | vs page #1 |
| github notifications menu bar mac | Problem | Gitify, Trailer, PullBar | vs page #1 |
| gitify alternative / gitify for gitlab / gitify for bitbucket | Alternative | Gitify itself covers GitLab and Bitbucket since its multi-forge releases (checked 2026-12-23), so target people who want threads and an agent handoff, not "Gitify for GitLab" | vs page #1 |
| graphite alternative / graphite inbox alternative | Alternative | Vendor comparison pages, crowded | vs page #3 |
| coderabbit alternative | Alternative, weak fit (we're not a reviewer bot) | Crowded | vs page #3 (as "works with") |
| github pull requests dashboard alternative | Alternative | Low | vs page #2 |
| pr inbox for multiple github accounts | Problem | Low | Home FAQ |
| ai code review comments to coding agent | Problem | Low | Blog post |
| prompt injection in pull request comments ai agent | Informational, technical | Security blogs | Blog post (technical section) |

## Homepage title and meta

- `<title>`: **`MergeCue: review comments and red CI, handed to your agent`** (58 chars)
- Alternative: `MergeCue: PR review comments to your coding agent, on Mac` (57)
- `<meta name="description">`: **`PR review comments and red CI from GitHub, GitLab and Bitbucket, handed to Claude Code or Codex from your Mac menu bar. Free for one account.`** (141 chars)
- H1 stays the current hero line ("Stop pasting review comments into your coding agent."); the title carries the brand.
- Open Graph: same title; `og:description` = meta description; `og:image` = `assets/og-image.jpg` (1200x630).
- Structured data: `SoftwareApplication` JSON-LD with `name`, `operatingSystem: "macOS 15 or later (Apple silicon)"`,
  `applicationCategory: "DeveloperApplication"`, `offers` (Free 0 USD; Pro 6 USD/month), `downloadUrl`. No ratings
  markup until there are real reviews.

(Website lane owns the change; GTM only proposes.)

## Comparison page outlines

Rules for all three: honest, dated ("as of January 2027"), link to the competitor's own docs, say clearly when the
competitor is the better choice, no logos or trademark misuse, demo screenshots labeled. URL pattern `/compare/...`.

### 1. `/compare/menu-bar-pr-apps`: "GitHub, GitLab and Bitbucket notifications in your Mac menu bar"

Targets: bitbucket/gitlab notifications mac, gitify alternative, github notifications menu bar.

1. H1: "Pull request notifications on your Mac, for GitHub, GitLab and Bitbucket"
2. The problem in 3 lines: forty notification emails, two matter; Bitbucket has no desktop notifier and its email
   settings are all or nothing; GitLab and GitHub each want their own tab.
3. Table: Gitify, Trailer, PullBar Pro, Pulltodo, Pullwalla, Unblockd, MergeCue. Columns: providers, multi-account,
   CI status, review threads readable in-app, one alert per PR, agent handoff, price, open source.
4. "When to pick Gitify": you want a free, open source notifications list on any forge (GitHub, GitLab, Bitbucket, Gitea) and no agent handoff. "When to pick Unblockd": free monitor for
   three forges, no AI wanted.
5. "Why MergeCue": one list across three forges and many accounts, quiet by design (own replies and green re-runs
   never ping you), threads that render like the provider, and the agent handoff when you want it. The No AI mode
   for teams that don't use agents.
6. Bitbucket-specific section: what MergeCue reads (PRs, comments, tasks, approvals, build statuses, pipelines) and
   how it handles API token setup.
7. CTA: Download (free for one account), Try the demo.

### 2. `/compare/claude-codex-github`: "Hand PR comments to your agent: Claude Code auto-fix, Codex review, GitHub, or MergeCue"

Targets: send PR review comments to Claude Code, fix CI with Codex, Codex review GitLab, autofix Bitbucket.

1. H1: "Getting review comments and CI failures to your coding agent: the options in 2027"
2. Option A, **Claude Code auto-fix / `/autofix-pr`**: cloud session, pushes fixes for CI and comments, needs the
   Claude GitHub App, can reply on your behalf, GitLab/Bitbucket can't push back. Best for: GitHub, fully hands-off,
   comfortable with cloud.
3. Option B, **Codex review pane and `@codex review`**: GitHub, GitLab in beta, no Bitbucket, Codex only. Best for:
   Codex-only GitHub users.
4. Option C, **GitHub pulls dashboard + Copilot**: free web inbox, GitHub only, Copilot review usage-priced.
5. Option D, **DIY**: paste by hand, skills, hark/orc-style CLIs. Free, fragile.
6. Option E, **MergeCue**: local, three forges, any agent, MCP task loop or prompt, approval preview, no publish
   tools for the agent. Best for: more than one forge or more than one agent, or a company that wants approval
   before anything posts.
7. Table: forges, agents, where it runs (cloud/local), who posts, approval step, works without MCP, price.
8. A short "prompt injection" box: comments are untrusted input; how each option handles writes.
9. CTA.

### 3. `/compare/graphite`: "MergeCue and Graphite (and CodeRabbit, GitButler)"

Targets: graphite alternative, graphite inbox alternative, coderabbit alternative (as "works with").

1. H1: "MergeCue vs Graphite: a personal PR inbox, or a team review platform"
2. Graphite in one paragraph: stacked PRs, inbox, AI review, merge queue, $20 to $40 per user per month, GitHub
   only, bought by the org, now part of Cursor.
3. MergeCue in one paragraph: personal $6 tool, three forges, your own agent, no change to how your team works.
4. "Use both": Graphite or CodeRabbit write the review comments; MergeCue is where they land and get handed to your
   agent. AI reviewers mean more threads, which is the problem MergeCue solves.
5. GitButler note: a git client for agent workflows; MergeCue sits on top of any git workflow and handles GitButler
   workspaces by asking for an explicit checkout.
6. Table: scope (team/personal), forges, stacked PRs, merge queue, AI reviewer, agent handoff, price model.
7. CTA.

---

## Launch blog post (draft; owner rewrites in their own voice before publishing on Sun Jan 17)

Target 900 to 1,200 words. Publish at `/blog/why-we-built-mergecue`. Same LLM-text caveat as HN: this is a
structure with reference wording; the owner's own voice matters more than polish. Fill the numbers after launch.

---

### Why we built MergeCue

The fix for a review comment usually takes two minutes. Getting it to the agent took twenty.

Here is a normal morning on a team like Harborline's (a made-up company; the names are from MergeCue's demo data).
At 09:02 there are forty-one notification emails: a job re-ran, someone added a label, a bot bumped three
dependencies. Two of them matter. At 09:14 Tomás requests changes on checkout-api #1287: the promo code discount also
comes off the VAT. It lands somewhere in the pile. At 09:40 a GitLab pipeline on the ledger fails, one of 34 tests.
Another tab, another login. At 10:31 Sofia finally finds Tomás's comment and pastes it into her terminal, then the
file name, line 139, the branch and two hundred lines of CI log, then explains what she wants. At 10:33 the agent
fixes it.

None of those steps is hard. They repeat all week, across three websites and a terminal, and each one pulls you out
of what you were building. Coding agents made the fixing fast. They didn't touch the noticing and the copying.

**What we wanted**

- One list of what needs me, across GitHub, GitLab and Bitbucket, with however many accounts I have. Quiet unless it
  matters: one alert per pull request, never for my own replies or a green re-run.
- One click to give my agent the exact context: the thread, the file and line, the diff, the failing log.
- The agent's work coming back to me, not to the forge. I read the patch, I decide what ships, I approve the exact
  reply.
- No new AI bill. I already pay for Claude Code and Codex.

**What we didn't want**

An agent with a push button. Review comments, PR descriptions and CI logs are text written by other people, and
sometimes by other bots. Handing them to an agent that can also post, resolve and merge is how a line in a log
becomes an instruction. So MergeCue's MCP server has no tools that publish anything. It can read a task, claim it,
report what it changed and which tests it actually ran, and submit a result. Everything outward goes through a
preview in the app that only you can approve.

**How it works**

MergeCue is a native menu bar app. Each provider account syncs on its own schedule and only re-reads pull requests
that changed, so it stays polite with rate limits. When you press Fix now, it creates a task. With MCP, your
agent (Claude Code or Codex, registered with one line) claims the task with a short handoff code, reads the context
it needs, and reports phases and test runs while the task card updates on its own. Without MCP, because plenty of
companies don't allow it, MergeCue writes one self-contained prompt with everything inside, marked as information
rather than instructions, and you paste the agent's answer back. Either way you end up in the same place: a diff,
the tests, a drafted reply, and an Approve button.

Tokens stay in the macOS Keychain. There's no telemetry, no account and no server of ours in between.

**What we learned building it** (owner: 2 or 3 honest paragraphs; candidates)

- Three forges are three different ideas of what a "thread" and a "check" are.
- Truthful status matters more than speed: a task is "Working" only after the agent actually claimed it.
- The approval preview has to re-fetch the remote state, because the pull request may have moved while the agent
  worked.

**What's next**

Only as an opt-in, rules that start your agent when CI fails and still wait for your approval. Official support for
self-managed GitLab, and GitHub Enterprise Server, when someone needs them; tell us which. (The morning digest is in
1.0. Browser sign-in is built too, but only offered once the owner registers the OAuth apps: mention it only if 1.0
shipped with it.)

**Launch numbers** (owner fills honestly after Jan 7: downloads, the best bug report, the most requested feature).

MergeCue is free for one account, with 14 days of Pro on every download. Demo mode runs the real app on sample data,
so you can try the whole loop without a token. [Download for macOS]
