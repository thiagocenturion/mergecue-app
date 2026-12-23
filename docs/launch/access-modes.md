# MergeCue access modes: one app for every company policy

Audit date 2026-12-21, code at `83445f6` plus the uncommitted working tree. Read-only audit: nothing was built or
run. Findings marked **(verify live)** depend on provider behaviour that fixtures do not cover.

The pitch this has to back up: *whatever your company allows (full agent integration, prompts only, read-only
tokens, or no AI at all) MergeCue works, and never shows you a button that can't work.*

## 1. Verdict

| Setup | GitHub.com | GitLab.com | Bitbucket Cloud | One-line verdict |
| --- | --- | --- | --- | --- |
| **A** Full access (write tokens, MCP, writes on) | Works | Works | Works, one scope bug (verify live) | The designed path. Solid, well tested. |
| **B** No MCP, write tokens | **Gap** | **Gap** | **Gap** | Prompts work, but the owner can never post the agent's reply or resolve a thread from MergeCue: previews need `ready_for_review`, which only an MCP `submit_result` reaches. The UI keeps nudging toward MCP setup. |
| **C** No MCP, read-only tokens | Mostly works, fine-grained trap | Works | Works | Approve and blocked agent actions already fall back to the provider page (D59). Gaps: "Allow remote writes" can be switched on for a token that can't write; GitHub's token link only creates a classic `repo` (write) token; a GitHub fine-grained read-only token looks write-capable and fails with a raw 403. |
| **D** No AI at all | **Gap** | **Gap** | **Gap** | No way to turn AI off. Every primary action in the Inbox/popover is AI ("Fix now", "Review with AI", "Address with AI"), the Tasks screen, Settings › Agents badge, onboarding agent step, AI review lane and rules that create tasks all stay. Nothing is broken, but it reads as the wrong product. |

Cross-cutting (section 4): GitHub SAML SSO has no dedicated handling (no authorize link, possibly silent missing
PRs); a fine-grained token without Checks/Commit statuses read likely fails whole PR hydration; GitLab group/project
access tokens and Bitbucket workspace/repository access tokens authenticate as a bot, so the inbox comes up empty
with no explanation. Agent read access (`tasks_only` default) is correct and tested.

## 2. Building blocks that already exist (reuse, don't duplicate)

| Concern | Type / place | Notes |
| --- | --- | --- |
| Per-account write switch | `Account.writesEnabled` (Core `Accounts/Account.swift:34`), `.setWritesEnabled` | Off by default. |
| Can this token write? | `WriteCapabilityPolicy.manifest(for:)` (`MergeCueRuntime/Providers/LiveProviderFactory.swift:93`) → `CapabilityManifest` / `CapabilitySupport` | GitHub classic `repo` → supported, none reported (fine-grained) → `.partial` (usable), GitLab without `api` and Bitbucket without a write scope → `.requiresWriteAccess`. |
| Engine gate | `remoteGate` (`MergeCueEngine/ReviewGate/Previews.swift:176`), `DirectApproval.swift` | Previews still returned with `canApprove == false` and a reason. |
| Graceful UI route | `ActionRoute`, `approvalRoute`, `BrowserFallback`, `browserFallback(for:)` (`MergeCueUI/Backend/AppModel+Approval.swift`) | Approve opens the provider page; blocked reply/request-changes copy the text and open the page. |
| Handoff mode | `AgentPromptMode` (`.mcp` / `.standalone`), `AppModel.agentPromptMode` (default `.mcp`, `AppModel.swift:439`) | Per-user remembered tab, not a policy. |
| What MCP may read | `AgentReadAccess` (`tasks_only` default, `all_inbox`), `ReadScope.swift` | Enforced in the engine, audited. |
| Single MCP choke point | `IPCDispatch.handle(method:params:client:)` (`MergeCueEngine/MCPHandlers/IPCDispatch.swift:12`) | Every `mergecue-mcp` call enters here. |
| Socket on/off | `RuntimeOptions.startsIPCServer` (`MergeCueRuntime/Runtime/RuntimeOptions.swift:37`) | Already an option, always true in the app. |
| Primary action derivation | `PopoverDerivation.primaryAction(for:)` (`Backend/PopoverSections.swift:278`), `PrimaryAction.isAI` | Pure and static: one place to swap AI actions. |
| AI predicates | `showsReviewWithAI`, `showsThreadAI` (`AppModel+AgentHandoff.swift:71,81`), `failingChecksAction` (`AppModel+BoardTasks.swift:12`) | Already central; `failingChecksAction` has a non-AI `.showChecks` fallback. |

