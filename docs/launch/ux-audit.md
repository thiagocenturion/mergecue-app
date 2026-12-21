# MergeCue launch UX audit

Date: 2026-12-21 · Scope: Sources/MergeCueUI, docs/evidence/snapshots (light + dark), README, PLAN §4, DECISIONS D60–D95.
Method: every snapshot reviewed visually; findings confirmed in code where possible. No source changed, nothing built.

> **Evidence caveat.** 47 of the 74 light snapshots (all popover, onboarding, task, settings, rules, connect-sheet and
> `1-`…`4-` hero shots) were last rendered **2026-09-28**, before D45–D95. They still show "Waiting for agent / AI
> working" sections, the old sidebar, "Demo data" vs "Preview data" etc. Findings on those screens were re-checked
> against current code; regenerate them (`swift run mergecue-snapshots`) before any landing page or store asset.
> Snapshots render the macOS 15 fallback (no Liquid Glass), so **glass shadows on macOS 26 have never been visually
> QA'd** (see V1).

Sizes: S ≤ half a day · M 1–3 days · L ≥ 3 days.

---

## 0. Benchmark: what the best-in-class do that matters for MergeCue

| Product | What they nail | Lesson for MergeCue |
| --- | --- | --- |
| **Codex desktop app, review pane** | A Git diff of the agent's worktree with hover-`+` inline comments; `/review` findings land *inline on the diff lines*; PR comments appear beside the diff (via `gh`). The review result lives in the app, not in a chat transcript. ([OpenAI docs](https://developers.openai.com/codex/app/review)) | MergeCue's "Review with AI" ends at "Your agent reports its findings in its own session". The loop is open. Closing it (findings back into MergeCue as draft inline comments you approve and post) is the single biggest differentiator available (D1 below). |
| **Graphite PR inbox** | Fixed, opinionated sections (Needs your review / Returned to you / Approved / Waiting / Drafts / Merging), stack-aware rows, keyboard-first, every row shows CI + review state at a glance. | MergeCue's Reviews lanes and stacks (D53, D74–D75) already match this. Gap: no single-key triage and no "Returned to you" framing in the popover. |
| **GitHub notifications** | Reason per row (review requested, mention, CI), **Done (E)**, Save, Unsubscribe, saved filters, inbox zero as the goal. | MergeCue's check mark = Done, snooze exists but is buried in the detail's ••• menu. Keyboard `E` / `S` / `U` are missing. |
| **Linear inbox** | Two-pane triage with instant preview, one key per action (snooze H, read/unread U, delete ⌫), grouped by issue, "caught up" state that feels rewarding. | MergeCue groups by PR (D46) and has the two-pane layout. Missing: per-row keys, snooze presets in the row, a rewarding zero state. |

Positioning implied by the benchmark: **"Graphite's inbox + Codex's review pane, for every provider, wired to the
agent you already use."** GitButler competes on branch management; MergeCue should stay out of that and own the
*review conversation → agent → approved reply* loop across GitHub, GitLab and Bitbucket.

---

## 1. First-run onboarding (time to value)

Current flow (OnboardingView.swift): **6 steps** Welcome → Connect accounts → Repositories → Coding agent →
Notifications → Done. Value (a populated inbox) appears only after the wizard closes.

Problems
1. **Too many steps before value.** Repository mapping and agent registration are only needed the first time a user
   hands work to an agent, and since D60 the *Without MCP* prompt works with zero setup. Yet both block the path to the
   inbox.
2. **Connecting is token-paste heavy.** GitHub has "Use my GitHub CLI login" (good), but it shares the sheet with a
   wall of scope text. GitLab/Bitbucket are token-only with scopes explained in prose (and em dashes).
3. **No way to try it.** Demo mode exists (Settings › General › Demo mode) but is not offered on the Welcome step or the
   empty popover. A visitor from the landing page with no PRs today sees an empty app.
4. **Agent step leaks developer internals.** "Registered with a different command (~/Library/Developer/Xcode/De…"
   badge truncates a DerivedData path; two gradient "Review setup…" CTAs plus the gradient "Continue" (three primaries,
   against the one-primary rule).
