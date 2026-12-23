# Press kit

For a `/press` page on the site (Website lane) and for pitch emails. Facts are as of the 1.0 build; Release lane to
confirm the bracketed items. No personal name or email of the owner anywhere; contact is the support address.

## Boilerplate

**Short (25 words):** MergeCue is a Mac menu bar app that hands pull request review comments and CI failures from
GitHub, GitLab and Bitbucket to the coding agent you already use.

**Medium (60 words):** MergeCue is a native macOS menu bar app for developers who work with pull requests on
GitHub.com, GitLab.com and Bitbucket Cloud. It keeps one quiet list of what needs attention and hands a review comment
or a failing pipeline to Claude Code, Codex or any MCP-capable agent. The agent's patch and reply come back for
review, and nothing is posted without the developer's approval.

**Long (120 words):** MergeCue is a native macOS menu bar app for developers who review and fix pull requests across
GitHub.com, GitLab.com and Bitbucket Cloud. It replaces three websites and an inbox full of notification email with
one list of what needs you, one notification per pull request. When a reviewer asks for changes or CI fails, one
click hands the exact thread, diff and log to the coding agent the developer already pays for, such as Claude Code or
Codex CLI, through a bundled local MCP server or a self-contained prompt. The agent's patch, the tests it ran and a
drafted reply come back to MergeCue for review; nothing is posted, resolved or applied until the developer approves.
MergeCue runs no AI model, has no telemetry and keeps tokens in the macOS Keychain.

## Fact sheet

| | |
| --- | --- |
| Product | MergeCue |
| Slogan | PRs move forward. You stay in flow. |
| Category | Developer tool, macOS menu bar app |
| Launch | December 27, 2026 (version 1.0) |
| Platform | macOS 15 or later, Apple silicon (M1 or later) |
| Distribution | Direct download, signed and notarized by Apple (not on the Mac App Store: it needs git worktrees and a local socket the sandbox doesn't allow) |
| Providers | GitHub.com, GitLab.com, Bitbucket Cloud; one account on Free, any number on Pro (free launch: any number). Self-managed GitLab can be added over https but isn't officially supported yet. Not yet: GitHub Enterprise Server, Bitbucket Data Center |
| Agents | Claude Code and Codex CLI detected and set up automatically; any stdio MCP client; a copy-paste prompt for any other agent |
| Modes | MCP and prompts, Prompts only, or No AI (one switch, for company policies) |
| Pricing | Free: one account, inbox, copy-prompt handoff. Pro: $6/month or $48/year, unlimited accounts, live MCP task loop, rules, Fix all feedback. 14-day Pro trial with every download, no card, no account. Founder lifetime $99 until January 26, 2027. **Free launch instead:** 1.0 is free with every feature. Pro arrives in an update in January: $6/month or $48/year, with a 14-day trial; Founder lifetime $99 for the first 30 days after that. |
| Privacy | No telemetry, no analytics, no crash reporting, no account, no server in between. Tokens in the macOS Keychain. Data stays on the Mac. |
| Safety | Remote writes off by default; every reply, resolved thread and applied patch waits for approval of an exact preview; push and merge never offered; with MCP, the agent works in a separate git worktree; review text passed to agents as untrusted data |
| Built with | Swift 6, SwiftUI with a small AppKit bridge, SQLite, the official MCP Swift SDK |
| Website | https://mergecue.app |
| Contact | [support address] |
| Developer | [legal entity name, Legal lane] |

## Quotes (attributed to "MergeCue's developer"; owner can sign them later)

- "The fix for a review comment usually takes two minutes. Getting it to the agent took twenty. MergeCue does the
  noticing and the copying, and leaves the judgment with you."
- "Coding agents got good at fixing things. They still shouldn't be the ones deciding what gets posted on your
  team's pull request. In MergeCue, nothing leaves your Mac without your approval."
- "Most teams don't live on one forge. Bitbucket at work, GitHub on the side, GitLab for a client: that's the
  developer we built MergeCue for."
- "We don't sell AI. You already pay for a great coding agent. MergeCue makes sure it gets the right context, and
  that you get the last word."

## Assets (paths in the repo; the press page links the published copies)

| Asset | File | Size |
| --- | --- | --- |
| App icon (source) | `Design/MergeCue-AppIcon.png` | 1254x1254 PNG |
| App icon (web) | `mergecue-web/site/assets/icon-256.png` | 256x256 |
| Menu bar glyph | `Design/menubar/menubar-glyph.svg`, `menubar-glyph-alert.svg` | vector |
| Main window, light/dark | `mergecue-web/site/assets/inbox-light.webp`, `inbox-dark.webp` | 1800x1138 |
| Popover, light/dark | `mergecue-web/site/assets/popover-{light,dark}.webp` | 613 wide |
| Agent handoff, light/dark | `mergecue-web/site/assets/handoff-{light,dark}.webp` | 1400 wide |
| Patch review, light/dark | `mergecue-web/site/assets/review-{light,dark}.webp` | 1400 wide |
| Social card | `mergecue-web/site/assets/og-image.jpg` | 1200x630 |
| Full-resolution renders | `swift run mergecue-snapshots --only marketing` (PNG, light and dark) | window size |
| Demo video (30 to 60 s) | to record, see `assets-needed.md` | 1920x1080 MP4 |

All screenshots use Harborline, a fictional company, from MergeCue's demo mode, and are labeled as sample data.

**Trademark line for the press page:** GitHub, GitLab, Bitbucket, Claude, Claude Code, Codex and macOS are
trademarks of their respective owners. MergeCue is not affiliated with or endorsed by them.