## 3. Per-setup walkthrough

### A. Full access (read+write tokens, MCP allowed, writes on)

- **Onboarding**: Accounts step explains least privilege; agent step registers and verifies MCP (`AgentSetupList`).
  GitLab form has the "post replies and resolve threads (needs the api scope)" toggle; Bitbucket has none (the
  scope list is read-only and the note says to add `write:pullrequest:bitbucket` yourself).
- **Settings**: per account "Allow remote writes" switch, scope chips, capability summary; Agents pane with read
  access (`tasks_only` / `all_inbox`), custom instructions, prompt library, backups.
- **Inbox / boards / PR detail**: AI primary actions, Approve in app after confirmation, Review with AI panel,
  thread Address / Write tests with AI.
- **Handoff panel**: With MCP tab with registration notes; for non-task handoffs with `tasks_only` an inline
  "Allow" button flips read access to `all_inbox` in one click (`AgentHandoffPanel.swift:420-428`).
- **Task review**: `ReviewGateBar` (`TaskReview.swift:620`): apply patch, post reply, resolve thread, each through
  a preview the owner approves.
- **Gaps**
  1. **Bitbucket write scope may be misread (verify live).** `BitbucketCloudProvider.currentUser()`
     (`BitbucketCloudProvider.swift:81`) falls back to `x-accepted-oauth-scopes` when `x-oauth-scopes` is absent.
     That header lists what the endpoint *accepts* (for `/user` a read-user scope), not what the token *has*. A
     write-capable token would then get a non-empty scope list without a write scope, and
     `WriteCapabilityPolicy` marks every write `requiresWriteAccess`: replies silently degrade to the browser
     route. No test covers either header for Bitbucket.
  2. The one-click "Allow" widens MCP reads for every client with no confirmation. Fine for individuals; for a
     company that chose `tasks_only` it should confirm (or be lockable, section 5.4).
  3. Write failures for role/repo reasons (GitLab Reporter resolving, Bitbucket repo permission) end as a task
     error with no browser fallback (`recordWriteFailure`, `Perform.swift`); the fallback only appears when the
     gate blocks *before* the write.
- **Tests that exist**: `Tests/MergeCueRuntimeTests/ProviderFactoryAndPolicyTests.swift` (scope → manifest, three
  providers), `Tests/MergeCueEngineTests/DirectApprovalTests.swift`, `Tests/MergeCueUITests/ApprovalRouteTests.swift`,
  `Tests/MergeCueEngineTests/ReadScopeTests.swift`, `Tests/MergeCueEngineTests/LifecycleTests.swift` (hostile
  comment cannot write, head moved blocks the write), `Tests/IntegrationTests/FullLoopIntegrationTests.swift`.
- **Missing**: Bitbucket scope-header parsing; forbidden-on-write → fallback; a confirmation on the read-access
  "Allow".

### B. No MCP allowed, write tokens allowed

- **Onboarding**: the agent step is MCP-only: "MergeCue hands tasks to Claude Code or Codex through its local MCP
  server" (`OnboardingView.swift:157-160`). There is no "my company doesn't allow MCP" choice. The Done step says
  "No agent verified yet. Copy command still works with any MCP-capable agent" (`:341`), wrong for this company.
- **Settings**: the Agents tab carries a permanent badge counting unverified agents (`SettingsScreen.swift:55`):
  a company that forbids MCP is nagged forever. The read-access card is shown though it is meaningless here.
- **Handoff panel**: default tab is With MCP (`agentPromptMode = .mcp` until the user switches once). On With
  MCP the warnings say "Set it up in Settings › Agents, or use Without MCP", pointing at a forbidden integration.
  Without MCP works well: self-contained prompt, details switch (D69), custom instructions (D70), prompt library
  (D77/D90), Terminal or desktop app (D71).