5. Welcome copy promises **"No telemetry."** This conflicts with the planned Mixpanel integration (see B4).

Proposed flow (3 screens, value in under 60 s):
1. **Welcome**: value prop + two buttons: *Connect GitHub* (primary, runs the `gh` import directly when `gh` is
   logged in, else opens the sheet) and *Explore with demo data* (secondary). Small links for GitLab / Bitbucket.
2. **Accounts** (only if they chose connect): provider cards, `gh` one-click first, token form collapsed behind
   "Use a token instead". Scopes as a checklist with a copyable scope string, not prose.
3. **Inbox, live**, with a dismissible coach card: "Next: hand a comment to your agent". Repositories, agent
   registration and notifications become **just-in-time**: the first *Fix with AI* opens the handoff panel on
   *Without MCP* (works now), with an inline "Map checkout" row and "Connect Claude Code for live status" upsell to
   MCP. Notifications permission is asked the first time the inbox has a Needs-you item.

Keep the full wizard available from Settings › General ("Run setup again").

---

## 2. Screen-by-screen findings

### Menu bar popover (PopoverView.swift, PopoverRowView.swift, PopoverPullRequests.swift)
- Good: three sections, provider + repo + age per row, account problem strip, keyboard ↑↓/↩/⌘↩, Esc closes.
- Every row carries its own outlined/gradient action ("Fix with AI", "Draft reply" glow); in a list of 7 they compete.
  Show the action on hover/selection only, keep one visible text button per *section* ("Fix all with AI" is not
  needed; just quieter rows). Files: PopoverRowView.swift.
- Row lacks the `.isButton` trait (PopoverRowView.swift:82 only adds `.isSelected`). VoiceOver reads it as text.
- Header subtitle "Your PRs at a glance" duplicates nothing useful; use it for the sync line instead and drop the
  separate "Synced 2 min ago" so the header is one line shorter (more rows above the fold).
- Empty/onboarding prompt (OnboardingPrompt) offers only "Connect an Account…". Add "Explore with demo data".
- No current snapshot of the tabbed popover (Inbox / PRs / Reviews, D48/D54) exists. Render one: it is the hero shot.

### Inbox (InboxList.swift, InboxDetail.swift, ApprovalViews.swift)
- **Count mismatch on one screen**: sidebar badge "Inbox 5", headline "7 items need your attention", tile "Needs you 7".
  Sidebar counts only attention-sourced items (Sidebar.swift:54), headline counts all of `sections.needsYou`. Users
  will read it as a bug. One number, one definition (B5).
- Approval cards use a filled green "View" button per card, which reads as the primary action of the screen. Make it a
  plain text/secondary button; the whole card is already tappable (D51).
- Stat tiles (Needs you / In progress / Ready) take ~140 pt of prime height and are not interactive filters in the
  snapshots. Either make them the section filter (click = scroll/filter) or shrink to a one-line summary.
- Empty state ("No new activity") is good copy, but the detail column shows a large "Select an item" placeholder. When
  the inbox is empty, use the right column for "Reviews waiting on you (N)" / "Your PRs ready to merge" shortcuts.
- `Show Read Items` button is cut by the window bottom edge in window-inbox-empty (hard line). Pin it inside the
  scroll content or give the list bottom margin.
- Snooze only lives in the detail's ••• menu (ChangeRequestPanel.swift:475). Add it to row hover actions and a key.

### Reviews board / Pull requests board (Window/Board/*, Window/Reviews/*)
- Strong: lanes with explanations ("Review requested, or re-approval needed after a push"), stacks drawn as a trunk,
  CI/approval/diff-size chips, grid/list per block, archive + Undo (D89–D94).
- **Whole-list focus ring**: when the list has focus and no selection, `KeyboardListModifier` strokes a 2 pt accent
  ring around the entire scroll area (KeyboardList.swift ~40). In window-board-reviews and
  window-board-prs-archived-undo it looks like a giant blue frame around the board. macOS lists show focus via the
  selection highlight, not a container ring. Select the first row on focus, or draw the ring only on keyboard-initiated
  focus (`.focusEffect` semantics) (B6).
