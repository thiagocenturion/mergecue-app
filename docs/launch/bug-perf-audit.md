# MergeCue: bug and performance audit (Sources/)

Date: 2026-12-21. Scope: `Sources/` only, read statically. Nothing was built, run or changed (another process
held `.build`). The database schema was read from `Sources/MergeCueStore/Schema`, not from the owner's data.
"Needs verification" marks findings that depend on runtime behaviour I could not observe.

## Summary

The code is in good shape for a launch candidate. There are no force unwraps, `try!` or `fatalError` in shipping
paths. Both `preconditionFailure` sites guard static literals. Retries are bounded, sleeps are sanitized
(`MCClockLimits`), pagination is capped everywhere and caches have size bounds. The two process runners keep their
blocking `poll`/`waitpid` loops off the cooperative pool (a GCD queue and a dedicated `Thread`).

The findings that matter most:

1. **Data loss (D81 regression):** if reading a departed pull request fails with a per-PR error (5xx after
   retries, or a decoding error), the owner's just-merged PR is **deleted** instead of kept, and its "merged" alert
   never fires.
2. **Blocking work on the cooperative pool in production:** every SQLite call runs on `MergeCueDatabase`, a plain
   actor, and the checkout scan walks up to 40,000 directories synchronously inside `Task.detached`. On 2-core
   Macs this is the same starvation pattern that deadlocked the tests.
3. **Idle energy:** the bundled `mergecue-mcp` helper (SDK `StdioTransport`) polls stdin every 10 ms for the
   whole agent session. A 30 fps `TimelineView` sheen runs while any approval highlight is shown. On top of that,
   a 30 s UI tick and a 30 s engine monitor wake the app even when no window is open.
4. **Reload cost grows with history:** every change, including each agent heartbeat, reloads the full state:
   every snapshot, every attention item, and every task ever created with all its activities (3 queries per task;
   tasks are never pruned). Each heartbeat also adds an activity row.
5. **Concurrency edges:** `SyncCoordinator.reloadAccounts` is re-entrant across `await`s, so two overlapping
   reloads can orphan a running `AccountSyncer`. A stopped-then-restarted `AccountSyncer` can let the cancelled
   cycle's tail overwrite the new cycle's state.

Seven `Sources` files are over the ~600-line rule (listed at the end).

---

## High

### H1. A departed PR whose read fails is deleted, so a merged PR vanishes and its alert never fires
- **Where:** `Sources/MergeCueSync/Coordinator/SyncCycle.swift:173-202` (departed loop), together with
  `hydrate`/`isPerChangeRequestFailure` (`:430-460`).
- **Scenario:** the owner's open PR is merged on GitHub, so it leaves the authored listing and becomes `departed`.
  It is in `departedToHydrate`, so it is read once. That read returns `.failure(.server(502))` after the 3
  retries, or `.failure(.decoding)` (for example a merged-PR payload shape the mapper does not handle). The result
  is `hydrated == false` and `latest = previous` (still `.open`). `keepsFinished(latest)` is then false because
  the state is open, so all of its attention items are resolved and the PR goes into `removed`. The batch deletes
  the row and the cursor's list version is cleared (`cursor[...] = nil`), so the PR is never read again. Outcome:
  the PR disappears from the board instead of staying under "Merged and closed", and no `merged` event or alert is
  produced. This is the exact failure the owner reported in D81. A decoding error makes it deterministic for that
  PR shape. A server error makes it random.
- **Minimal fix:** in the departed loop, when `results[previous.key]` is a `.failure` that is not
  `.notFound`/`.forbidden`, keep the stored snapshot unchanged: append nothing to `removed` or `upserts`, keep
  `cursor[listVersionPrefix + id]`, and `continue`. Record the failure in `schedule` so it backs off. The PR then
  departs again next cycle and is retried. Test: a `StubTransport` returning 502 for the departed PR's detail
  leaves it stored and open; the next cycle's success stores it as merged and emits `merged`.

---

## Medium

### M1. All SQLite I/O runs on the Swift cooperative pool
- **Where:** `Sources/MergeCueStore/Database/MergeCueDatabase.swift:14` (`public actor MergeCueDatabase`, no custom
  executor). JSON decoding of every row happens inside the actor too (`decode(_:from:column:)`).