- **Task lifecycle, the blocking gap**: after "Open in <agent>" the task says "Without MCP the task doesn't track
  the agent: mark it done when it's finished." The prompt tells the agent "For questions, draft a reply instead.
  Don't push or post anything." (`AgentPrompts.swift:101`), so the reply lives in the agent's terminal. There is
  no way back into MergeCue:
  - `previewAction` requires `task.state == .readyForReview` (`Previews.swift:33`), and only `(.working,
    .submitResult, .agent)` reaches it (`TaskStateMachine.swift`).
  - `previewPostReply` needs `task.proposedReply`, set only by MCP `submit_result` (`AgentWriteHandlers.swift:242`).
  - There is no owner-written reply anywhere (thread views have no reply field).
  So "owner posts replies / resolves from MergeCue after approval" is impossible in B. The owner's only exits are
  Mark Done or the provider page. Resolve thread is equally unreachable.
- **Inbox / boards / detail**: work (AI actions open the panel; Without MCP is one tab away).
- **Tests that exist**: `Tests/MergeCueUITests/AgentPromptsTests.swift`, `PromptCustomizationTests.swift`,
  `PromptLibraryTests.swift`, `PromptVariablesTests.swift`, `DesktopOpenTests.swift`, `ThreadAITests.swift` (prompt
  text, standalone mode, details switch).
- **Missing**: owner submits a pasted result → review gate (engine + state machine + UI); settings badge and
  handoff copy under "prompts only"; With MCP tab hidden under "prompts only".

### C. No MCP and read-only tokens

- **Onboarding / connect form** (`ConnectAccountSheet.swift`):
  - GitHub: the only link is "Create token (repo, read:org)" → `github.com/settings/tokens/new?scopes=repo,read:org`
    (`:89`, `:277`). Classic `repo` is full read/write on private repos; there is no read-only classic token for
    private repos. A read-only company needs the fine-grained page
    (`github.com/settings/personal-access-tokens/new`), which the form mentions in text but does not link.
  - GitLab: correct (`read_api` by default, link pre-fills scopes).
  - Bitbucket: correct (read scopes listed).
- **Settings**: "Allow remote writes" is offered for every account, including GitLab `read_api` and Bitbucket
  read-only tokens whose manifest says `requiresWriteAccess`. Turning it on changes nothing visible except that
  previews now explain the missing scope. The toggle should say what the token can do.
- **GitHub fine-grained read-only (the trap)**: GitHub reports no scopes for fine-grained tokens, so the manifest
  marks writes `.partial` ("writes need the Pull requests write permission"), and `.partial` is usable. If the
  owner turns writes on, Approve runs in the app, asks for confirmation, then fails with the provider's 403
  (`DirectApproval.swift`); a reply preview is approvable and the write fails into the task's error. No browser
  fallback after the failure, and the app never learns.
- **What already works**: Approve keeps its place and opens the provider (Files tab on GitHub) with the outside
  glyph (D59); blocked reply/request-changes copy the text and open the page (`browserFallback`); Review marks are
  local; Review with AI Without MCP works.
- **Tests that exist**: `ApprovalRouteTests.writesOffOpensTheProviderPage`, `aTokenWithoutTheScopeStillOpensTheBrowser`,
  `blockedAgentActionsOpenTheRightPageWithTheTextCopied`; `DirectApprovalTests.aTokenWithoutTheScopeIsRefused`;
  policy tests for `read_api` and Bitbucket read scopes.
- **Missing**: fine-grained 403 → learned "can't write" → browser route; Settings toggle state per manifest; the
  connect form's read-only GitHub link; the same matrix for all three providers (today GitHub is tested for
  writes-off, GitLab for missing scope, Bitbucket for page URL only).

### D. No AI at all (company bans coding agents)

Nothing breaks, but there is no switch, so the app reads as an AI tool the company banned. Inventory of AI surfaces
that need to hide (all reachable from a few predicates):