- Rate-limited banner renders as a big glass card *inside* the board (window-board-prs-*), pushing all cards down by
  ~170 pt. Show provider status as a compact inline strip under the filters (same as the popover's
  AccountProblemsStrip).
- "New Group" + grid/list toggle + per-block grid/list toggle + per-block ••• = four controls of similar weight in the
  header area; per-block toggles could move into the block ••• menu.
- Detail panel slides over (D87) but at narrow widths the floating "Self-review with AI" bar cuts the Reviewers card in
  a hard line (window-board-narrow). Add a bottom content margin equal to the bar height plus a fade.

### Pull request detail (ChangeRequestPanel.swift, ThreadView.swift, DetailTabsView.swift)
- Good: Conversation / Files / Checks / Timeline, code context above threads (D76), task strip on top, open-in-editor.
- Detail tab bar truncates the last tab with a hard cut ("Code suggestion fr", window-inbox-tabs) and the close-all ⊗
  sits on top. Add a trailing fade mask or overflow menu; titles should ellipsize, not clip.
- Repo name middle-truncation in the header ("acme/p…ents-api", "ac…s-api" at larger text) hides the most
  identifying part. Truncate the owner, keep the repo name: `…/payments-api #42`.
- "No review threads yet." is bare body text; give it the standard empty-state treatment (icon + one line + action
  such as "Self-review with AI").

### Review with AI / Address / Write tests panel (ReviewAIPanel.swift, AgentHandoffPanel.swift)
- The panel's main actions ("Open in Claude Code", "Copy prompt") sit at the bottom of the scroll content and are cut
  off in window-review-handoff and window-own-pr-thread-panel. Pin an action bar at the panel bottom (like the task
  review footer), with one primary.
- Step "1 Open in your coding agent" with no step 2 is odd. Either show the full 3-step loop (Open → Agent works →
  Review findings here) or drop the number.
- **Loop doesn't come back.** "Your agent reports its findings in its own session." See D1.

### Tasks list / handoff / review (Window/Tasks/*)
- Tasks list: clear grouping (Ready for review / Needs your decision / Active / Finished) and status chips. Task IDs
  (`mc_r7vq2m`) on every row are noise for humans; move to the detail.
- Handoff (TaskHandoff.swift): good "Context ready" checklist and progress track. The registration warning prints a
  full DerivedData path in orange while "Open in Claude Code" stays the gradient primary, so the user is invited into a
  handoff that will fail. When registration is mismatched, make **Fix registration** the primary and demote Open (B3).
- Task review (TaskReview.swift): solid "Apply reviewed patch / Discard / Publish changes" footer with honest copy.
  Two defects: (a) **test success line painted red**: `LogExcerptView.isFailure` matches "fail" in
  "Executed 48 tests, with 0 failures" (DiffView.swift:246) (B9); (b) the log is labeled "CI output" even when it is
  the agent's local test run; label it "Test output, reported by the agent (untrusted)". The right column's last card
  is cut flat by the column's scroll bounds (window-review-tests); add bottom content margin.
- Task review swaps the app sidebar for an activity timeline (Sep snapshot). If still true, users lose global
  navigation; keep the sidebar and put the timeline in the inspector.

### Rules (RulesScreen.swift, RuleEditorSheet.swift)
- Clear agent-proposed rule card with Activate / Edit / Reject. Rules is a power feature occupying a top-level nav slot
  with a badge; fine for launch, but consider showing pending proposals in the Inbox and moving Rules under Settings
  later.

### Settings (SettingsScreen.swift, SettingsPanes.swift, AgentSetup.swift, ConnectAccountSheet.swift)
- Settings lives inside the main window as a sidebar destination. ⌘, works (MergeCueAppDelegate.swift:287), so this
  is acceptable, but HIG expects a separate Settings window with a toolbar of panes. Not a blocker; note for 1.1.
- Agents pane: "Remove registration…" and "Copy command" next to a done step; the "Verify" button looks disabled
  (grey) even when enabled.
- Connect sheets: scope text is prose with em dashes; "Connect" is disabled-looking until a token is typed, fine, but
  the CLI import should be the visually primary path.