- **Scenario:** each UI reload (`MergeCueEngine.snapshot()`, `DataManagement.swift:177`) decodes every
  `change_requests.data` row, which includes full threads and comments, plus every task and its activities. With
  ~150 PRs that is tens to hundreds of ms of synchronous SQLite and `JSONDecoder` work holding one cooperative
  thread. `busy_timeout` (5 s, `SQLiteConnection.swift:30`) can hold it longer while another connection writes:
  `mergecue-diagnose`, or a second app instance during relaunch. `VACUUM INTO` (export), `pruneHistory`, and
  `wal_checkpoint(TRUNCATE)` with `secure_delete=ON` can take seconds. On a 2-core Mac the pool has 2 threads, so
  this blocks sync, IPC replies to the agent's MCP calls, and `Task.detached` UI preparation (D86). It is the
  production form of the CI deadlock.
- **Minimal fix:** give the actor a dedicated serial executor (macOS 14+ API, fine on the 15.0 target):
  `private let queue = DispatchSerialQueue(label: "dev.mergecue.store")` and
  `nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }`. No call site
  changes.

### M2. The checkout scan walks the filesystem synchronously on the cooperative pool
- **Where:** `Sources/MergeCueEngine/Checkout/RepositoryDirectory.swift:132` (`Task.detached { await
  workspace.scanCheckouts(...) }`), then `GitWorkspaceInspector+Scan.swift:22-31` into `CheckoutWalk.walk`
  (`GitWorkspaceInspector+Mapping.swift:165-201`). The same applies to `suggestMappings` through
  `findRepositories` (20,000 directories).
- **Scenario:** "Find checkouts" with `~` or a large folder as the search root. `walk` runs `contentsOfDirectory`,
  `attributesOfItem` and `realpath` for up to 40,000 directories in one synchronous loop. `Task.detached` still
  runs on the cooperative pool. On iCloud Drive, network or slow external volumes each call can block for a long
  time. For the whole scan one pool thread (half the pool on 2 cores) is unavailable, so sync cycles and MCP
  requests stall. Cancellation is only polled between directories.
- **Minimal fix:** run `walk` on a GCD queue behind a continuation, the way `WorkspaceInspector/ProcessRunner.run`
  already does (`DispatchQueue.global(qos: .utility).async { … continuation.resume(...) }`), and pass a
  cancellation flag in.

### M3. `mergecue-mcp` busy-polls stdin every 10 ms for the life of every agent session
- **Where:** `Sources/mergecue-mcp/main.swift:113` (`server.start(transport: StdioTransport())`). The SDK
  `StdioTransport.readLoop` sets `O_NONBLOCK` and loops `read`, then `Task.sleep(10 ms)` on `EAGAIN`
  (`.build/checkouts/swift-sdk/Sources/MCP/Base/Transports/StdioTransport.swift:120,166`).
- **Scenario:** Claude Code or Codex keeps the MCP helper alive for the whole session, often all day. Each idle
  helper wakes about 100 times a second. With 2-3 agent windows open that is a constant energy cost attributed to
  MergeCue in Activity Monitor ("Energy Impact"), and it blocks App Nap for those processes.
- **Minimal fix:** implement a small `Transport` conformer in `mergecue-mcp`. This needs no new dependency, and
  the SDK `Transport` protocol is public. It reads stdin with a `DispatchSourceRead` (or a blocking `read` on a
  dedicated `Thread`) and writes stdout with the existing write logic. Keep the newline framing identical.

### M4. Continuous 30 fps animation while an approval highlight is shown
- **Where:** `Sources/MergeCueUI/Components/Motion.swift:105` (`SheenModifier`, `TimelineView(.animation(minimumInterval:
  1/30))`), used by `ApprovalViews.swift:91`.
- **Scenario:** an approval arrives that the owner has not opened yet. The highlight card stays until it is seen
  or dismissed, which can be hours. The timeline ticks 30 times a second the whole time, in the popover and the
  window, even though the sheen is visible for only 1.2 s of every 4.5 s cycle. That means constant main-thread
  and render-server work in a menu bar app. `WorkingSpinner` (`Controls.swift:316`, used in `PopoverRowView.swift:95`
  and `TaskList.swift:114`) and `.pulsing()` (`TaskDetail.swift:156`) are `repeatForever` SwiftUI animations that
  also run at display rate for as long as an agent works.