| Surface | Where | Today in D | Proposed in "Off" |
| --- | --- | --- | --- |
| Inbox/popover primary action | `PopoverDerivation.primaryAction(for:)` | "Fix now", "Investigate with AI", "Address with AI", "Draft reply", "Review with AI" (prominent) | Review requested → Approve (route as today) or Open; comments/CI → Open (detail) with "Open in <provider>" secondary |
| Card/row hover AI buttons, Self-review | `BoardCardParts.swift:310`, `PopoverPullRequests.swift:289`, `AISplitButton.swift` | shown | hidden (`showsReviewWithAI` false) |
| PR detail Review with AI / thread AI | `ChangeRequestPanel.showsAI`, `ThreadAIActions` | shown | hidden; Approve becomes primary (already the logic when `showsAI` is false, `ChangeRequestPanel.swift:116`) |
| Failing checks button | `failingChecksAction` | "Fix with AI" | "See checks" (existing `.showChecks`) |
| Tasks screen + sidebar badge, popover "In progress" | `MainScreen.tasks`, `Sidebar.swift:55` | shown, always empty | hidden (existing tasks stay readable under Settings › Data or stay listed until done) |
| AI reviewing lane / mark | `ReviewMarks`, `ReviewMarkMenu.swift:34` | offered | "AI is reviewing it" option hidden; lane shows only if marks exist |
| Rules: create task / request execution | `RuleEditorSheet.swift:19`, engine rule evaluation | offered, fire | hidden in editor; engine skips them (`skip(.agentIntegrationOff)`) |
| Notification category "Agent results" | `NotificationCategory.agentResults` | listed | hidden |
| Settings › Agents, onboarding agent step, Welcome bullet "Hand a review comment…" | `AgentSetup.swift`, `OnboardingView.swift` | shown, badge | pane shows only the policy picker; onboarding step becomes the picker; Welcome bullet swaps to a non-AI line |
| ⌘↩ "Primary action" help text | `SettingsPanes.swift:604` | mentions Fix now | generic |

- **Tests that exist**: none for an AI-off state (there is no such state).
- **Missing**: the whole matrix below.

## 4. Cross-cutting policies

### 4.1 GitHub SAML SSO-enforced orgs
- No handling anywhere (`grep -ri "saml\|x-github-sso"` finds only two tests that use "SAML" as an arbitrary
  message). A REST 403 with `X-GitHub-SSO: required; url=…` becomes `forbidden(missingScope: nil)` →
  `AccountSyncState.permissionDenied` → Settings shows "Unsupported permission" plus GitHub's text, and a
  "Reconnect…" button. Reconnecting does not help: the fix is authorizing the existing token for the org at the
  URL GitHub provides.
- GraphQL (`GitHubGraphQLClient.execute`, `:47-52`) throws on *any* `errors` entry even when `data` is present, so
  one SSO-protected node can fail a whole listing or hydration **(verify live)**. Searches may instead omit
  SSO-protected results silently (REST sends `X-GitHub-SSO: partial-results; organizations=…`) **(verify live)**:
  then the company's PRs are simply missing with no error.
- Fix: parse `X-GitHub-SSO` in `ErrorMapping`/the GitHub adapter into a typed hint (org + authorize URL) carried
  on `ProviderError.forbidden`'s message or a new additive `AccountSyncStatus` note; show "Authorize for <org>"
  (opens the URL via `openLink`) instead of "Reconnect". On `partial-results`, surface "Some organizations need
  SSO authorization" on the account card. Copy: "Your token isn't authorized for <org>'s single sign-on yet."

### 4.2 Tokens missing optional scopes (checks, statuses, pipelines)
- Bitbucket (`BitbucketHydration.swift:270-276`) and GitLab (`GitLabProvider+Hydrate.swift:221`) turn
  `forbidden`/`notFound` on optional reads into nil: checks degrade, the PR still loads. Good.
- GitHub requests `statusCheckRollup` inside the listing query (`GitHubQueries.swift:43`) and the hydration query
  (`:85`, `:140`). A fine-grained token without Checks or Commit statuses read likely gets `FORBIDDEN` errors on
  those fields, which `execute` turns into a failed listing/hydration **(verify live)**. Fix: tolerate errors whose
  `path` lies under `statusCheckRollup` (decode `data`, mark checks unknown, set the account manifest's
  `readChecks` to `.partial(note: "Token can't read checks")`).
