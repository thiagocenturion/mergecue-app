# MergeCue: what we sell, why it matters, how to say it

The pain (from `market-and-business.md`): developers who work across GitHub, GitLab and Bitbucket and use a coding
agent lose their day to noticing and copying. Review comments and red CI land in three websites and an email pile;
getting one of them to the agent means pasting the comment, the file, the line, the branch and the log by hand. The
agent's answer then lives in a terminal, and posting the reply means going back to the provider again. Each step is
easy; together they break flow dozens of times a week.

Positioning: one menu bar inbox for every pull request you own or review, on GitHub, GitLab and Bitbucket, that hands
the work to the agent you already use and brings the result back for your approval. Local-first, no telemetry, no AI
model of our own.

## Built (status as of 2026-12-21)

| Feature | Pain it removes | How to sell it | Tier |
| --- | --- | --- | --- |
| One inbox for GitHub, GitLab and Bitbucket (menu bar + window, boards, threads, diffs, CI) | Three websites, notification noise, missed comments | "Everything that needs you, from every provider, one click from your menu bar." | Free: 1 account. Pro: unlimited |
| Fix with AI (MCP or copy-prompt handoff) | Pasting comment, file, line, branch and log into the agent | "One click gives Claude Code or Codex the thread, the diff and the failing log." | Free: copy prompt. Pro: MCP task loop |
| Fix all feedback | One PR with five comments and a red check means five handoffs | "Every open comment and failing check on your PR in one list. Uncheck what you don't want; the rest is one task, approved in one sheet. With MCP or without." | Pro |
| AI review findings as draft inline comments | Agent reviews end in a terminal you have to copy from | "Your agent reviews the PR; its findings land on the diff as drafts you edit, discard or post." (Codex-style, but any agent, any provider) | Pro |
| Approval gate for every remote write | Fear of an agent posting or pushing on its own | "Edit the reply if you like, then approve the exact text. Nothing is posted without you. Push and merge are never offered." | All |
| Works with your company's rules: MCP / Prompts only / No AI | Companies that forbid MCP or AI tools can't adopt AI-first tools | "Allowed to use MCP? Great. Prompts only? Fine. No AI at all? MergeCue is still the best PR inbox on the Mac." | All |
| Paste the agent's answer (no MCP needed) | Without MCP, the agent's reply never comes back | "Paste what your agent said; MergeCue turns it into a reply you approve and post." | All |
| Read-only tokens handled gracefully; GitHub SSO "Authorize for org" | Locked-down orgs break most tools with raw 403s | "Read-only token? Every action falls back to the provider page. SSO org? One click to authorize." | All |
| Keyboard triage (E done, S snooze, U read, F fix, O open, J/K) | Mouse-heavy triage | "Clear your review queue without touching the mouse." | All |
| Rules (e.g. failed CI creates a task) | Repeating the same handoff by hand | "Teach it once: red CI on your pull request becomes a task for your agent." | Pro |
| Local-first security (Keychain, no backend, no telemetry, untrusted text fenced, read-only review agents) | Security review blocks third-party AI tools | "Your tokens never leave your Mac. No telemetry, no backend, no AI of ours. Review agents run read-only." | All |
| Screen guides: each screen's use cases with a video, once, and again from ? | Features spread over six screens that nobody discovers | "Every screen shows you what it can do, once. Then it gets out of the way." | All |
| One count, honest status, demo mode | Not knowing what's real | "Try it with the built-in demo before connecting anything." | All |

## Next (highest value first)

1. **Browser sign-in (OAuth device flow) for GitHub and GitLab**: removes the token-pasting step that loses people
   at onboarding. Needs owner-registered OAuth apps.
2. **3-step onboarding** (Connect GitHub / Explore demo, accounts, live inbox): time to value under a minute.
3. **Morning digest**: one calm notification with what needs you today. Sells the "stay in flow" promise.
4. **Opt-in unattended runs** (rule starts the agent headless when CI fails): the "it fixed itself while I slept"
   moment. Needs a verified agent runtime and the owner's approval.
5. **Live GitLab and Bitbucket verification**: the multi-provider promise must be proven on real accounts before
   paid launch.
6. **Update check** (version JSON on the website; no new dependency) and About/Help menu items.

## Explicitly not building (weak ideas)

In-app agent chat (competes with Cursor/Claude Code/Codex, needs model billing, breaks no-telemetry), our own AI
model, usage caps on Free (would need tracking), analytics (owner decision), team plan with a backend (later, if
teams ask).