- **Minimal fix:** drive the sheen with `.periodic(from:by: 4.5)` plus a one-shot `withAnimation`, or use
  `TimelineView(.animation(minimumInterval:paused:))` paused outside the 1.2 s window. Stop after N passes. For the
  spinner, use a Core Animation rotation (`CABasicAnimation` on a layer) or `ProgressView().progressViewStyle(.circular)`,
  which the system throttles.

### M5. The 30 s tick re-renders every built card and wakes the app with no UI visible
- **Where:** `Sources/MergeCueUI/Backend/AppModel.swift:536-543` (tick loop) and `:645-648` (`tick()` assigns
  `now` and `sections` unconditionally). Card bodies read `model.now` directly (`BoardCards.swift:61,65,76,126,352`,
  `BoardListRow.swift:62`).
- **Scenario:** a Reviews board with ~100 built cards. Every 30 s `now` changes, so Observation invalidates every
  card body that read it. They all re-evaluate (D86 measured about 5 ms of SwiftUI work per card build). The
  `sections` assignment is unconditional and `@Observable` does not compare values, so the popover and the
  status-item observer (`StatusItemController.observeModel`) re-run too. The loop runs even when no window or
  popover is open. Together with M6 the app wakes at least twice every 30 s while idle.
- **Minimal fix:** (a) `if derived != sections { sections = derived }` in `tick()`. (b) Move the age labels into
  a leaf view (`AgeText(date:)`) that is the only reader of `model.now`, so a tick re-renders only those `Text`s.
  (c) Pause the tick while no window or popover is visible, and run one tick when one appears.

### M6. Engine monitor wakes every 30 s forever
- **Where:** `Sources/MergeCueEngine/Facade/MergeCueEngine.swift:74-84` (`staleCheckInterval` = 30 s,
  `RuntimeOptions.swift:55`).
- **Scenario:** with no working tasks, the app still wakes every 30 s and runs `tasks(states: [.working])` plus a
  settings read for maintenance, all day. This is cheap per run, but it prevents long idle periods (App Nap
  coalesces the timer somewhat).
- **Minimal fix:** sleep until the earliest `lease.expiresAt` among working tasks, capped at the maintenance due
  time. Re-arm when a lease is created or renewed. With no working tasks, sleep until maintenance is due.

### M7. Every change reloads all state, and heartbeats make it constant
- **Where:** `Sources/MergeCueEngine/Data/DataManagement.swift:177-202` (`snapshot()`),
  `Tasks/TaskLifecycle.swift:19-38` (`taskDetails`: 3 queries per task, every task ever), `Data/Maintenance.swift:119`
  (`worktreeCleanupCandidates` loads all terminal tasks again), and `MCPHandlers/AgentWriteHandlers.swift:66-74`
  (each `heartbeat` runs `transition`, which writes an activity row and calls `emit(.tasks)`;
  `TaskPersistence.swift:54-59`).
- **Scenario:** after a few months the owner has hundreds of finished tasks. Tasks are never deleted, only
  cascaded with their account; activities of terminal tasks are pruned after 90 days. While an agent works it
  heartbeats about every lease/3. Each heartbeat adds a row like "Heartbeat from Claude; lease renewed until …"
  to `task_activities` and triggers a full UI reload: all snapshots decoded, all attention items, and N×3 task
  queries. A long-running task gains hundreds of heartbeat rows, which the task history shows and every reload
  decodes. Each sync status change (`AccountSyncer.setStatus` calls `onChange(.syncStatus)` several times per
  cycle per account) also causes a full reload.
- **Minimal fix:** (a) do not record an activity for `.heartbeat`: renew the lease with `persistUpdate` and emit
  nothing, or keep only the last heartbeat time on the task. (b) Load activities, artifacts and approvals in three
  queries for all tasks (`WHERE task_id IN (…)`) or lazily for the selected task. Limit the snapshot to
  non-terminal tasks plus the newest N finished ones. (c) For `.syncStatus`-only changes, reload accounts and
  status only.

