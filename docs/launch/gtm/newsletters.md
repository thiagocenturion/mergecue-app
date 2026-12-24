# Newsletters

Research as of 2026-12-21. Most newsletters slow down or skip the holiday fortnight, so pitches go out **Mon Jan 18**.
Editorial pickup is rare and slow; a strong Show HN or PH day is what most curators actually read. Never pay for
placement in launch week. Send from the support address, never a personal one. One email per newsletter, plain
text, no attachments (link the press kit page instead), no follow-up sooner than 7 days, at most one follow-up.

| Newsletter | Path | Fit | Send |
| --- | --- | --- | --- |
| **Console.dev** | Email `hello@console.dev` (no form). Criteria: developer is the primary user, self-service signup, fits a normal workflow, maintained, documented, fast, secure. No sponsored reviews. The "Beta" slot is only for pre-1.0 or labeled beta. | High: a developer-first tool with a free tier and no sign-up. Mac-only is a minus, not a stated exclusion. | Jan 18 |
| **iOS Dev Weekly** | "Submit a Link" at `suggest.iosdevweekly.com`. Fridays. Scope: Swift and Apple platform development. | Medium: submit an engineering post (Swift 6 menu bar app with a bundled MCP server) rather than the product page. | Jan 18, after the blog post exists |
| **TidBITS** | Email pitch; subject starts with `PITCH`, then the app name and a plain description with no adjectives (their published guidance). | Medium: Mac-native audience, some developers. | Jan 18 |
| **MacStories / Club MacStories** | Short tailored email + link to a press kit; silence isn't a no. | Low to medium: power-user Mac audience, fewer devs. | Jan 18 |
| **Ben's Bites** | Community submissions at `news.bensbites.com`; votes feed the daily. | Medium: AI tools audience. | Jan 18 (PH day Jan 26 again if allowed) |
| **Agentic-coding newsletters** (Vibe Coding Weekly, Claude Code Daily Digest, This Week in Agents, AI Coding Daily) | No submission paths; reply to an issue or message the author. | High audience fit, small lists. | Jan 19 to 21 |
| **TLDR (Dev / AI)** | No editorial submission; paid only (ads via tldr.tech/advertise, ~$3,500 per main slot, *secondhand*). Editorial picks come from HN/blog traction. | Skip paid. | Organic only |
| **Changelog News** | `changelog.com/news/submit` excludes commercial products ("Sponsorship is your path"). A technical write-up might pass as news. | Only the engineering post. | Jan 19 with the blog post |
| **Hacker Newsletter, Pointer, Latent Space/AINews, The Neuron** | No submission paths; driven by HN/X/Reddit traction. | Organic only | |

---

## Console.dev

**Subject:** MergeCue: PR review comments and CI failures, handed to your coding agent (macOS)

> Hi Console team,
>
> MergeCue is a macOS menu bar app for developers who review and fix pull requests across GitHub.com, GitLab.com
> and Bitbucket Cloud. It keeps one list of what needs you, and hands a review comment or a failing pipeline to the
> coding agent you already use (Claude Code, Codex CLI or any stdio MCP client) through a bundled local MCP server,
> or as a self-contained prompt where MCP isn't allowed. The agent's patch, test runs and drafted reply come back for
> review; nothing is posted until the developer approves the exact text.
>
> Against your criteria: self-service (download, no account; demo mode runs the real app on sample data, no token
> needed), developer is the only user, documented setup (one `claude mcp add` or `codex mcp add` line), no
> telemetry, tokens in the Keychain, review text passed to the agent as untrusted data, no publish tools on the MCP
> side. Free for one account; Pro is $6/month.
>
> Site: https://mergecue.app
> Press kit: https://mergecue.app/press (or the link the Website lane chooses)
>
> Happy to answer anything or send a Pro code for testing.
>
> Thanks,
> The MergeCue team
> [support address]

## iOS Dev Weekly (Submit a Link)

**Link:** the launch blog post (see `seo.md`), not the homepage.
**Note field:** "How a Swift 6 menu bar app bundles a stdio MCP server that talks to the app over a Unix socket, and
treats review comments as untrusted input for coding agents. Disclosure: I build the app."

## TidBITS

**Subject:** `PITCH: MergeCue, a Mac menu bar inbox for pull requests that hands review comments to a coding agent`

> Hello,
>
> MergeCue is a new menu bar app for software developers (macOS 15+, Apple silicon). It lists pull request review comments and failed
> builds from GitHub, GitLab and Bitbucket in one place and can pass each one to a coding assistant such as Claude
> Code or Codex. Replies are posted only after the developer approves them. It has no telemetry and keeps account
> tokens in the Keychain. Free for one account; Pro is $6 per month or $48 per year.
>
> Website and download: https://mergecue.app
> Press kit: [link]
>
> I can provide a Pro code and answer questions.
>
> Regards,
> The MergeCue team

## MacStories

**Subject:** MergeCue: a native menu bar app for developers' pull requests and their coding agents

> Hi,
>
> I know developer tools are a niche for MacStories, so I'll be brief. MergeCue is a SwiftUI menu bar app (macOS
> 15+) that turns review comments and failed CI from GitHub, GitLab and Bitbucket into one quiet list, and hands
> each item to the coding agent the developer already uses. It leans on very Mac things: a menu bar popover with
> keyboard triage, notifications that replace themselves per pull request, the Keychain, notarized distribution and
> a demo mode that runs the real app on sample data.
>
> Press kit with screenshots and a short video: [link]. A Pro code is yours if you'd like to try it.
>
> Thank you,
> The MergeCue team

## Agentic-coding newsletter authors (reply or DM)

> Hi, I read [issue/topic]. I built MergeCue, a Mac menu bar app that hands PR review comments and CI failures from
> GitHub, GitLab and Bitbucket to Claude Code or Codex over a local MCP server, with every reply approved by the
> developer. If it's useful for your readers, here's a 30 s demo: [link]. Happy to send a Pro code. No pressure
> either way.
