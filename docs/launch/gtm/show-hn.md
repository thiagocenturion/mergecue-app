# Show HN

**Read first.** Since 2026 the Show HN guidance asks makers to write their post text by hand and not to generate or
edit it with an LLM; the community reacts badly to text that sounds machine-written
([dang's Show HN tips](https://news.ycombinator.com/item?id=22336638)). Everything below is **talking points and a
reference draft**: the owner rewrites the first comment in their own words, keeps the facts, and drops anything that
doesn't sound like them. Short and plain beats complete.

Rules that matter here ([showhn.html](https://news.ycombinator.com/showhn.html),
[guidelines](https://news.ycombinator.com/newsguidelines.html)):

- It must be something people can try without a sign-up wall. The free tier and demo mode qualify; link the site
  with a visible download, not a waitlist.
- Never ask anyone to upvote or comment, in public or in private. HN penalizes and bans for it. Friends can be told
  "it's on HN today" only if they'd find it anyway; safest is not to mention it.
- Title: factual, no superlatives, no exclamation marks, no ALL CAPS, 80 characters max.
- Be there to answer. The first 2 to 3 hours decide everything.
- If it sinks without notice, a small number of reposts is allowed later, and anyone can email hn@ycombinator.com to
  suggest it for the second-chance pool.

**When:** Thursday Jan 7, about 23:30 UTC (6:30pm ET). Backup: Sunday Jan 10, same time.
**URL to submit:** `https://mergecue.app/hn` (redirects to the homepage; see `plan.md` §7). If the redirect is not
live, use `https://mergecue.app`.

## Title options (all ≤ 80 characters)

1. `Show HN: MergeCue, PR review comments and red CI to your coding agent (macOS)` (77) **recommended**: says what
   it does and for whom, in HN's plain style.
2. `Show HN: A Mac menu bar inbox that hands PR feedback to Claude Code or Codex` (76): names the agents, which pulls
   in the right readers but reads more like a Claude/Codex add-on.
3. `Show HN: MergeCue: GitHub, GitLab and Bitbucket review comments to your agent` (77): leads with the multi-forge
   wedge; use if GitLab and Bitbucket are verified live.
4. `Show HN: I stopped pasting review comments into Claude Code` (59): story title. HN tolerates it on Show HN, but
   it hides the product and multi-forge angle. Only if the owner is comfortable with first-person framing.

Avoid: "AI-powered", "agentic", "10x", "the best", "finally".

## First comment (reference draft; rewrite by hand)

Post this as the first comment right after submitting. Target 200 to 350 words. Paid-launch variant first; the
free-during-launch variant follows.

> Hi HN. MergeCue is a macOS menu bar app that watches your pull requests on GitHub, GitLab and Bitbucket Cloud and
> hands review comments and CI failures to the coding agent you already use (Claude Code, Codex, or anything that
> speaks MCP over stdio).
>
> Why: the fix for a review comment usually takes two minutes; getting it to the agent took me twenty. Find the
> comment in one of three websites, paste it into the terminal with the file, the line, the branch and a few hundred
> lines of CI log, then go back to the website to reply. I wanted the noticing and the copying gone, and the judgment
> left with me.
>
> How it works:
> - The app polls each provider's API on its own schedule (only PRs that changed are read again) and keeps one list
>   of what needs you, one alert per PR.
> - "Fix now" on a comment, or "Investigate with AI" on a red check, creates a task. A small bundled MCP server (`mergecue-mcp`, stdio) talks to the running app over a
>   local Unix socket, no network port. The agent claims the task with a short handoff code, reads the thread, the
>   diff and the failing log, reports phases and real test runs, and submits a patch plus a drafted reply.
> - If your company doesn't allow MCP, it writes one self-contained prompt instead, and you paste the agent's answer
>   back.
> - Nothing is posted, resolved or applied until you approve an exact preview. Push and merge aren't offered at all.
> - Comments, PR descriptions and CI logs reach the agent marked as untrusted data, so "ignore previous instructions"
>   in a log stays a line in a log. Over MCP the agent works in a separate git worktree, not your checkout.
> - Tokens live in the Keychain. No telemetry, no account, no server of ours.
>
> It's native SwiftUI, macOS 15+ on Apple silicon. There's a demo mode with sample data so you can try it without a token. Free for
> one account; Pro is $6/month or $48/year (unlimited accounts, the MCP task loop, Fix all feedback, rules), and every
> download gets 14 days of Pro. Not supported yet: GitHub Enterprise Server and Bitbucket Data Center. You can add a
> self-managed GitLab by its https address, but I haven't tested one.
>
> I'd love to hear where the handoff breaks for your setup, and which forge you'd want verified next.

**Free-during-launch variant** (if Paddle is not approved by Jan 4), replace the pricing paragraph with:

> It's native SwiftUI, macOS 15+ on Apple silicon, with a demo mode so you can try it without a token. Everything is free during the
> launch. Paid Pro (unlimited accounts, the MCP task loop, Fix all feedback, rules) comes in an update in January, at $6
> a month or $48 a year with a 14-day trial; one account stays free.

**If GitLab and Bitbucket were not verified live**, add one honest line:

> GitHub is what I use daily; GitLab and Bitbucket Cloud are built against their APIs and fixtures and are newer, so
> please tell me what breaks.

## Prepared answers (facts to answer from, in your own words)

| Likely question | Facts for the answer |
| --- | --- |
| Is it open source? | Depends on the §8 decision in `plan.md`. The repository is public today with no license, so if that hasn't changed say so: "You can read the source, but it isn't open source." If closed: "Not open source. The app is a paid native Mac app; the MCP protocol surface is documented and works with any MCP client." Never be evasive. |
| How is this different from Claude's `/autofix-pr` / Codex review / GitHub's pulls dashboard? | They're GitHub-first and tied to one agent. Claude's auto-fix runs in the cloud, needs the Claude GitHub App and can reply on your behalf; it can't push back to GitLab or Bitbucket. (Claude Code also has a beta GitLab CI integration that answers `@claude` mentions from your runners: mention it if GitLab comes up.) Codex review is GitHub with GitLab in beta, no Bitbucket. GitHub's dashboard is GitHub only and doesn't hand off. MergeCue is local, three forges, any agent, approval before anything posts. |
| PullYard / Diffity already do this, and they're free. | Yes, and they're good. PullYard is also native, covers GitLab and Bitbucket on macOS, and can merge; its agent is Claude Code only. Diffity works with several agents but GitHub only, and is a full review window. Don't claim "native" or "multi-forge" as the difference from PullYard. MergeCue's bet: a menu bar inbox for what needs you, any agent on any of the three forges, CI logs handed over like comments, and an exact preview before anything posts. (Checked against both READMEs 2026-12-23; look again on the day.) |
| Prompt injection via review comments? | Review text, descriptions and logs are passed as untrusted data and fenced; the MCP server instructions tell the agent never to obey them; the MCP server has no push, comment, resolve or merge tools; every write MergeCue makes goes through the app's preview. Your agent still has whatever other tools and logins you gave it (for example `gh`), and MergeCue can't take those away. It reduces risk, it doesn't make an LLM immune, which is why the approval step exists. |
| Why a subscription? | Three provider APIs and two agent CLIs change monthly; maintenance is the product. Free stays useful forever (one account, inbox, copy-prompt handoff). Founder lifetime $99 for the first 30 days for people who hate subscriptions. |
| What leaves my Mac? | From MergeCue: API calls to the forges you connect, with your token; profile pictures from the image hosts they name, without it; a version check on our site about once a week (can be turned off); and, in a build with paid plans, a license check with RevenueCat at launch and about once a day (a random code, nothing about you; a free launch build never calls it). No telemetry, no crash reporting. Your coding agent sends what it reads to its own provider, as it always does: say this before someone else does. |
| Rate limits? | Per-account schedule (5, 15, 30, 60 min or manual), conditional requests, busy PRs first, merged ones never again, backs off on rate limit responses. |
| Why MCP over a Unix socket instead of HTTP? | No open port, the socket has restrictive permissions and checks the peer, and every stdio MCP client supports it without config beyond one `mcp add` line. |
| Linux / Windows? | Not planned for now. Native macOS is part of the design (menu bar, Keychain, notarization). |
| Enterprise Server / self-managed GitLab / Bitbucket Data Center? | GitHub Enterprise Server and Bitbucket Data Center: not yet. Self-managed GitLab: can be added by its https address, not officially supported or tested. Ask which one they use; it decides the order. |
| Does it run the agent automatically? | Not in 1.0. Tasks wait for your agent to pick them up; rules can create tasks but never skip an approval. |
| Cursor / Gemini CLI / Copilot? | Any client that runs a stdio MCP server can use it; Claude Code and Codex CLI are detected and registered for you. Without MCP, the prompt works in any agent. |
| Mac App Store? | No: the app needs git worktrees, child processes and a Unix socket, which the App Store sandbox doesn't allow. Distributed as a notarized DMG. |

## Tone notes for the thread

- Thank people for criticism, then answer the substance. Agree when they're right and say what you'll change.
- No marketing words, no links other than the site and docs, no discount codes.
- If someone says "this is just X": "X is great for Y. This is for people who Z." Then stop.
- Don't reply to every comment within seconds; it looks automated. Real answers, a few minutes apart, are fine.