### M8. Overlapping `reloadAccounts` calls can orphan a running `AccountSyncer` (needs verification)
- **Where:** `Sources/MergeCueSync/Coordinator/SyncCoordinator.swift:320-378`. The actor suspends at
  `await syncer.status/account/watched` and `await syncer.stop()` (`:363`) between the
  `if let syncer = syncers[account.id]` check and `syncers[account.id] = syncer` (`:371`).
- **Scenario:** the owner reconnects an account (new credential), which calls `accountsDidChange()`. At the same
  time the checkout auto-mapping adds a mapping, which calls `accountsDidChange()` again, or the owner toggles
  "Enabled". Both calls see the old syncer, both decide `!sameProvider`, and both stop it. A builds and starts
  `S_A`. B then builds `S_B` and overwrites `syncers[X]`. `S_A` keeps polling on its own loop until the app quits.
  No duplicate notifications (inserted events are unique), but the account makes twice the requests, the request
  budget fills twice as fast, and `S_A` stays invisible to `stop()`/`refresh()`.
- **Minimal fix:** serialize reloads. Keep `private var reloadChain: Task<Void, Never>?` and have each call await
  the previous before running. Or, after `await syncer.stop()`, re-check `syncers[account.id] === syncer` and skip
  if another reload replaced it.

### M9. A restarted `AccountSyncer` can let the cancelled cycle's tail clobber the new cycle (needs verification)
- **Where:** `Sources/MergeCueSync/Coordinator/AccountSyncer.swift:95-123` (`start`/`stop`) and `:292-355`
  (`runCycle`: the cancelled branch restores `stoppedState ?? stateBefore`, then sets `cycleInProgress = false`).