---

## 3. Empty, loading and error states

| State | Where | Verdict |
| --- | --- | --- |
| No accounts | popover, onboarding | OK; add demo entry point. |
| No new activity | Inbox | Good copy; detail column wasted (see §2). |
| Credentials expired / offline / rate limited | popover strip, board banner | Popover strip is excellent (per account, Reconnect inline). Board banner is oversized. |
| No review threads | PR detail | Unstyled text. |
| Agent not found / not registered | Settings › Agents | Accurate but technical; needs a "Fix" action, not a path. |
| Task blocked / stale / failed | Tasks | Good, specific reasons. "The agent couldn't finish" in red on the list is clear. |
| Loading | everywhere | Not visible in snapshots. Verify there's a skeleton for first sync (a blank inbox for 5–20 s on first connect looks broken). Render a `first-sync` snapshot. |

---

## 4. Copy: em dashes in user-facing strings (owner rule)

Found in Sources (excluding comments). Fix all in UI-reachable strings; rewrite, don't swap for a hyphen.

MergeCueUI
- Components/DiffView.swift:214 `"CI output — untrusted"` → "CI output (untrusted)"
- Components/ThreadView.swift:463 `"Untrusted — shown as data"` → "Untrusted. Shown as data."
- Window/Settings/ConnectAccountSheet.swift:104, 258, 268, 269, 270 (Keychain note, scopes "Metadata — Read",
  "Pull requests — Read and write", api scope, write:pullrequest)