- The capability summary in Settings already lists `readChecks` / `readFailureLog`; nothing tells the user why
  checks show nothing.

### 4.3 GitLab group/project access tokens, Bitbucket workspace/repository access tokens
- These authenticate as a bot (`GitLabMapping.isBotUsername`, Bitbucket `type == "app_user"`), not the person.
  Listings ask for PRs authored by / review-requested from / involving *the token's user*
  (`BitbucketListing.swift`, GitLab `author_id` / `reviewer_id`), so the inbox is empty and nothing says why.
  The Bitbucket connect form even offers "Workspace access token" as a peer of the API token.
- GitLab `/personal_access_tokens/self` does return scopes for group/project tokens on current GitLab, so the
  write policy is fine; the identity is the problem.
- No test covers either token kind's identity (`grep app_user` finds only the demo fixture label).
- Minimal fix: when the probe's user is a bot (`ProviderUser` gains nothing new: the adapters already compute
  `isBot` for people; expose it on the probe result or check the username pattern in the engine's connect),
  show a warning at connect: "This is a group token, not you. MergeCue finds pull requests by who wrote or
  reviews them, so it will show none. Use a personal token." Keep the Bitbucket access-token method but label it
  "For a shared bot account" and move it after the API token. A real "watch every open PR in these repositories"
  scope is a feature, not part of this fix.

### 4.4 Bitbucket workspace permissions
- A Bitbucket repository-level permission (read only) makes the workspace listing 403; the adapter already falls
  back to per-repository BBQL (`BitbucketListing.swift:59`). Good, but untested.
- Repository write permission is what decides replies/resolve in practice; failures land in the task error with no
  fallback (same as A.3).

### 4.5 Agent read access (MCP)
- `tasks_only` default, `all_inbox` opt-in, engine-enforced and audited (`ReadScope.swift`, `ReadScopeTests`). It
  only matters when MCP is on; under "prompts only" / "off" the card should hide (the engine refuses MCP anyway).

## 5. Design: two axes, no new parallel types

MergeCue already answers "can this account write?" per account. The missing piece is one global answer to "how may
MergeCue work with coding agents here?". Do not add a combined "company mode" enum: the two axes are independent
(a no-MCP company may still allow writes), and the first one is already derived from tokens.

### 5.1 Axis 1, per account: where provider actions run (derived, no new setting)

Keep `Account.writesEnabled` + `WriteCapabilityPolicy` + `ActionRoute`. Add only:

1. **Account write summary for the UI** (MergeCueUI, pure): `AccountWriteAccess` computed from `AccountState`:
   - `.inApp` (writes on, token can write),
   - `.off` (writes off; token could write),
   - `.tokenCannotWrite(scope:)` (`requiresWriteAccess`),
   - `.unknown(note:)` (`.partial` writes, i.e. GitHub fine-grained).
   Settings shows it under the account name ("Read-only token: approvals and replies open GitLab") and disables the
   "Allow remote writes" switch for `.tokenCannotWrite` with the reason and a "Reconnect with write access…" link.
2. **Learned denial** (engine + policy, additive): when an in-app write fails with `ProviderError.forbidden` and the
   error carries a token-level hint (`missingScope != nil`, GitHub "Resource not accessible by personal access
   token", GitLab `insufficient_scope`), record it on the account (`Account.deniedWrites: Set<Capability>?`,
   additive Codable, cleared on reconnect) and let `WriteCapabilityPolicy.manifest(for:)` mark those capabilities
   `.requiresWriteAccess(scope: <hint or "write access">)`. The existing `ActionRoute` / `BrowserFallback` then
   route to the provider page automatically. Role- or repo-specific 403s (no token hint) are not learned; instead
   the failed task shows the same `BrowserFallback` for that action (UI reads `task.lastError.code == "forbidden"`).

### 5.2 Axis 2, global: Agent integration (one new setting)

`AgentIntegration` in MergeCueCore (`Tasks/AgentIntegration.swift`, beside `AgentReadAccess`, same style):

| Value | Title (UI copy) | Meaning |
| --- | --- | --- |
| `mcp` (default) | "MergeCue MCP and prompts" | Today's behaviour. |
| `promptsOnly` | "Prompts only (no MCP)" | Copy or open self-contained prompts; MergeCue never talks to an agent. |
| `off` | "No AI" | Pull request inbox and boards only. |