- **Scenario:** the account is disabled and re-enabled (or `reloadAccounts` stops and restarts it) while a cycle
  is in flight. `stop()` cancels the loop, but the old `runCycle` keeps unwinding. `start()` clears `stoppedState`
  and starts a new loop and cycle. The old cycle then throws `CancellationError`, sets the status back to its
  `stateBefore` (overwriting the new cycle's `.syncing`), and sets `cycleInProgress = false` while the new cycle
  is still running. The next `request()` (a Refresh) sees `!cycleInProgress` and calls `startLoop`, which cancels
  the running cycle. The refresh's waiter is resumed by the cancelled cycle, so Refresh returns before anything
  synced.
- **Minimal fix:** give each cycle a generation number (`cycleGeneration &+= 1` in `runCycle`). The status
  restore and `cycleInProgress = false` only apply when `generation == cycleGeneration`.

### M10. One undecodable JSON row blanks the board (resilience)
- **Where:** `MergeCueDatabase.decode` (`MergeCueDatabase.swift:~143`) throws `StoreError.corrupted`, which makes
  the whole query fail: `snapshots(account:)`, `attentionItems`, `tasks(states:)`. `EngineBackend.loadState` then
  serves `lastState` forever, or an empty state at launch (`EngineBackend.swift:110-125`).
- **Scenario:** a stored row no longer decodes. One cause is a downgrade: Core enums such as `ChangeEventType`,
  `AttentionReason`, `ChangeRequestState`, `ThreadKind` and `CommentKind` are plain `String` raw-value enums with
  no unknown fallback, so a newer build's new case breaks an older build. Another cause is a model change in an
  update that is not backward compatible. Every reload after that fails, and the board shows nothing new until the
  owner resets data.
- **Minimal fix:** in the list queries, skip rows that fail to decode (log the id via `MCLog`) instead of failing
  the whole read. `detail_cache` already does this (`cachedDetail` drops and misses). Optionally add `unknown`
  fallbacks to the stored enums.

---

## Low

### L1. A stale reload can be applied over a newer one (needs verification)
`Sources/MergeCueUI/Backend/AppModel.swift:569-588`. When `revision != stateRevision` after the detached prepare,
the code applies `incoming` anyway. That state was loaded before the concurrent commit, so it can be older.
Scenario: the change-stream reload (R1) loads before a command's write lands. `send()`'s reload (R2) loads after
the write and commits first. R1 then sees the revision changed and applies the older state. Cards flicker back
until the next change event. Fix: tag `loadState` results with a monotonically increasing sequence number and drop
a result older than the committed one. Or, on a revision mismatch, call `reload()` again instead of applying.

### L2. `updateSyncPausedPullRequests` can lose a concurrent tracking change and can loop on errors
`Sources/MergeCueUI/Backend/FinishedPullRequests.swift:262-268`. It builds `updated` from the UI's
`state.trackingPreferences` (possibly stale) and fires `send(.setTrackingPreferences)` in an unstructured `Task`.
(a) If the owner just toggled "Include review requests" and the reload has not landed, archiving sends the old
value back, and the toggle is lost. (b) The function runs on every `finishApply`. If the send keeps failing (for
example the store write fails), each failure shows a banner and reloads, which calls `finishApply` again and sends
again: an endless banner loop. Fix: send only the archived set (a dedicated `.setArchivedChangeRequests(Set)`
command that the engine merges). Also remember the last set sent so the same failing value is not resent on every
apply.

### L3. Truncated listings look like departures
GitHub involved search stops at `maxInvolvedPages = 2` (`GitHubProvider.swift:78`). Bitbucket listings cap at
`maxPullRequestsPerListing = 500` and reviewer queries at the 30 most recently updated repositories
(`BitbucketCloudProvider.swift:293-296`). GitLab caps at 10 pages (`GitLabProvider.swift:170`). `ChangeRequestPage`
has no "truncated" flag. A tracked open PR past the cap is treated as departed: it is read once, then removed and
its items resolved. If it returns in the next listing it is read and re-derived again, which churns requests and
attention. `GitLabAPI.Paged.truncated` already exists but is dropped. Fix: add
`ChangeRequestPage.isTruncated`. When it is set, `SyncCycle` keeps stored open CRs of that scope (as it does for
`notModified`) instead of departing them.

### L4. Departed-PR attention reads and withdrawals are N+1 actor hops
`SyncCycle.swift:139,193,262`: `database.attentionItems(changeRequest:)` runs once per hydrated CR, once per
departed CR, and again for every touched key before `withdraw`. That is fine at current scale. Load
`attentionItems` once for the account (or for the CR set) per cycle.

### L5. Diff memory cache eviction is not LRU and has no byte bound
`AppModel+CodeContext.swift:76-80` evicts `changeRequestDiffs.keys.first(where:)`, an arbitrary dictionary order
that can be the diff currently on screen. The cap counts entries (24), not bytes. `logExcerpts` (`AppModel.swift:233`)
is never trimmed, though it grows slowly at 16 KiB per opened check. Fix: keep an access-ordered key list and a
byte budget.

### L6. `ETagCache` allows 32 MiB per account in memory (needs verification)
`ETagCache.swift` has defaults of 512 URLs and 32 MiB per `APIClient`. GitLab and Bitbucket hydration caches
several sub-resources per MR/PR, such as discussions and diffs. Three accounts in steady state could reach tens of
MB resident, more than the 25 MB RSS measured in demo mode (`docs/evidence/performance.md`). Fix: measure a live
day with real accounts. If it is high, lower the default to 8 MiB, or skip caching diff bodies (they already live
in `detail_cache`).

### L7. `secure_delete=ON` doubles write I/O on every upsert and prune
`SQLiteConnection.swift:81`. Each cycle upserts full snapshot JSON for hydrated CRs. With `secure_delete` the
freed pages are zeroed too, so WAL and disk writes roughly double on every cycle, prune and cache eviction. This
is a deliberate privacy choice; consider `secure_delete=FAST` (zeroes only within the WAL/journal) to keep most of
the benefit.

### L8. Instruction-file checks on every reload stat checkout paths synchronously
`EngineBackend+State.swift:52-64` calls `fileExists` for each mapped checkout × 2 names on every `loadState`, on
the `EngineBackend` actor (cooperative pool). A checkout on an unmounted network share can block for seconds.
Cache the result per path for a minute, or check off-pool.

### L9. Task update and activity write are not atomic
`TaskPersistence.swift:54-59`: `updateTask` and `appendActivity` are separate transactions, and the activity error
is only logged. A crash or write failure between them leaves a version bump with no history entry. Fold both into
one store call with one transaction.

### L10. `engine.snapshot()` is not one consistent read
`DataManagement.swift:177` says "One consistent read", but it issues separate actor calls (accounts, attention,
tasks, CRs …) that a sync batch can interleave with. As a result an attention item can reference a CR that is not
in the same snapshot for one frame. Either wrap it in one store-level read transaction, or document that it is not
atomic.

### L11. Quiet hours drop alerts instead of holding them (needs product confirmation)
`SyncCycle.swift:218-231`. Inside quiet hours or a pause, `NotificationGrouper` is skipped, and the events are
inserted, so no later cycle notifies them. The `setQuietHours` doc says alerts are "held back", but they are
dropped. The items stay in the inbox. If "held back" means "delivered after", queue a digest when the window
ends.

### L12. `AvatarImageStore.failures` grows without bound; expired avatar files linger
`AvatarImageStore.swift:39,70-78`: one entry per failed URL, never removed except on success. Old `.avatar` files
are removed only when read or when a write exceeds the cap (`AvatarDiskCache.evict`). Prune `failures` entries
older than the cooldown, and run `evict()` once at launch.

### L13. API permit held during retry back-off
`APIClient.perform` (`APIClient.swift:327-392`) keeps its concurrency permit (Bitbucket: 2) while sleeping for a
retry, up to 8 s backoff or a 60 s `Retry-After`. During that time other reads for the account queue behind it.
Release the permit before `clock.sleep` and re-acquire it afterwards.

### L14. SVG path parser can spin on an implicit repeat after `z` (static data only)
`BrandMarks.swift:57-130`: after `z`, a number with no new command keeps `command == z`, so the loop never
advances. Only bundled brand paths are parsed, so this cannot be triggered today. Make `z` return `path` when the
next byte is not a command.

---

## Checked and fine (no action)
- No `try!`, force unwraps, `as!` or `fatalError` in shipping code. The two `preconditionFailure`s guard static
  regex and URL literals. Array indexing sites are guarded (`MarkdownParser`, `PromptTemplateEditor`,
  `TaskReview`, `AuroraGlow`).
- Blocking process I/O: `WorkspaceInspector/Process/ProcessRunner.swift` (GCD) and
  `AgentHandoff/Process/ProcessRunner.swift` (dedicated `Thread`) are off the pool. `MCPServerVerifier` uses
  `readabilityHandler` and async polling. `waitUntilExit`/`readDataToEndOfFile` appear only in fixtures and
  `mergecue-agent-sim`.
- Retries: `RetryPolicy` allows 3 attempts, `Retry-After` > 60 s surfaces `.rateLimited`, and the scheduler
  backs off with jitter. Durations go through `MCClockLimits.sanitizedSleep`, so there is no `Duration` trap.
- Pagination: every loop has a page cap and a `seen` set (Bitbucket). GitLab handles both `x-next-page` and the
  `Link` header. Next links are checked for the same origin.
- GitLab `id` vs `iid`: keys use `remoteID = mr.id`, `number = mr.iid`, and API paths use `iid`
  (`GitLabAPI.swift:28`). This is consistent.
- Schema/migrations: forward-only, one transaction per migration, and `schemaTooNew` is refused. Hot queries are
  indexed: CRs by account/updated, events by cr/detected, attention by dedupe/cr/disposition, tasks by state/cr,
  activities by task, detail_cache by access.
- Bounded caches: `ETagCache` (LRU), `GitLabLinkCache` (20 k), `UIFormat.displayCache` (4 k), avatars (400 in
  memory / 25 MiB on disk), `ProviderRequestLedger` (1 h window), detail cache (byte cap plus age).
- `AuroraGlow` stops its CA animations when the window is occluded. The status-item appearance loop (D55) is
  debounced.
- IPC uses `DispatchSource`s on private queues, with no blocking reads on the pool.

## Files over ~600 lines (CLAUDE.md rule)
| Lines | File |
| --- | --- |
| 984 | `Sources/MergeCueUI/Backend/AppModel.swift` |
| 979 | `Sources/mergecue-snapshots/main.swift` (dev tool) |
| 914 | `Sources/MergeCueUI/Window/Inbox/InboxList.swift` |
| 838 | `Sources/MergeCueUI/Window/Settings/SettingsPanes.swift` |
| 775 | `Sources/MergeCueUI/Window/ChangeRequests/ChangeRequestPanel.swift` |
| 704 | `Sources/MergeCueUI/Window/Tasks/TaskReview.swift` |
| 623 | `Sources/MergeCueUI/Popover/PopoverView.swift` |
