# MergeCue launch backlog

The single list the launch work runs from. The 5-hourly routine ("MergeCue launch work") and every session working
on the launch pick the **first unchecked item they can finish in one sitting**, build it with tests, check it off
here (with the commit hash), and commit + push to `main`.

Sources: `docs/launch/security-audit.md` (S), `bug-perf-audit.md` (BP), `ux-audit.md` (B = launch blocker,
D/N = nice to have), `market-and-business.md` (M). Each item names its source so the details are one lookup away.

Rules for whoever picks an item:
- Read `CLAUDE.md` and the item's source section first. Verify the finding in code before fixing it.
- One item (or a few small related ones) per commit. Tests first-class: Swift Testing, deterministic, no network,
  never the real `~/Library/Application Support/MergeCue` or Keychain.
- `scripts/test.sh` must pass before committing. Commit and push straight to `main` (owner's choice, no PRs).
  Stage only your own files: other sessions may share this checkout.
- Owner-visible behaviour changes get a `DECISIONS.md` entry (next free D number).
- Never use an em dash in user-facing copy. No new third-party dependencies. No analytics (owner decision 2026-12-21).
- Items under "Owner only" are never done by an agent: list them in the run summary instead.

## Done
- [x] CI hang on 3-core runners (blocking pipe reads, SDK client spin) — b8ea0f4
- [x] Audits: security, bugs/perf, UX, market and business — b8ea0f4

- [x] Licensing core (`MergeCueLicensing`, D96) — 7881159
- [x] CI: runs on main finish instead of being cancelled — fac5d2b
- [x] Access-mode audit (`docs/launch/access-modes.md`) — 6a59d10
- [x] B2 em dashes in app copy + source-scanning test — 5efd3fa
- [x] Security fixes S-H1, S-M1..M3, S-L1, L2, L4, L6 (D98) — 5efd3fa
- [x] Bug/perf fixes BP-H1 (D97), M1, M2, M3, M4 (sheen), M5, M8..M10 — 5efd3fa
- [x] CI: process-timing tests in their own pass — 9eba3d6

## In progress (2026-12-21 orchestration session, build wave 1)
- [ ] Lane A: D1 review findings as draft inline comments; AM2 owner pastes the agent's answer
- [ ] Lane B: AM1 + AM3 agent integration setting (MCP / prompts only / no AI); AM4 token capabilities; licensing wired into the app
- [ ] Lane C: B5, B6, B9, N2 keyboard triage, "Fix all feedback"
- [ ] Website redesign on the app's design system (owner feedback: keep the first design's beauty, less AI-looking)
- [ ] Naming verdict (`docs/launch/naming.md`)

## Next (in order)
- [ ] README/TESTING/DECISIONS: refresh the stale "Blocked by access or platform" lists (notarization is done; GitHub and GitLab accounts are live on the owner's Mac)
- [ ] AM1 One engine-owned `AgentIntegration` setting (MCP / Prompts only / No AI); IPC refuses MCP calls unless MCP (access-modes.md change 1)
- [ ] AM2 Owner can paste the agent's answer into a task (user submitResult + engine submitOwnerResult) so setups without MCP still get previews, approval and posting (change 2)
- [ ] AM3 No AI mode hides AI actions, Tasks, AI mark, task rules, agent notifications; Prompts-only mode shows only the Without MCP tab (changes 3-4)
- [ ] AM4 Settings shows per account what the token can do; writes switch disabled when it can't write; permission 403s fall back to the browser (change 6)
- [ ] AM5 Provider fixes: Bitbucket scope header, bot-token warning (GitLab group / Bitbucket workspace), GitHub fine-grained read-only token link (change 7)
- [ ] AM6 GitHub SAML SSO "Authorize for <org>"; keep loading a PR when GraphQL refuses only the checks fields (change 8)
- [ ] AM7 Provider x setup test matrix (access-modes.md test matrix)
- [ ] B3 Plain-language agent registration status + "Fix registration" primary
- [ ] B1 (include the 3-way agent choice from AM1) Onboarding: Welcome (Connect GitHub / Explore demo) → Accounts → live Inbox; repos, agent, notifications just in time
- [ ] (needs the licensing core committed first) Wire licensing into the app: Settings › License pane (state, Upgrade button to the Paddle checkout, Restore), gates on connecting a 2nd account, MCP task loop, rules, Fix all; trial banner. Off unless configured.
- [ ] M feature 1: "Fix all feedback" — one task for every open thread + failing check on a PR, one approval sheet for all replies
- [ ] D1 Review findings back over MCP as draft inline comments the owner approves and posts (Codex-style)
- [ ] N2 Single-key triage (E done, S snooze, U read, F fix, O open, J/K move) + `?` cheat sheet
- [ ] B7 Clipped content in tabs, empty inbox, AI panels, narrow board, task review
- [ ] B8 shadowRoom/shadowRail on the 12 scroll views; 2× crop review on macOS 26
- [ ] B11 About / Help / Check for Updates menu items (update check: compare a version JSON on the website, no new dependency)
- [ ] B10 Regenerate all snapshots; snapshot tool uses a generic owner name (the website hero currently shows the owner's first name)
- [ ] M feature 5: morning digest notification + global hotkey polish
- [ ] M feature 2: browser sign-in (OAuth device flow) for GitHub and GitLab — code can land behind config; needs owner-registered OAuth apps to ship
- [ ] BP-M7 Reload cost grows with task history (prune terminal tasks, cheaper heartbeat)
- [ ] BP Split files over 600 lines (AppModel, InboxList, SettingsPanes, ChangeRequestPanel, TaskReview, PopoverView, mergecue-snapshots)
- [ ] N3..N14 UX nice-to-haves (see ux-audit.md §8)
- [ ] Website: fill placeholders once the owner gives domain/contact; screenshots from regenerated snapshots

## Owner only (agents list these, never do them)
- Buy/confirm the domain (mergecue.com is registered by an unknown party since 2026-06-30; mergecue.app / .dev were free on 2026-12-21) and the `mergecue` GitHub handle.
- Paddle seller account (confirm Brazil onboarding), RevenueCat project + public key, put keys in the app config.
- Approve final pricing (proposed: Free 1 account; Pro $6/mo or $48/yr; 14-day trial; $99 Founder lifetime for 30 days).
- Publish the website (host choice), privacy policy legal review, terms and refund policy.
- Register GitHub/GitLab OAuth apps for browser sign-in.
- Connect live GitLab and Bitbucket accounts for the live acceptance gate; authorize live test writes.
- Decide on an auto-updater (Sparkle would be a new dependency, which CLAUDE.md forbids today).
- Formal trademark search (USPTO, EUIPO, INPI) before paid marketing.