Stored like `agentReadAccess`: engine setting `engine.agent_integration` (`SettingsKey`), `setAgentIntegration`
audited, surfaced in `EngineSnapshot` → `AppState.agentIntegration`, command `.setAgentIntegration`. The engine
owns it because two things must be enforced, not just hidden:
- `IPCDispatch.handle` refuses every MCP method unless `mcp`, with a new `IPCError` code
  `agent_integration_disabled` ("MergeCue's agent integration is turned off in Settings › Agents."), audited once
  per client window like read denials. Optionally the runtime skips `startsIPCServer` at next launch.
- Rule evaluation skips `createTask` / `requestExecution` rules when `off` (new `RuleEvaluator.SkipReason`), and
  `propose_rule` is unreachable anyway.

What each value shows (UI reads `model.state.agentIntegration`; a computed `model.aiEnabled` and
`model.mcpEnabled` keep call sites one-liners):

| Surface | `mcp` | `promptsOnly` | `off` |
| --- | --- | --- | --- |
| Handoff panel tabs | With MCP / Without MCP | Without MCP only, no tab bar; no registration notes | n/a |
| `agentPromptMode` | remembered | forced `.standalone` (stored choice kept) | n/a |
| Settings › Agents | full | picker, custom instructions, prompt library, open target; no registration cards, read-access card, backups card; **no badge** | picker only, one line explaining |
| Onboarding agent step | becomes the picker; `mcp` continues to `AgentSetupList` | picker + "No setup needed: prompts work with any agent" | picker + "AI features are hidden. Turn them on any time in Settings › Agents." |
| Done step agent line | verified agents | "Prompts ready for any coding agent" | "AI features off" |
| AI buttons (Review with AI, Self-review, thread AI, Fix now…) | shown | shown | hidden |
| Primary actions | AI first | AI first (opens the prompt panel) | Approve / Open (see table in 3.D) |
| Tasks screen, popover In progress | shown | shown | hidden (open tasks: banner "N tasks from before. Mark them done or cancel" in Settings › Agents) |
| Task review gate (`ReviewGateBar`) | agent result | **owner-pasted result** (5.3) | n/a |
| Rules with tasks | offered | offered (tasks wait for a prompt) | hidden, not fired |
| AI reviewing mark, Agent results notifications | shown | shown | hidden |

### 5.3 Make setup B publish: the owner submits the result

Smallest change that reuses the whole review gate:
1. **State machine** (`TaskStateMachine.swift`): add `(.waitingForAgent | .working, .submitResult, .user) →
   .readyForReview`. Update the doc table.
2. **Engine**: `submitOwnerResult(_ id: TaskID, reply: String?)` in `Tasks/` (owner twin of `submit_result`): reply
   sanitized and redacted exactly like `AgentWriteHandlers.swift:242-270`, stored as `proposedReply` with an
   artifact titled "Reply (written by you, not posted)"; no diff, so `applyPatch` is not offered. Then
   `previewAction` / `remoteGate` / `BrowserFallback` work unchanged, including Resolve thread.
3. **Prompt**: the Without MCP fix/draft prompts end with "Finish with the reply to the reviewer under a line
   `Reply:`" (`AgentPrompts.swift:101`), so the owner can copy one block.
4. **UI**: in `TaskHandoff` for a task handed over Without MCP, a "Paste the agent's reply" field (prefilled from
   the pasteboard only on click) with "Review and post…" (primary) and "Mark Done" (secondary), one primary CTA per
   bar. Works for setups B and C: in C the preview is blocked and the existing fallback copies the reply and opens
   the provider.

### 5.4 Optional, cheap enterprise lever: managed policy

Read `AgentIntegration` and an `AllowRemoteWrites` ceiling from managed preferences
(`UserDefaults.standard.objectIsForced(forKey:)` in `AppEnvironment`), apply them at launch, and show the controls
disabled with "Set by your organization". Lets an IT team ship MergeCue with AI off or writes off via an MDM
profile, which is a sales line by itself. No new dependency.