- Window/Settings/AgentSetup.swift:130, 182, 213 ("…detect again — or copy…", "Command copied — run it yourself…")
- Window/Settings/SettingsPanes.swift:597 (a lone "—" placeholder for "off"; use "Off")
- Window/Tasks/TaskReview.swift:311, 600, 691
- Window/Tasks/TaskHandoff.swift:190, 326
- Window/Onboarding/OnboardingView.swift:159, 305, 341
- Window/Rules/RulesScreen.swift:37 ("No rules yet — start from a template below.")
- Popover/PopoverRowView.swift:79 (tooltip)
- Backend/RepositoryDirectory.swift:77, 85
- Backend/Presentation.swift:352, 362, 366, 370 (context rows: "Blocked — map a safe checkout", "Not mapped — …")
- Backend/UIFormat.swift:157 (`"—"` for a missing SHA; use "none")
- Backend/Engine/EngineBackend+State.swift:71 (demo warning)
- Preview/* (PreviewBackend+Commands.swift, +ReviewGate.swift, PreviewTasks.swift, PreviewState.swift and fixture
  comments) render in Preview/Demo mode and in marketing screenshots; fix the app-authored messages. Fixture
  *comment bodies* written as other people's text can keep them, but the hero screenshot shows
  "Thanks — switched to full jitter" (PreviewTasks.swift:194) as a proposed reply: change it.

Outside MergeCueUI but shown in the UI (report to their owners):
- MergeCueEngine: `blockedCheckoutPrefix` messages (Checkout.swift:186, Previews.swift:143, Perform.swift:213),
  Rules.swift:12 `unattendedExecutionNote`, TaskCreation.swift:82, AgentWriteHandlers.swift:290 (notification body
  "Review it in MergeCue — nothing was published.").
- MergeCueSync AttentionDeriver.swift:225 joins check summaries with " — " (appears in inbox subtitles).
- MergeCueNetworking KeychainCredentialStore.swift:128 Keychain item label (visible in Keychain Access).

Other copy notes
- Same banner, two texts: "You can turn this off from the tab bar." vs "…in Settings." (window-review-handoff vs
  window-board-narrow). Pick one.
- "Demo data" vs "Preview data" are two badges for two modes; end users only ever see Demo. Make sure release builds
  can't show "Preview data" and the label reads "Demo data" everywhere a user can reach.
- "AI working" vs "In progress" (D45) still appear together in older surfaces; grep for leftovers after regenerating.

---

## 5. Accessibility

Good foundation: 193 `accessibilityLabel`s, combined elements on cards, spoken ages, `.isHeader` on section titles,
`scaledFont` + in-app text size, reduce motion/transparency respected (39 references), 2 pt focus ring meeting 3:1.

Gaps
- A1. Popover rows missing `.isButton` (PopoverRowView.swift:82). S.
- A2. Larger text: key identifiers middle-truncate ("ac…s-api #42", "Synced 2 min…", "Roman requested chan…").
  Allow 2-line titles at large sizes and truncate owner before repo. Files: ChangeRequestPanel.swift header,
  Sidebar.swift footer, InboxList.swift row. S.
- A3. Contrast on glass over the aurora gradient: secondary text (`Theme.textSecondary`) on tinted glass cards and the
  amber "Rate limited" text on light glass need a measured check in both appearances on macOS 26 (snapshots only
  cover the solid fallback). M.
- A4. No single-key triage for keyboard users (and VoiceOver custom actions don't include snooze/done on inbox rows).
  See N2. M.
- A5. The whole-list focus ring (B6) also confuses VoiceOver users who rely on the visual cursor; selection-follows-
  focus fixes both.

---

## 6. macOS HIG consistency

- Menu bar app: LSUIElement with Dock icon only while the window is open, status item menu with Refresh / Pause
  Notifications / Pause Auto-Sync / Settings… ⌘, is correct.
- Missing for launch: **"Check for Updates…"** (no updater exists; for a direct-download app this is expected in the app
  menu and the status menu), **"About MergeCue"** in the app menu (About is a Settings pane), and a **Help** menu
  with a link to docs/support. M (updater itself is outside UI).
- Main window: uses a custom floating sidebar and custom title area rather than `NavigationSplitView` + toolbar. Fine
  stylistically (owner decision D48), but keep standard window behaviors: ⌘1–⌘6 nav (present), ⌘W closes a tab
  (present), ⌘F should focus search (only ⌘K today; add ⌘F as an alias), ⌘R refresh (present).
- Settings in-window vs separate window: acceptable for v1 (see §2).

---

## 7. Visual polish and clipped shadows

- V1. **Liquid Glass shadows not QA'd.** CardView's fallback intentionally drops shadows, so snapshots can't show the
  clipped-shadow bug. On macOS 26, `glassCard`/`glassShape` content sits in scroll views that do **not** use
  `.shadowRoom()`: ChangeRequestPanel.swift:34, PopoverView.swift:118, TaskReview.swift:27/165/289/301,
  TaskHandoff.swift:17, RulesScreen.swift:30/130, SettingsScreen.swift:66, TaskList.swift:54,
  FinishedTaskList.swift:41, AccountSyncSettingsSection.swift:163, TaskPanels.swift:36. Only InboxList and
  PullRequestBoard apply it. Apply `.shadowRoom()` (and `.shadowRail()` on any horizontal chip rail, e.g. the author
  avatar row, AuthorFilterRow.swift) and take 2× crops of a live macOS 26 build around every card, chip and CTA. M.
- V2. Hard content cuts (not shadows, same visual defect): detail tab strip last tab; Inbox "Show Read Items";
  Review-with-AI/Write-tests action buttons; narrow board detail under the floating action bar; Task review right
  column. Fix with bottom content margins equal to overlay height and a 12 pt fade mask where content scrolls under a
  floating bar. M.
- V3. Too many glows/gradients: gradient primary + gradient-outlined secondaries + glowing sparkle buttons in rows.
  Reserve the gradient for one CTA per surface (owner rule), make row actions plain glass. S.
- V4. Board block outlines (blue for groups, purple for stacks, blue focus ring) stack up to three nested rounded
  borders. Drop the group outline to a fill tint. S.

---

## 8. Prioritized list

### Launch blockers

| # | Screen | Problem | Change | Files (Sources/MergeCueUI) | Size |
| --- | --- | --- | --- | --- | --- |
| B1 | Onboarding | 6 steps before any value; repos/agent/notifications block the inbox; no demo entry | 3-step flow (Welcome with *Connect GitHub* + *Explore demo* → Accounts → live Inbox with coach card); repos, agent, notifications just-in-time on first handoff | Window/Onboarding/OnboardingView.swift, Popover/PopoverView.swift (OnboardingPrompt), Window/Settings/ConnectAccountSheet.swift, Backend/AppModel.swift | M |
| B2 | Everywhere | Em dashes in user-facing copy (owner rule) | Rewrite every string in §4; add a unit test that scans UI string literals for "—" | files in §4 | S |
| B3 | Handoff, onboarding, Settings › Agents | Raw DerivedData paths and "Registered with a different command" while "Open in Claude Code" stays primary | Plain-language status ("Claude Code points to another copy of MergeCue") + **Fix registration** as the primary; path in a disclosure | Window/Settings/AgentSetup.swift, Components/AgentHandoffPanel.swift, Window/Tasks/TaskHandoff.swift | S |
| B4 | Welcome, Settings › Data | "No telemetry" / "Nothing is sent anywhere except the providers" contradicts planned analytics | If analytics ships: opt-in toggle in onboarding and Settings › Data, copy "Anonymous usage stats, off by default"; never send repo/PR names | Window/Onboarding/OnboardingView.swift:212, Window/Settings/SettingsPanes.swift:666 | S |
| B5 | Inbox, sidebar, menu bar | Three different "needs you" numbers on one screen (5 vs 7) | One derived count (`needsYouCount`) for sidebar badge, headline, tile and status item; if tasks are excluded, say so in the tile | Window/Sidebar.swift:52, Backend/Presentation.swift:29, Window/Inbox/InboxList.swift, MenuBar/StatusItemController.swift | S |
| B6 | Inbox, Reviews, PRs, Rules | Giant accent ring around the whole list when it has focus and no selection | Selection follows focus (select first row), no container ring | Components/KeyboardList.swift | S |
| B7 | Detail tabs, Inbox empty, AI panels, narrow board, Task review | Content cut in hard lines; primary actions below the fold in AI panels | Pinned action bar in AI panels; bottom margins + fade under floating bars; tab strip fade/overflow | Window/Reviews/ReviewAIPanel.swift, Components/AgentHandoffPanel.swift, Components/DetailTabsView.swift, Window/Inbox/InboxList.swift, Window/ChangeRequests/ChangeRequestPanel.swift, Window/Tasks/TaskReview.swift | M |
| B8 | All glass surfaces (macOS 26) | Clipped-shadow risk never QA'd; 12 scroll views lack `.shadowRoom()` | Apply shadowRoom/shadowRail (V1 list), then 2× crop review on a live macOS 26 build | files in V1 | M |
| B9 | Task review › Tests | "Executed 48 tests, with 0 failures" painted as a failure; label says "CI output" for local tests | Match failure only on non-zero counts / known failure markers; label by source | Components/DiffView.swift:246, Window/Tasks/TaskReview.swift | S |
| B10 | Marketing evidence | Hero snapshots are from Sep 28 and show retired UI | Regenerate all; add current tabbed popover, Review-with-AI (dark), first-sync loading | Preview/*, snapshot target | S |
| B11 | App/status menus | No Check for Updates, About, Help for a direct-download app | Add menu items (wire to updater when it exists) | App/MergeCueAppDelegate.swift, MenuBar/StatusItemController.swift | S (UI) |

### Nice to have (ordered by expected impact)

| # | Screen | Problem | Change | Files | Size |
| --- | --- | --- | --- | --- | --- |
| D1 | Review with AI | Review findings stay in the agent's session; MergeCue never sees them (Codex shows them inline) | With MCP: agent submits findings (file, line, severity, body) via a new MCP tool; MergeCue shows them as **draft inline comments** on the Files tab, each Approve & post / Edit / Drop, through the existing review gate. Without MCP: "Paste findings" box that parses the same format. Biggest differentiator. | Window/Reviews/ReviewAIPanel.swift, Window/ChangeRequests/ChangeRequestPanel.swift, Components/DiffView.swift, Components/ThreadView.swift (+ Engine/MCP: report to owners) | L |
| N2 | Inbox, popover, boards | No single-key triage (GitHub/Linear parity) | `E` done (check mark), `S` snooze menu (1 h / tomorrow / Monday), `U` read/unread, `F` Fix with AI, `O` open on provider, `J/K` move; show in a `?` cheat sheet; VoiceOver custom actions for the same | Components/KeyboardList.swift, Backend/AppModel+Keyboard.swift, Window/Inbox/InboxList.swift, Popover/PopoverView.swift | M |
| N3 | Popover | Row actions all visible and glowing | Quiet rows; action on hover/selection; one gradient max | Popover/PopoverRowView.swift | S |
| N4 | Inbox | Stat tiles are large and inert | Make them filters (click = show only that section) or collapse to a one-line summary | Window/Inbox/InboxList.swift | S |
| N5 | Boards | Rate-limit/offline banner as a full card inside the board | Compact per-account strip under filters (reuse AccountProblemsStrip) | Window/Board/PullRequestBoard.swift, Window/Reviews/ReviewList.swift | S |
| N6 | Inbox empty | Detail column wasted when caught up | "Caught up" panel with Reviews waiting / PRs ready to merge shortcuts and a streak-style reward | Window/Inbox/InboxDetail.swift | S |
| N7 | PR detail header | Repo name middle-truncated | Truncate owner first; keep `repo #N` | Window/ChangeRequests/ChangeRequestPanel.swift | S |
| N8 | Tasks list | Internal task IDs on every row | Move to detail/tooltip | Window/Tasks/TaskList.swift | S |
| N9 | Connect sheets | Scope prose, CLI import not visually primary | Scope checklist with copy button; CLI import primary; token form collapsed | Window/Settings/ConnectAccountSheet.swift | S |
| N10 | Copy | Two versions of the tabs banner text; Demo vs Preview label | Unify | Backend/BannerPolicy.swift, Backend/AppBackend.swift | S |
| N11 | Boards | Nested outlines (group, stack, focus) | Group as tint fill only; per-block view toggle into ••• | Window/Board/BoardSectionView.swift, BoardSectionHeader.swift | S |
| N12 | Search | Only ⌘K | Add ⌘F alias | Window/Inbox/InboxList.swift:139 | S |
| N13 | Settings | In-window settings, not a Settings window | Optional for 1.1: separate Settings window with toolbar panes | Window/Settings/* | M |
| N14 | PR detail | "No review threads yet." unstyled | Standard empty state with "Self-review with AI" | Window/ChangeRequests/ChangeRequestPanel.swift | S |

---

## 9. Landing page: the 3 screens to show

1. **The menu bar popover over a code editor** (current tabbed version, dark): "Needs you" with a GitHub, a GitLab and
   a Bitbucket row, each with its reason and one action. Headline: *Every PR that needs you, from every provider,
   one click from your menu bar.*
2. **Inbox with the PR detail open on a review comment**, code context above the thread and the **Fix with AI**
   button (light). Headline: *Hand a review comment or a red CI run to Claude Code or Codex in one click.*
3. **Task review: "Patch ready for review"** with tests passed, the proposed reply and *Apply reviewed patch* (after
   B9). Headline: *Your agent does the work. Nothing is pushed or posted until you approve it.*
   (Once D1 ships, swap #3 for the Files tab with AI review findings as draft inline comments.)

Optional fourth for teams: the Reviews board with lanes and a stack.

## 10. The 30-second demo flow

Demo mode, dark appearance, window and Claude Code side by side.

1. **0–5 s** Menu bar badge shows 3. Click: popover lists "Roman requested changes" (GitHub), "CI failed" (GitLab),
   "New review question" (Bitbucket).
2. **5–10 s** Click Roman's row: the main window opens on the PR, the comment shown with the exact code lines.
3. **10–15 s** Press ⌘↩ (Fix with AI). Handoff panel: context checklist all green, *Open in Claude Code*.
4. **15–22 s** Claude Code opens in the repo, claims the task; MergeCue's card flips to *In progress* with live
   heartbeat (speed up 4×).
5. **22–28 s** Notification "Patch ready": click, Task review shows 2 files changed, 48 tests passed, proposed reply.
   Click *Apply reviewed patch*, then *Publish changes*, approve the reply preview.
6. **28–30 s** Back to the popover: "You're all caught up." End card: *MergeCue. PRs move forward. You stay in flow.*
