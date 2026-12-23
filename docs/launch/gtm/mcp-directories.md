# MCP directories and Mac app directories

Research as of 2026-12-21. Nothing has been submitted. Every submission is an OWNER action (it needs an account,
publishes content, and some cost money). MergeCue's MCP server is unusual for directories: it is a closed-source
binary inside a notarized Mac app (`/Applications/MergeCue.app/Contents/MacOS/mergecue-mcp`), not an npm/PyPI/Docker
package, and it only works while the app runs. Most directories assume a public GitHub repo they can build. That
decides the order below.

## Summary

| # | Directory | Accepts MergeCue? | Cost | When | Needs |
| --- | --- | --- | --- | --- | --- |
| 1 | **Official MCP Registry** | Yes, metadata-only entry (no package, no remote) | Free | Mon Dec 28 | `mcp-publisher` CLI, namespace auth (domain or GitHub) |
| 2 | **mcpservers.org** (the wong2 awesome list's site) | Likely; a website link is accepted instead of a repo | Free (2-week review) or $39 (24 h) | Mon Dec 28 | Web form |
| 3 | **Claude "Submit your build"** | Yes (it's a showcase form, not a directory) | Free | Wed Dec 30 | Typeform; read its terms |
| 4 | **AlternativeTo** | Yes, once publicly released | Free | Mon Dec 28 | Account with verified email |
| 5 | **MacUpdate** | Probably | Fee unclear | Mon Dec 28 | Account, DMG URL |
| 6 | **Claude Code plugin directory** | Unclear; expect a manual review hold | Free (paid Claude plan to submit) | After a public repo + plugin exist | Public GitHub repo, plugin.json, README ≥ 40 words, LICENSE |
| 7 | **mcp.so** | Only with a public GitHub repo | $69 standard / $99 boost (paid now) | After a public docs repo exists | Repo URL |
| 8 | **Glama** | Not today (builds and runs the server in a container; ours needs the app) | Free | Ask on their Discord first | Public repo, license, `glama.json` |
| 9 | **punkpeye/awesome-mcp-servers** | Unlikely now (public repo + Glama listing required; ~8,450 open PRs) | Free | After Glama | PR |
| 10 | **Homebrew Cask** (official) | Not yet (self-submissions need 225 stars / 90 forks / 90 watchers or other notability evidence) | Free | Later | Own tap now |
| Skip | Smithery (now part of Arcade; self-serve publishing closed), PulseMCP form (paused; it will read the official registry when it reopens), appcypher list (archived), OpenAI/Codex plugin directory (local stdio plugins limited to approved partners), Claude Connectors Directory (remote HTTPS servers only), Setapp (see §10) | | | | |

**The single unlock:** a public `mergecue/mergecue` GitHub repo (README, docs, issues, releases, LICENSE for the docs
and plugin files only) opens rows 6 to 9 and gives the registry a `repository` field. See `plan.md` §8.

---

## 1. Official MCP Registry

Source: [registry docs](https://github.com/modelcontextprotocol/registry/tree/main/docs/modelcontextprotocol-io).
The registry is in preview (data resets possible), publishes instantly with no review, and moderators can take
entries down. Only `name`, `description` (≤ 100 chars) and `version` are required; `packages` and `remotes` are
optional. Live metadata-only entries exist, including a local server inside a desktop app's add-on, so a
metadata-only MergeCue entry is within current practice. Clients can't auto-install it; it is for discovery.

**Namespace choice:** `app.mergecue/mergecue` (proves the domain, looks official) needs a DNS TXT record or an HTTP
file on the domain. `io.github.mergecue/mergecue` needs the `mergecue` GitHub org and a GitHub login.
Recommended: the domain namespace.

**server.json (ready to use; owner fills the icon URL once the site is live):**

```json
{
  "$schema": "https://static.modelcontextprotocol.io/schemas/2025-12-11/server.schema.json",
  "name": "app.mergecue/mergecue",
  "title": "MergeCue",
  "description": "Hands PR review comments and CI failures from GitHub, GitLab and Bitbucket to your agent as tasks.",
  "version": "1.0.0",
  "websiteUrl": "https://mergecue.app",
  "icons": [
    { "src": "https://mergecue.app/assets/icon-256.png", "mimeType": "image/png", "sizes": ["256x256"] }
  ]
}
```

Add `"repository": { "url": "https://github.com/mergecue/mergecue", "source": "github" }` only if that public repo
exists. Check the schema version string with `mcp-publisher init` on the day; it generates the current one.

**Owner steps (Mon Dec 28):**

```sh
brew install mcp-publisher            # the registry's official CLI
cd "$(mktemp -d)" && cp <path>/server.json .
# Domain namespace, DNS method (needs OpenSSL 3 from Homebrew for Ed25519):
$(brew --prefix openssl@3)/bin/openssl genpkey -algorithm Ed25519 -out key.pem
# Derive the public key, add the TXT record "v=MCPv1; k=ed25519; p=<base64 public key>" at mergecue.app,
# or serve the same line at https://mergecue.app/.well-known/mcp-registry-auth (no redirect, < 4 KB).
MCP_PRIVATE_KEY=<hex private key> mcp-publisher login dns --domain mergecue.app
mcp-publisher validate                # dry run
mcp-publisher publish
```

Keep the private key out of the repo (password manager). Bump `version` with each app release that changes the tool
surface. (The exact key-derivation commands are in the registry's `authentication.mdx`; follow it on the day rather
than this sketch.)

## 2. mcpservers.org (wong2/awesome-mcp-servers)

The wong2 list takes no PRs; submissions go through [mcpservers.org/submit](https://mcpservers.org/submit). Free
plan reviewed within about 2 weeks; $39 premium within 24 h with a badge and a dofollow link.

| Field | Value |
| --- | --- |
| Name | MergeCue |
| Category | Developer Tools (alternative: Version Control) |
| Short description | Mac menu bar inbox for GitHub, GitLab and Bitbucket PRs; hands review comments and CI failures to your coding agent over a local MCP server. |
| Link | https://mergecue.app (or the public repo if it exists) |
| Official Registry name | app.mergecue/mergecue |
| Remote? | No (local stdio) |
| Email | the support address (never a personal one) |
| Plan | Free (recommended; launch-week speed isn't worth $39 here) |

## 3. Claude "Submit your build"

[claude.com/community](https://claude.com/community) links a "Submit your build" form; selected projects may be
featured on Claude's channels. Read the terms (linked from the form) before submitting: they may grant usage rights
to the submitted materials. Highest-leverage free Anthropic channel.

| Field (typical) | Value |
| --- | --- |
| Project name | MergeCue |
| One line | A Mac menu bar app that hands PR review comments and CI failures from GitHub, GitLab and Bitbucket to Claude Code over a local MCP server, with every reply approved by you before it's posted. |
| How Claude was used | Built with Claude Code from a written plan and an architecture contract (Swift 6, ~20 modules, ~1,950 tests), and it hands work back to Claude Code at runtime through `mergecue-mcp`. (Owner: make this your own account.) |
| Link | https://mergecue.app/mcp |
| Media | 30 s hero video + the handoff loop |

## 4. AlternativeTo

[alternativeto.net](https://alternativeto.net/faq): account with verified email, then "Suggest new application".
Rejects unreleased apps and "thin wrappers around someone else's AI model" (MergeCue runs no model, so describe it as
a PR inbox first). Backlog with no stated date.

| Field | Value |
| --- | --- |
| Name | MergeCue |
| Platforms | Mac |
| License | Freemium / Proprietary |
| Description (no links allowed) | MergeCue is a macOS menu bar app that keeps one inbox of pull requests and merge requests across GitHub.com, GitLab.com and Bitbucket Cloud: one account free, any number with Pro. It shows review comments, change requests and failed CI in one list with one notification per pull request, and can hand a comment or a failing pipeline to a coding agent such as Claude Code or Codex through a bundled local MCP server or a copy-paste prompt. Replies and patches are posted only after you approve them. Tokens are kept in the macOS Keychain and there is no telemetry. |
| Tags | pull-requests, code-review, github, gitlab, bitbucket, menu-bar, notifications, developer-tools, mcp |
| Alternative to (suggest) | Gitify, Trailer, PullYard, Pulltodo, Pullwalla, Unblockd, Graphite, GitKraken Launchpad |

Claim the developer page after approval.

**Free launch:** leave out ": one account free, any number with Pro" and pick the license "Free / Proprietary"; change both when
Pro arrives.

## 5. MacUpdate

[macupdate.com/help/submit-app](https://www.macupdate.com/help/submit-app) ("Add App" in the footer). Login may be
required; whether there's a fee is unclear (check before paying anything; skip if paid).

| Field | Value |
| --- | --- |
| Name (no version) | MergeCue |
| Download URL | the notarized DMG URL (Release lane) |
| Product page | https://mergecue.app |
| Price | Free (in-app Pro subscription $6/month or $48/year) |
| Short description | Your PR inbox for GitHub, GitLab and Bitbucket, one click from your coding agent. |
| Description | Use the AlternativeTo description, plus: "Free for one account. Pro adds unlimited accounts, the live MCP task loop, rules and Fix all feedback. 14-day Pro trial, no account needed. Demo mode with sample data." |
| Free launch | Price: Free. Instead of the plan sentences: "Free with every feature during the launch. Demo mode with sample data." |
| Version changes | First public release. |
| System requirements | macOS 15 or later, Apple silicon (M1 or later) |

## 6. Claude Code plugin directory (needs App lane work first)

Source: [plugin submission docs](https://claude.com/docs/plugins/submit.md). Submit at `claude.ai/directory/manage`
(paid Claude plan). Needs a public GitHub repo with `.claude-plugin/plugin.json`, a README of at least 40 words, and a
LICENSE file or `license` field. Approved plugins land in the community marketplace; the official one is curated.

**Constraint:** MCP commands in a plugin must run files inside the plugin folder (`${CLAUDE_PLUGIN_ROOT}`); our
server lives in `/Applications/MergeCue.app`. A small shim script that runs the app's binary will likely trigger a
manual review hold ("scripts the validator couldn't follow"). Still worth doing: the plugin's **skills** (how to
claim a task, report tests honestly, submit a result) make the handoff better even for users who installed via
`claude mcp add`. Fallback with no review: a self-hosted marketplace, `/plugin marketplace add mergecue/mergecue`.

Proposed for the App/Website lanes after launch, not by GTM.

## 7. mcp.so

[mcp.so/submit](https://mcp.so/submit): type (MCP Server), **public GitHub repo URL (required)**, name; description
and install config come from the README. Now paid: $69 (published immediately) or $99 (Launch Boost). Do it only if
the public repo exists and the free listings above have been done. The README needs the two `mcp add` lines and a
clear "requires the MergeCue Mac app" note.

## 8. Glama

[glama.ai/mcp/servers](https://glama.ai/mcp/faq) "Add MCP Server": repo URL, display name, description; automated
license, security and health checks build and run the server in a Debian container. Ours can't run without the Mac
app, so the check will fail. Ask on Glama's Discord whether a "requires a desktop app" listing is possible before
submitting.

## 9. punkpeye/awesome-mcp-servers

PR to README.md, alphabetical within a category (🔄 Version Control, 💻 Developer Tools or 🤖 Coding Agents). The PR
must link a Glama listing. Entry line, ready for when the repo and Glama listing exist:

```markdown
- [mergecue/mergecue](https://github.com/mergecue/mergecue) [![mergecue/mergecue MCP server](https://glama.ai/mcp/servers/mergecue/mergecue/badges/score.svg)](https://glama.ai/mcp/servers/mergecue/mergecue) 🏠 🍎 - Turns PR review comments and CI failures from GitHub, GitLab and Bitbucket Cloud into tasks your agent claims, with status reporting; replies post only after approval in the MergeCue Mac app.
```

(No Swift language emoji exists in their legend; leaving the language out is accepted.)

## 10. Homebrew and Setapp

- **Homebrew Cask (official):** needs notability (self-submissions 225 stars / 90 forks / 90 watchers, or other
  evidence), a stable versioned download URL from the developer, and Gatekeeper-clean (notarized is fine). Not at
  launch. **Now:** a tap, `mergecue/homebrew-tap`, with a `mergecue` cask pointing at the versioned GitHub Releases
  DMG, so the site can say `brew install --cask mergecue/tap/mergecue`. Release lane owns the cask file.
- **Setapp:** curated; 70% of membership revenue by usage (up to 90% with partner fees); requires the Setapp
  framework and forbids your own licensing, trials and update frameworks; payouts lag ~2 months. A background menu
  bar tool earns little on usage-weighted payouts and would need a separate build. **Not now**; revisit after
  launch numbers, possibly via Setapp's single-app distribution if available.