## 6. Changes to build, in order

| # | Change | Files / types | Setup |
| --- | --- | --- | --- |
| 1 | `AgentIntegration` setting (engine-owned) + MCP refusal in `IPCDispatch` | Core `Tasks/AgentIntegration.swift`; Engine `MCPHandlers/IPCDispatch.swift`, `Facade/MergeCueEngine.swift` (`SettingsKey`), `EngineTypes.swift`, `Data/DataManagement.swift`; IPC error code; UI `AppState`, `AppCommand`, `EngineBackend+Commands/State`, `PreviewBackend+Commands` | B, D |
| 2 | Owner-submitted result → review gate | Core `TaskStateMachine.swift`; Engine `Tasks/TaskLifecycle.swift` (`submitOwnerResult`); UI `AppCommand.submitOwnerResult`, `Window/Tasks/TaskHandoff.swift`; `AgentPrompts.swift` reply marker | B (and C) |
| 3 | Hide AI when `off`: primary actions, AI buttons, Tasks, AI mark, rules, notifications | `PopoverSections.swift` (`primaryAction(for:aiEnabled:)`), `AppModel+AgentHandoff.swift` (`showsReviewWithAI`, `showsThreadAI`), `AppModel+BoardTasks.swift`, `Sidebar.swift`, `MainWindowView.swift`, `ReviewMarkMenu.swift`, `RuleEditorSheet.swift`, `SettingsPanes.swift` (notifications); engine rule skip | D |
| 4 | Prompts-only UI: no MCP tab, no registration notes, no Agents badge, read-access card hidden | `AgentHandoffPanel.swift`, `SettingsScreen.swift:55`, `AgentSetup.swift`, `AppModel.agentPromptMode` getter | B |
| 5 | Onboarding: agent step becomes the 3-way picker; Done and Welcome copy per value | `OnboardingView.swift` (fold into backlog item B1) | B, C, D |
| 6 | Account write summary + Settings switch state + learned denial | UI `AppModel+Approval.swift` (`AccountWriteAccess`), `SettingsScreen.swift:202-216`; Core `Account.deniedWrites` (additive); Runtime `WriteCapabilityPolicy`; Engine `Perform.swift` / `DirectApproval.swift` record on token-level 403; `TaskPanels.swift` fallback on `forbidden` | A, C |
| 7 | Provider identity/scope correctness: Bitbucket scope header, bot-token warning, GitHub read-only token link | `BitbucketCloudProvider.swift:81`; connect path in Engine `Accounts/`; `ConnectAccountSheet.swift` (`ConnectGuide.tokenPage`, a "Fine-grained, read-only" link, Bitbucket method order and label) | A, C |
| 8 | GitHub SSO and optional-scope resilience | `MergeCueNetworking/Errors/ErrorMapping.swift` (`X-GitHub-SSO`), `GitHubGraphQLClient.execute` (partial errors under `statusCheckRollup`), `UIFormat.syncText` ("Needs SSO authorization" instead of "Unsupported permission"), Settings account card "Authorize for <org>" | A, B, C, D |
| 9 | (optional) Managed-preference lock for `AgentIntegration` and writes | `AppEnvironment`, Settings rows | all |

Every owner-visible change needs a DECISIONS entry (next free D number) and no em dash in copy
(`NoEmDashInSourcesTests` already guards sources).

## 7. Test matrix (deterministic, Swift Testing, no network)

Define once in `Tests/MergeCueUITests/Support.swift`:

```swift
enum AccessSetup: CaseIterable { case full, promptsWithWrites, promptsReadOnly, noAI }
// full: writesEnabled true, write scopes, .mcp
// promptsWithWrites: writesEnabled true, write scopes, .promptsOnly
// promptsReadOnly: writesEnabled false or read scopes (GitHub [], GitLab ["read_api"], Bitbucket ["read:pullrequest:bitbucket"]), .promptsOnly
// noAI: any tokens, .off
```

`PreviewState.manifest(_:)` currently hard-codes GitLab writes as `requiresWriteAccess(api)`; make it take scopes so
the matrix builds each provider through the real `WriteCapabilityPolicy` shape (or a copy of it in Preview).

| New test file | Parameterized over | Asserts |
| --- | --- | --- |
| `Tests/MergeCueUITests/AccessModeMatrixTests.swift` | `ProviderKind.allCases` × `AccessSetup.allCases` | `approvalRoute` (inApp only for `full`/`promptsWithWrites` with a write-capable token; browser URL per provider otherwise); `browserFallback` for post reply / resolve; `PopoverDerivation.primaryAction` never `.isAI` under `noAI`; `showsReviewWithAI` / `showsThreadAI` false under `noAI`; `failingChecksAction == .showChecks` under `noAI`; handoff modes available (`[.standalone]` unless `full`); Settings Agents badge 0 unless `full`; no visible copy mentions MCP under prompts/noAI (string check on the derived texts). |
| `Tests/MergeCueUITests/AccountWriteAccessTests.swift` | providers × scope sets × writesEnabled | `AccountWriteAccess` value and copy; switch disabled for `.tokenCannotWrite`; learned denial flips GitHub fine-grained to browser route. |
| `Tests/MergeCueEngineTests/AgentIntegrationTests.swift` | the three values | MCP `get_task` / `list_attention` / `submit_result` refused with `agent_integration_disabled` unless `mcp`, audited; setting persists and appears in the snapshot; `createTask` and `requestExecution` rules do not fire under `off`, `notify` still does. |
| `Tests/MergeCueEngineTests/OwnerResultTests.swift` | providers × writes on/off × scope | `submitOwnerResult` → `readyForReview`; reply sanitized (invisible chars, secrets) as for agents; `postReply` / `resolveThread` previews `canApprove` only when writes on and token can write; approving posts through the stub provider; writes off → `canApprove == false` with reason. |
| `Tests/MergeCueCoreTests/TaskStateMachineTests.swift` (extend) | — | `(.waitingForAgent/.working, .submitResult, .user) → .readyForReview`; still illegal from terminal states. |
| `Tests/MergeCueEngineTests/WriteDenialTests.swift` | providers | token-level 403 on reply/approve records `deniedWrites` and the next preview is blocked with a fallback; role-level 403 (no hint) does not; reconnect clears it. |
| `Tests/BitbucketCloudAdapterTests/BitbucketIdentityTests.swift` | — | `x-oauth-scopes` used; `x-accepted-oauth-scopes` alone does not become granted scopes; `app_user` identity flagged; repository-token 403 on workspace listing falls back to per-repo BBQL. |
| `Tests/GitLabAdapterTests/GitLabTokenIdentityTests.swift` | — | group/project bot user flagged; `read_api` scopes from `/personal_access_tokens/self`; failure of that call leaves scopes empty. |
| `Tests/GitHubAdapterTests/GitHubSSOTests.swift` | REST + GraphQL fixtures | `X-GitHub-SSO: required; url=…` maps to an SSO hint with org and URL; `partial-results` header surfaces a note; GraphQL `FORBIDDEN` under `statusCheckRollup` yields a PR with unknown checks instead of a failure. |
| `Tests/MergeCueUITests/OnboardingAccessTests.swift` | three values | agent step options, Done line text, Welcome bullets (pure functions extracted from `DoneStep` / `WelcomeStep`). |
| `mergecue-snapshots` scenes | — | `window-settings-agents-prompts-only`, `window-inbox-no-ai`, `window-task-owner-reply` for visual review. |

## 8. Open questions and live checks

1. Bitbucket API tokens: which header carries granted scopes on `/user`? One live call with a write-scoped token
   settles section 3.A gap 1.
2. GitHub: does GraphQL search omit SSO-protected PRs silently or error? Does a fine-grained token without Checks
   read error on `statusCheckRollup`? One live account in an SSO org answers both.
3. Bitbucket workspace/repository access tokens: does `/user` succeed, and as what identity?
4. Licensing (backlog "gates on … MCP task loop"): if Pro is mostly the MCP loop, B/C/D companies get little Pro
   value. Owner call: gate on accounts/rules/"Fix all" so "Prompts only" and "No AI" customers still have a reason
   to pay.
5. Should `off` also stop the IPC socket immediately (runtime restart) or only at next launch? The engine refusal
   already makes it inert; restart is optional.
