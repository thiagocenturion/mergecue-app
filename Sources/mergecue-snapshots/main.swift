// mergecue-snapshots — visual QA for MergeCueUI with synthetic preview data.
//
//   swift run mergecue-snapshots                 Render every screen (light + dark) to docs/evidence/snapshots/
//   swift run mergecue-snapshots --out <dir>     … to another directory
//   swift run mergecue-snapshots --only popover  Render scenes whose name contains "popover"
//   swift run mergecue-snapshots --app [variant] Run the app interactively with preview data
//                                                (variants: standard, authExpired, allCaughtUp, noAccounts, marketing)
//   swift run mergecue-snapshots --no-engine-demo  Skip the engine-demo-* set
//   swift run -c release mergecue-snapshots --bench  Time list derivations and scrolling (variant large, Bench.swift)
//   swift run -c release mergecue-snapshots --bench-card  Time building one Inbox card (CardBench.swift)
//   swift run -c release mergecue-snapshots --bench-detail  Time switching the selected PR/MR or inbox item (DetailBench.swift)
//   swift run -c release mergecue-snapshots --probe  Reviews board with 100+ review PRs: open, scroll, select, mark (PerfProbe.swift)
//
// Preview scenes are labeled "Preview data". The engine-demo-* scenes run the real engine and adapters over the
// bundled demo fixtures (MergeCueRuntime.makeDemo in a temporary MERGECUE_HOME, no IPC server) and are labeled
// "Demo data". Nothing is fetched from providers.
//
// Window scenes render the real `MainWindowView` at the window size and composite the title bar controls of a titled
// window configured exactly like the app's (full-size content, transparent title bar), so the traffic lights are in
// the picture and any overlap with the sidebar is visible. Scene names starting with 1-4 correspond to the owner's
// mockups in Design/mockups/; a11y-* scenes show the minimum window size and the "Larger" text size.

import AppKit
import Darwin
import MergeCueCore
import MergeCueRuntime
import MergeCueUI
import SwiftUI

let arguments = CommandLine.arguments

func argument(after flag: String) -> String? {
    guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
    let value = arguments[index + 1]
    return value.hasPrefix("--") ? nil : value
}

if arguments.contains("--app") {
    let variant = argument(after: "--app").flatMap(PreviewVariant.init(rawValue:)) ?? .standard
    let app = NSApplication.shared
    let delegate = MergeCueAppDelegate(backendFactory: { MergeCuePreview.makeBackend(variant: variant) })
    delegate.showsWindowOnLaunch = !arguments.contains("--menu-bar-only")
    app.delegate = delegate
    app.run()
    exit(0)
}

if arguments.contains("--bench-card") {
    _ = NSApplication.shared
    runCardBench()
    exit(0)
}

if arguments.contains("--bench-detail") {
    _ = NSApplication.shared
    runDetailBench()
    exit(0)
}

if arguments.contains("--bench-board-card") {
    _ = NSApplication.shared
    runBoardCardBench()
    exit(0)
}

if arguments.contains("--probe") {
    _ = NSApplication.shared
    runPerfProbe()
    exit(0)
}

if arguments.contains("--bench") {
    _ = NSApplication.shared
    runListBench()
    exit(0)
}

// MARK: - Scenes

enum SceneKind {
    /// A single view sized to fit (popover, sheets).
    case view((AppModel) -> AnyView)
    /// The main window.
    case window
    /// The menu bar icon on light and dark menu bar strips.
    case menuBar
}

struct Scene {
    var name: String
    var variant: PreviewVariant = .standard
    var size: NSSize?
    var configure: (AppModel) -> Void = { _ in }
    var kind: SceneKind
    /// Edits the preview state before the model is built (scenes render synchronously).
    var prepare: ((inout AppState) -> Void)?
}

let now = MergeCuePreview.referenceDate()
let outputDirectory = URL(filePath: argument(after: "--out") ?? "docs/evidence/snapshots", directoryHint: .isDirectory)
let filter = argument(after: "--only")
let windowSize = MainWindowMetrics.defaultSize
let popover = SceneKind.view { AnyView(PopoverView(model: $0)) }
let window = SceneKind.window

/// Mirrors what the preview backend returns for the ready task (the backend is async; scenes render synchronously).
func samplePreview(_ model: AppModel, _ action: RemoteActionKind) -> ActionPreview {
    let ready = model.state.tasks.first { $0.task.state == .readyForReview }
    let taskID = ready?.id ?? TaskID.generate()
    let isPatch = action == .applyPatch
    return ActionPreview(
        id: "pv_snapshot", taskID: taskID, action: action,
        title: isPatch ? "Apply patch to ~/Developer/acme/payments-api-clean" : "Post reply on acme/payments-api #61",
        target: isPatch ? "~/Developer/acme/payments-api-clean · branch feature/network-retry · base c4d5e6f"
                        : "GitHub · mona-dev · thread · Sources/Payments/RetryPolicy.swift:22",
        body: isPatch ? (ready?.artifact(.diff)?.content ?? "") : (ready?.task.proposedReply ?? ""),
        headSHA: ready?.task.trigger.headSHA, fingerprint: "3f9a1c7e5b2d4f60a8c1e3b5d7f9a1c3",
        warnings: [isPatch ? "MergeCue checks for a clean state and conflicts right before applying."
                           : "MergeCue re-checks the thread and head right before posting.",
                   "Preview data: approving records your decision, but nothing is written or posted."],
        canApprove: isPatch,
        blockedReason: isPatch ? nil : "Remote writes are off for GitHub · mona-dev. Turn them on in Settings › Accounts to post or resolve.",
        createdAt: now, isSimulated: true)
}

/// GitHub #42: the "changes requested" review added to the CI failure task (one task for both, D38).
func attachReviewToCITask(_ state: inout AppState) {
    guard let review = state.attention.first(where: { $0.providerKind == .github && $0.number == 42 && $0.reason == .changesRequested }),
          let ci = state.attention.first(where: { $0.providerKind == .github && $0.number == 42 && $0.reason == .ciFailed }),
          let taskIndex = state.tasks.firstIndex(where: { $0.task.coveredAttentionIDs.contains(ci.id) || $0.id == ci.linkedTaskID }),
          let reviewIndex = state.attention.firstIndex(where: { $0.id == review.id })
    else { return }
    let snapshot = state.changeRequests.first { $0.key == review.changeRequest }
    let thread = review.thread.flatMap { snapshot?.thread($0) }
    let quoted = (thread?.comments ?? []).suffix(2).map {
        UntrustedText.bounded(source: UntrustedText.Source.reviewComment, author: $0.author.username, createdAt: $0.createdAt, text: $0.body, maxBytes: 4_096)
    }
    state.tasks[taskIndex].task.attachments.append(TaskAttachment(
        attentionItemID: review.id, reason: review.reason, thread: review.thread, attachedAt: now.addingTimeInterval(-6 * 60),
        headSHA: snapshot?.summary.headSHA, quoted: quoted, anchor: thread?.anchor
    ))
    state.attention[reviewIndex].linkedTaskID = state.tasks[taskIndex].id
    state.attention[reviewIndex].isUnread = false
}

func showCITask(_ model: AppModel) {
    model.screen = .tasks
    let ci = model.state.attention.first { $0.providerKind == .github && $0.number == 42 && $0.reason == .ciFailed }
    model.selectedTaskID = ci.flatMap { model.activeTask(for: $0)?.id }
}

/// Marks one approved pull request's approvals unseen, so its highlight shows.
func forgetOneApproval(_ model: AppModel) {
    if let approved = model.state.changeRequests.first(where: {
        $0.summary.state == .open && $0.summary.involvement.contains(.authored) && !ApprovalDerivation.approvers($0).people.isEmpty
    }) {
        model.seenApprovals[approved.key.id] = []
    }
}

func showTask(_ state: TaskState) -> (AppModel) -> Void {
    { model in
        model.screen = .tasks
        model.selectedTaskID = model.state.tasks.first { $0.task.state == state }?.id
    }
}

/// D48–D49 scenes, kept apart so the main array stays quick to type-check.
func d48Scenes() -> [Scene] {
    var list: [Scene] = []
    list.append(
        Scene(name: "window-inbox-tabs", size: windowSize, configure: { model in
            model.screen = .inbox
            model.detailTabsEnabled = true
            for item in model.state.attention.filter({ $0.disposition == .open }).prefix(3) { model.selectedAttentionID = item.id }
        }, kind: window)
    )
    list.append(
        Scene(name: "window-sidebar-collapsed", size: windowSize, configure: { model in
            model.screen = .inbox
            model.sidebarCollapsed = true
            model.detailTabsEnabled = false
            model.selectedAttentionID = model.state.attention.first { $0.providerKind == .github && $0.number == 42 && $0.reason == .changesRequested }?.id
        }, kind: window)
    )
    list.append(
        Scene(name: "popover-pull-requests", configure: { $0.popoverTab = .pullRequests }, kind: popover),
        // D49: a dragged split (wide Inbox detail) and the roomier card padding.
    )
    list.append(
        // D64: a card whose task is done reads as addressed (green check, task progress, "View task").
        Scene(name: "window-inbox-addressed", size: windowSize, configure: { model in
            model.screen = .inbox
            model.detailTabsEnabled = false
            model.showReadInInbox = true
            model.inboxFilter.status = .done
            model.inboxFilter.collapseRead = false
            for highlight in model.approvalHighlights { model.markApprovalsSeen(highlight.changeRequest) }
            model.selectedAttentionID = model.state.attention.first { $0.disposition == .resolved && $0.linkedTaskID != nil }?.id
        }, kind: window)
    )
    list.append(
        Scene(name: "window-inbox-wide-detail", size: windowSize, configure: { model in
            model.screen = .inbox
            model.detailTabsEnabled = false
            model.setSplitWidth("inbox", 760)
            model.selectedAttentionID = model.state.attention.first { $0.providerKind == .github && $0.number == 42 && $0.reason == .changesRequested }?.id
        }, kind: window)
    )
    // D73: the split line dragged all the way right; the detail holds at 360 pt. Tabs on, with the close-all button.
    list.append(Scene(name: "window-prs-wide-list", size: windowSize, configure: { model in
        model.screen = .changeRequests
        model.detailTabsEnabled = true
        model.setSplitWidth("pullRequests", 2_000)
        for snapshot in model.state.changeRequests.prefix(3) { model.selectedChangeRequestID = snapshot.key.id }
    }, kind: window))
    list.append(Scene(name: "window-inbox-narrow-detail", size: windowSize, configure: { model in
        model.screen = .inbox
        model.detailTabsEnabled = true
        model.setSplitWidth("inbox", 100)
        model.selectedAttentionID = model.state.attention.first { $0.providerKind == .github && $0.number == 42 && $0.reason == .changesRequested }?.id
    }, kind: window))
    // D50: a list dragged below what its content needs is held at its minimum.
    list.append(Scene(name: "window-prs-narrow-list", size: windowSize, configure: { model in
        model.screen = .changeRequests
        model.detailTabsEnabled = false
        model.setSplitWidth("pullRequests", 120)
        model.selectedChangeRequestID = model.state.changeRequests.first?.key.id
    }, kind: window))
    return list
}

/// D74 scenes: Reviews and Pull requests as a board of cards, with groups, a stack and the detail panel.
func d74Scenes() -> [Scene] {
    let number: @MainActor (AppModel, ProviderKind, Int) -> String? = { model, kind, number in
        model.state.changeRequests.first { $0.summary.providerKind == kind && $0.summary.key.number == number }?.id
    }
    let groups: @MainActor (AppModel) -> Void = { model in
        let board = model.changeRequestBoard
        let tiles = board.sections.flatMap(\.tiles)
        if let stack = tiles.first(where: { $0.stack != nil }) {
            model.addBoardGroup(.pullRequests, named: "Refunds v2", with: stack)
        }
        let infra = tiles.filter { tile in
            tile.stack == nil && ["deps/swift-nio-2.81", "mona/payout-rounding"].contains(model.snapshot(id: tile.id)?.summary.sourceBranch ?? "")
        }
        let id = model.addBoardGroup(.pullRequests, named: "Platform chores", with: infra.first)
        for tile in infra.dropFirst() { model.moveBoardTile(tile, to: .group(id), before: nil, in: .pullRequests) }
        model.updateBoard(.pullRequests) { $0.recolorGroup(id, .amber) }
    }
    return [
        Scene(name: "window-board-prs", size: windowSize, configure: { model in
            model.screen = .changeRequests
        }, kind: window),
        Scene(name: "window-board-prs-groups", size: NSSize(width: 1_560, height: 980), configure: { model in
            model.screen = .changeRequests
            groups(model)
        }, kind: window),
        Scene(name: "window-board-prs-detail", size: windowSize, configure: { model in
            model.screen = .changeRequests
            model.detailTabsEnabled = false
            groups(model)
            model.selectedChangeRequestID = number(model, .github, 63)
        }, kind: window),
        // Provider markup (D95): Bitbucket emoji and mentions, shortcodes and a table whose cells wrap.
        Scene(name: "window-pr-markup", size: windowSize, configure: { model in
            model.screen = .changeRequests
            model.detailTabsEnabled = false
            groups(model)
            model.selectedChangeRequestID = number(model, .github, 63)
        }, kind: window, prepare: { state in
            guard let index = state.changeRequests.firstIndex(where: { $0.summary.providerKind == .github && $0.key.number == 63 })
            else { return }
            state.changeRequests[index].description = """
            Since when are specs in a separate folder? :thinking:{: data-emoji-id='1f914' data-emoji-text='🤔' } \
            @{6273a6f5b27b16006fba5cb9} Done :white_check_mark:{: data-emoji-id='2705' data-emoji-text='✅' }

            | | 5 Messages |
            |---|---|
            | :blue_book: | Last computed release app size for the payments team: 12.1 MB (12,712,684 bytes). Threshold: 5.1 MB (5,360,000 bytes). |
            | :blue_book: | Debug app size impact from this pull request: -8 kB (-8,256 bytes). Limit: 300 kB (307,200 bytes). |
            | :blue_book: | For more information and troubleshooting steps, see the app size guide. |

            Generated by :no_entry_sign: Danger
            """
        }),
        Scene(name: "window-board-reviews", size: windowSize, configure: { model in
            model.screen = .reviews
            model.collapsedReviewLanes = []
        }, kind: window),
        Scene(name: "window-board-reviews-detail", size: windowSize, configure: { model in
            model.screen = .reviews
            model.detailTabsEnabled = false
            model.selectedChangeRequestID = number(model, .gitlab, 325)
        }, kind: window),
        // Blocks as columns: the stack's group beside the chores group (as a list), the ungrouped section between.
        Scene(name: "window-board-prs-columns", size: NSSize(width: 1_560, height: 980), configure: { model in
            model.screen = .changeRequests
            groups(model)
            let ids = model.boardLayout(.pullRequests).groups.map { BoardBlock.group($0.id) }
            if ids.count == 2 {
                model.moveBoardBlock(ids[1], to: ids[0], edge: .trailing, in: .pullRequests)
                model.setBoardBlockList(ids[1], true, in: .pullRequests)
                model.moveBoardBlock(BoardBlock.auto("open"), to: ids[0], edge: .below, in: .pullRequests)
            }
        }, kind: window),
        // A merged card selected (D82, D83): violet chip and wash, and its actions with the Archive button.
        Scene(name: "window-board-prs-merged-selected", size: NSSize(width: 1_560, height: 980), configure: { model in
            model.screen = .changeRequests
            model.detailTabsEnabled = false
            groups(model)
            model.selectedChangeRequestID = number(model, .gitlab, 39)
        }, kind: window),
        // A merged card just archived (D92): the banner offers Undo.
        Scene(name: "window-board-prs-archived-undo", size: NSSize(width: 1_560, height: 980), configure: { model in
            model.screen = .changeRequests
            model.detailTabsEnabled = false
            groups(model)
            if let id = number(model, .gitlab, 39) { model.archivePullRequests([id]) }
        }, kind: window),
        // A re-run (D84): #57's check failed, then a newer run passed. The card shows passing checks; the Checks tab
        // lists the older run dimmed, without its failure log.
        Scene(name: "window-board-prs-rerun", size: NSSize(width: 1_560, height: 980), configure: { model in
            model.screen = .changeRequests
            model.detailTabsEnabled = true
            groups(model)
            guard let id = number(model, .github, 57) else { return }
            var state = model.state
            if let index = state.changeRequests.firstIndex(where: { $0.id == id }),
               var passed = state.changeRequests[index].checks.first {
                passed.startedAt = passed.startedAt ?? model.now.addingTimeInterval(-600)
                var failed = passed
                failed.key = CheckKey(changeRequest: passed.key.changeRequest, source: passed.key.source, remoteID: passed.key.remoteID + "-old")
                failed.status = .failure
                failed.summary = "Process completed with exit code 1."
                failed.startedAt = passed.startedAt?.addingTimeInterval(-1_800)
                failed.completedAt = failed.startedAt?.addingTimeInterval(300)
                state.changeRequests[index].checks = [failed, passed]
                state.changeRequests[index].aggregateCheckState = AggregateCheckState.aggregate([failed, passed])
                model.apply(state)
            }
            model.selectedChangeRequestID = id
            model.changeRequestTab = .checks
        }, kind: window),
        Scene(name: "window-board-reviews-columns", size: NSSize(width: 1_560, height: 980), configure: { model in
            model.screen = .reviews
            model.collapsedReviewLanes = []
            let lanes = [ReviewLane.toReview, .changesRequested, .approved].map { BoardBlock.auto($0.rawValue) }
            model.moveBoardBlock(lanes[1], to: lanes[0], edge: .trailing, in: .reviews)
            model.moveBoardBlock(lanes[2], to: lanes[1], edge: .trailing, in: .reviews)
            for lane in lanes { model.setBoardBlockList(lane, true, in: .reviews) }
        }, kind: window),
        Scene(name: "window-board-list-groups", size: windowSize, configure: { model in
            model.screen = .changeRequests
            groups(model)
            model.setViewMode(.list, for: .pullRequests)
            model.detailTabsEnabled = false
            model.selectedChangeRequestID = number(model, .github, 57)
        }, kind: window),
        // D76: your own pull request: no review actions, threads with code first, indented replies and AI actions.
        Scene(name: "window-own-pr-threads", size: NSSize(width: 1_560, height: 1_400), configure: { model in
            model.screen = .changeRequests
            model.detailTabsEnabled = false
            model.setSplitWidth("pullRequests.boardDetail", 760)
            model.selectedChangeRequestID = number(model, .github, 42)
        }, kind: window),
        Scene(name: "window-own-pr-thread-panel", size: NSSize(width: 1_560, height: 1_000), configure: { model in
            model.screen = .changeRequests
            model.detailTabsEnabled = false
            if let id = number(model, .github, 42), let snapshot = model.snapshot(id: id),
               let thread = snapshot.threads.first(where: { $0.anchor != nil }) {
                model.startThreadAI(snapshot.key, thread: thread.key, goal: .tests)
            }
        }, kind: window),
        Scene(name: "window-board-narrow", size: MainWindowMetrics.minimumSize, configure: { model in
            model.screen = .changeRequests
            model.selectedChangeRequestID = number(model, .github, 42)
        }, kind: window),
    ]
}

/// D53 scenes: the Reviews screen with every lane open, and the prompt shown while reviews are not tracked.
func d53Scenes() -> [Scene] {
    var list: [Scene] = []
    list.append(Scene(name: "window-reviews", size: windowSize, configure: { model in
        model.screen = .reviews
        model.collapsedReviewLanes = []
        model.selectedChangeRequestID = model.state.changeRequests.first {
            $0.summary.providerKind == .bitbucketCloud && $0.summary.key.number == 12
        }?.id
    }, kind: window))
    // D67: the author filter row with one author picked, on the Reviews screen and in the Inbox.
    list.append(Scene(name: "window-reviews-authors", size: windowSize, configure: { model in
        model.screen = .reviews
        model.collapsedReviewLanes = []
        if let first = model.reviewAuthorOptions.first { model.reviewFilter.authors = first.keys }
    }, kind: window))
    // D68: local review marks: one PR with an AI review running, one marked as commented.
    let markReviews: @MainActor (AppModel) -> Void = { model in
        let entries = model.allReviewQueue.toReview.filter { !$0.status.needsReapproval }
        for (offset, entry) in entries.prefix(2).enumerated() {
            model.setReviewMark(offset == 0 ? .aiReviewing : .commented, for: entry.key)
            model.reviewMarks[entry.id]?.markedAt = model.now.addingTimeInterval(-12 * 60)
        }
    }
    list.append(Scene(name: "window-reviews-marks", size: windowSize, configure: { model in
        model.screen = .reviews
        model.collapsedReviewLanes = []
        markReviews(model)
        model.selectedChangeRequestID = model.allReviewQueue.aiReviewing.first?.id
    }, kind: window))
    list.append(Scene(name: "window-inbox-reviews-marks", size: windowSize, configure: { model in
        model.screen = .inbox
        model.detailTabsEnabled = false
        model.inboxFilter.scope = .reviewing
        model.collapsedReviewLanes = []
        markReviews(model)
    }, kind: window))
    list.append(Scene(name: "window-inbox-authors", size: windowSize, configure: { model in
        model.screen = .inbox
        model.detailTabsEnabled = false
        let options = model.inboxAuthorOptions
        model.inboxFilter.authors = options.prefix(2).reduce(into: []) { $0.formUnion($1.keys) }
    }, kind: window))
    list.append(Scene(name: "window-reviews-untracked", size: windowSize, configure: { model in
        model.screen = .reviews
    }, kind: window, prepare: { $0.trackingPreferences = .authoredOnly }))
    // D54: the popover's Reviews tab, and its Inbox narrowed to your own PRs with the Mine chip.
    list.append(Scene(name: "popover-reviews", configure: { $0.popoverTab = .reviews }, kind: popover))
    list.append(Scene(name: "popover-inbox-mine", configure: { $0.inboxFilter.scope = .mine }, kind: popover))
    // D56: the Inbox's Reviews filter shows the review lanes, in the popover and the window.
    list.append(Scene(name: "popover-inbox-reviews", configure: { model in
        model.inboxFilter.scope = .reviewing
        model.collapsedReviewLanes = []
    }, kind: popover))
    // D59: Approve (writes off, so it opens the provider page with the outside glyph) in the Inbox detail and in
    // the Reviews detail.
    list.append(Scene(name: "window-inbox-approve", size: windowSize, configure: { model in
        model.screen = .inbox
        model.detailTabsEnabled = false
        model.selectedAttentionID = model.state.attention.first { $0.reason == .reviewRequested && $0.providerKind == .github }?.id
    }, kind: window))
    list.append(Scene(name: "window-reviews-approve", size: windowSize, configure: { model in
        model.screen = .reviews
        model.detailTabsEnabled = false
        model.collapsedReviewLanes = []
        model.selectedChangeRequestID = model.state.changeRequests.first {
            $0.summary.providerKind == .bitbucketCloud && $0.summary.key.number == 12
        }?.id
    }, kind: window))
    list.append(Scene(name: "popover-ready", configure: { model in
        model.collapsedPopoverSections = [.needsYou, .inProgress]
    }, kind: popover))
    list.append(Scene(name: "window-inbox-reviews", size: windowSize, configure: { model in
        model.screen = .inbox
        model.inboxFilter.scope = .reviewing
        model.selectedChangeRequestID = model.inboxReviewQueue.changesRequested.first?.id
    }, kind: window))
    return list
}

/// D60: handoffs without MCP (one item, and a task covering several) and "Review with AI" in both modes.
func d60Scenes() -> [Scene] {
    let reviewRequested: (AppModel) -> ChangeRequestKey? = { model in
        model.state.attention.first { $0.reason == .reviewRequested && $0.providerKind == .github }?.changeRequest
    }
    return [
        Scene(name: "window-task-handoff-prompt", size: windowSize, configure: { model in
            showTask(.waitingForAgent)(model)
            model.agentPromptMode = .standalone
        }, kind: window),
        Scene(name: "window-task-merged-prompt", size: NSSize(width: windowSize.width, height: 1500), configure: { model in
            showCITask(model)
            model.agentPromptMode = .standalone
        }, kind: window, prepare: attachReviewToCITask),
        Scene(name: "window-review-handoff", size: windowSize, configure: { model in
            model.agentPromptMode = .standalone
            if let key = reviewRequested(model) { model.startReview(key) }
        }, kind: window),
        Scene(name: "window-review-handoff-mcp", size: windowSize, configure: { model in
            model.agentPromptMode = .mcp
            if let key = reviewRequested(model) { model.startReview(key, focus: .logic) }
        }, kind: window),
        // D72: the panel beside the list and detail in a wide window, and a self-review of your own pull request.
        Scene(name: "window-review-panel-wide", size: NSSize(width: 1_560, height: windowSize.height), configure: { model in
            model.agentPromptMode = .standalone
            if let key = reviewRequested(model) { model.startReview(key) }
        }, kind: window),
        Scene(name: "window-review-panel-own", size: windowSize, configure: { model in
            model.agentPromptMode = .standalone
            if let mine = model.state.changeRequests.first(where: { $0.summary.involvement.contains(.authored) && $0.summary.state == .open }) {
                model.startReview(mine.key)
            }
        }, kind: window),
    ]
}

/// D88: the prompt editor suggesting variables after `{`, and a custom prompt with comment links in the handoff panel.
func d88Scenes() -> [Scene] {
    let body = "{{context}}\n\nAddress the comment at {{comment_url}} on {{branch}}.\nAll threads:\n{{comment_urls}}\n\nKeep {{unknown}} as written.\n\nAlso see "
    let custom: (AppModel) -> Void = { model in
        model.savePrompt(SavedPrompt(scenario: .address, name: "Fix with links", body: "Fix it.\n\nComments:\n{{comment_urls}}", updatedAt: now))
    }
    let sheetSize = NSSize(width: 560, height: 640)
    return [
        Scene(name: "sheet-prompt-editor-variables", size: sheetSize, kind: .view { model in
            AnyView(MergeCuePreview.promptEditorSheet(model: model, scenario: .address, name: "Fix with links", body: body)
                .background(Color(nsColor: .windowBackgroundColor)))
        }),
        Scene(name: "sheet-prompt-editor-suggestions", size: sheetSize, kind: .view { model in
            AnyView(MergeCuePreview.promptEditorSheet(model: model, scenario: .address, name: "Fix with links", body: body, typing: "{com")
                .background(Color(nsColor: .windowBackgroundColor)))
        }),
        Scene(name: "window-task-handoff-mcp-custom-prompt", size: windowSize, configure: { model in
            custom(model)
            showTask(.waitingForAgent)(model)
            model.agentPromptMode = .mcp
        }, kind: window),
        Scene(name: "window-task-handoff-prompt-custom", size: windowSize, configure: { model in
            custom(model)
            showTask(.waitingForAgent)(model)
            model.agentPromptMode = .standalone
        }, kind: window),
    ]
}

let scenes: [Scene] = [
    // The four mockup screens.
    Scene(name: "1-main-inbox", size: windowSize, configure: { model in
        model.screen = .inbox
        model.selectedAttentionID = model.state.attention.first {
            $0.providerKind == .github && $0.number == 42 && $0.reason == .changesRequested
        }?.id
    }, kind: window),
    Scene(name: "2-menubar-popover", kind: popover),
    Scene(name: "3-agent-handoff", size: windowSize, configure: showTask(.waitingForAgent), kind: window),
    Scene(name: "window-task-handoff-collapsed", size: windowSize, configure: { model in
        showTask(.waitingForAgent)(model)
        model.handoffCollapsed = true
    }, kind: window),
    Scene(name: "4-result-review", size: windowSize, configure: showTask(.readyForReview), kind: window),
    Scene(name: "menubar-icon", kind: .menuBar),

    // Other states.
    Scene(name: "popover-keyboard-selection", configure: { model in
        model.movePopoverSelection(by: 1)
        model.movePopoverSelection(by: 1)
    }, kind: popover),
    Scene(name: "popover-after-fix-with-ai", configure: { model in
        if let waiting = model.state.tasks.first(where: { $0.task.state == .waitingForAgent }) {
            model.handoffOffer = HandoffOffer(taskID: waiting.id)
        }
    }, kind: popover),
    Scene(name: "popover-empty", variant: .allCaughtUp, kind: popover),
    Scene(name: "popover-error", variant: .authExpired, kind: popover),
    Scene(name: "popover-onboarding", variant: .noAccounts, kind: popover),
    // A new approval on one of your PRs (D47), in the Inbox and the popover.
    Scene(name: "window-inbox-approval", size: windowSize, configure: { model in
        model.screen = .inbox
        forgetOneApproval(model)
    }, kind: window),
    Scene(name: "popover-approval", configure: forgetOneApproval, kind: popover),
    // PR groups (D46): one collapsed in the Inbox and one in the popover.
    Scene(name: "window-inbox-group-collapsed", size: windowSize, configure: { model in
        model.screen = .inbox
        if let item = model.state.attention.first(where: { $0.providerKind == .github && $0.number == 42 && $0.reason == .changesRequested }) {
            model.toggleInboxGroup(item.changeRequest)
        }
        model.selectedAttentionID = model.state.attention.first { $0.providerKind == .bitbucketCloud && $0.reason == .reviewerQuestion }?.id
    }, kind: window),
    Scene(name: "popover-group-collapsed", configure: { model in
        if let group = model.popoverGroups(.needsYou).first { model.togglePopoverGroup(group) }
    }, kind: popover),
    Scene(name: "window-inbox-ci", size: windowSize, configure: { model in
        model.screen = .inbox
        model.selectedAttentionID = model.state.attention.first { $0.providerKind == .gitlab && $0.reason == .ciFailed }?.id
    }, kind: window),
    Scene(name: "window-inbox-question", size: windowSize, configure: { model in
        model.screen = .inbox
        model.selectedAttentionID = model.state.attention.first { $0.providerKind == .bitbucketCloud && $0.reason == .reviewerQuestion }?.id
    }, kind: window),
    Scene(name: "window-inbox-empty", variant: .allCaughtUp, size: windowSize, configure: { model in
        model.screen = .inbox
    }, kind: window),
    Scene(name: "window-pr-detail", size: windowSize, configure: { model in
        model.screen = .changeRequests
        model.selectedChangeRequestID = model.state.changeRequests.first {
            $0.summary.providerKind == .github && $0.summary.key.number == 42
        }?.id
    }, kind: window),
    Scene(name: "window-prs-account-errors", variant: .authExpired, size: windowSize, configure: { model in
        model.screen = .changeRequests
        model.selectedChangeRequestID = model.state.changeRequests.first {
            $0.summary.providerKind == .bitbucketCloud && $0.summary.key.number == 42
        }?.id
    }, kind: window),
    Scene(name: "window-tasks", size: windowSize, configure: { $0.screen = .tasks }, kind: window),
    Scene(name: "window-tasks-finished", size: windowSize, configure: { model in
        model.screen = .tasks
        model.showsFinishedTasks = true
    }, kind: window),
    Scene(name: "window-tasks-merged", size: windowSize, configure: { $0.screen = .tasks }, kind: window, prepare: attachReviewToCITask),
    Scene(name: "window-task-merged", size: NSSize(width: windowSize.width, height: 1500), configure: showCITask, kind: window,
          prepare: attachReviewToCITask),
    Scene(name: "window-task-working", size: windowSize, configure: showTask(.working), kind: window),
    Scene(name: "window-task-blocked", size: windowSize, configure: showTask(.blocked), kind: window),
    Scene(name: "window-task-stale", size: windowSize, configure: showTask(.stale), kind: window),
    Scene(name: "window-task-failed", size: windowSize, configure: showTask(.failed), kind: window),
    Scene(name: "window-review-tests", size: windowSize, configure: { model in
        showTask(.readyForReview)(model)
        model.reviewTab = .tests
    }, kind: window),
    Scene(name: "window-rules", size: windowSize, configure: { model in
        model.screen = .rules
        model.selectedRuleID = model.state.rules.first { $0.origin == .agentProposal }?.id
    }, kind: window),
    Scene(name: "window-settings-accounts", variant: .authExpired, size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .accounts
    }, kind: window),
    Scene(name: "window-settings-agents", size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .agents
    }, kind: window),
    // Access modes (D103): Prompts only and No AI, and the License pane (licensing off in snapshots, D104).
    Scene(name: "window-settings-agents-prompts-only", size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .agents
    }, kind: window, prepare: { $0.agentIntegration = .promptsOnly }),
    Scene(name: "window-settings-agents-no-ai", size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .agents
    }, kind: window, prepare: { $0.agentIntegration = .off }),
    Scene(name: "window-inbox-no-ai", size: windowSize, configure: { model in
        model.screen = .inbox
        model.selectedAttentionID = model.state.attention.first { $0.reason == .reviewRequested }?.id
    }, kind: window, prepare: { $0.agentIntegration = .off }),
    Scene(name: "popover-no-ai", configure: { _ in }, kind: popover, prepare: { $0.agentIntegration = .off }),
    Scene(name: "window-settings-license", size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .license
    }, kind: window),
    Scene(name: "window-settings-about", size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .about
    }, kind: window),
    // Accessibility: the smallest window (icon-only sidebar), Settings › Text size "Larger", Settings › General.
    Scene(name: "a11y-window-minimum-size", size: MainWindowMetrics.minimumSize, configure: { model in
        model.screen = .inbox
        model.selectedAttentionID = model.state.attention.first {
            $0.providerKind == .github && $0.number == 42 && $0.reason == .changesRequested
        }?.id
    }, kind: window),
    Scene(name: "a11y-inbox-larger-text", size: windowSize, configure: { model in
        model.textSize = .larger
        model.screen = .inbox
        model.selectedAttentionID = model.state.attention.first {
            $0.providerKind == .github && $0.number == 42 && $0.reason == .changesRequested
        }?.id
    }, kind: window),
    Scene(name: "a11y-popover-larger-text", configure: { model in
        model.textSize = .larger
        model.movePopoverSelection(by: 1)
    }, kind: popover),
    Scene(name: "a11y-settings-general", size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .general
    }, kind: window),
    Scene(name: "a11y-settings-notifications", size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .notifications
    }, kind: window),
    Scene(name: "sheet-approve-reply-blocked", kind: .view { model in
        AnyView(MergeCuePreview.approvalSheet(model: model, preview: samplePreview(model, .postReply)))
    }),
    Scene(name: "sheet-approve-patch", kind: .view { model in
        AnyView(MergeCuePreview.approvalSheet(model: model, preview: samplePreview(model, .applyPatch)))
    }),
    Scene(name: "sheet-connect-gitlab", kind: .view { model in
        AnyView(MergeCuePreview.connectAccountSheet(model: model, kind: .gitlab).background(Color(nsColor: .windowBackgroundColor)))
    }),
]

// MARK: - Rendering

/// Offscreen window that reports itself key, so controls render in their active appearance.
final class SnapshotWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    override var canBecomeKey: Bool { true }
}

func settle(_ seconds: TimeInterval = 0.5) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
}

func writePNG(of view: NSView, to url: URL) -> Bool {
    view.layoutSubtreeIfNeeded()
    let bounds = view.bounds
    guard let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { return false }
    view.cacheDisplay(in: bounds, to: rep)
    guard let data = rep.representation(using: .png, properties: [:]) else { return false }
    do {
        try data.write(to: url)
        return true
    } catch {
        FileHandle.standardError.write(Data("mergecue-snapshots: cannot write \(url.path): \(error)\n".utf8))
        return false
    }
}

/// Hosts a single view (sized to fit unless `size` is given) and writes its PNG.
func renderView(_ view: AnyView, size: NSSize?, appearance: NSAppearance.Name, to url: URL) -> Bool {
    let hosting = NSHostingView(rootView: view.environment(\.controlActiveState, .key).environment(\.glassEffectsEnabled, false))
    let window = SnapshotWindow(contentRect: NSRect(origin: NSPoint(x: -30_000, y: -30_000), size: size ?? NSSize(width: 404, height: 600)),
                                styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: appearance)
    window.isReleasedWhenClosed = false
    window.contentView = hosting
    window.orderFrontRegardless()
    settle(0.25)
    if size == nil {
        hosting.layoutSubtreeIfNeeded()
        window.setContentSize(hosting.fittingSize)
    }
    settle()
    defer { window.orderOut(nil) }
    return writePNG(of: hosting, to: url)
}

/// Renders `view` into a bitmap through a borderless offscreen window.
func bitmap(of view: AnyView, size: NSSize, appearance: NSAppearance.Name) -> NSBitmapImageRep? {
    let hosting = NSHostingView(rootView: view.environment(\.controlActiveState, .key).environment(\.glassEffectsEnabled, false))
    let window = SnapshotWindow(contentRect: NSRect(origin: NSPoint(x: -30_000, y: -30_000), size: size),
                                styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: appearance)
    window.isReleasedWhenClosed = false
    window.contentView = hosting
    window.orderFrontRegardless()
    settle(1.0)
    defer { window.orderOut(nil) }
    hosting.layoutSubtreeIfNeeded()
    guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return nil }
    hosting.cacheDisplay(in: hosting.bounds, to: rep)
    return rep
}

/// The main window. The window content is rendered through a borderless host (a titled window's frame view does not
/// capture root scroll views reliably), then the real title bar controls of an identically configured titled
/// window are composited on top, so the traffic lights sit exactly where the app shows them.
func renderWindow(model: AppModel, size: NSSize, appearance: NSAppearance.Name, to url: URL) -> Bool {
    let titled = SnapshotWindow(contentRect: NSRect(origin: .zero, size: size),
                                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                                backing: .buffered, defer: false)
    MainWindowMetrics.configure(titled, badge: model.mode.badgeText)
    titled.setFrameAutosaveName("")
    titled.appearance = NSAppearance(named: appearance)
    titled.isOpaque = false
    titled.backgroundColor = .clear
    titled.contentView = NSView()
    titled.setContentSize(size)
    titled.setFrameOrigin(NSPoint(x: -30_000, y: -30_000))
    titled.orderFrontRegardless()
    settle(0.3)
    defer { titled.orderOut(nil) }
    guard let frameView = titled.contentView?.superview,
          let chrome = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds),
          let content = bitmap(of: AnyView(MainWindowView(model: model)), size: size, appearance: appearance) else { return false }
    frameView.cacheDisplay(in: frameView.bounds, to: chrome)
    guard let output = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: content.pixelsWide, pixelsHigh: content.pixelsHigh,
                                        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return false }
    output.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: output)
    content.draw(in: NSRect(origin: .zero, size: size))
    // Title bar controls only (the rest of the titled window is empty).
    let buttons = NSRect(x: 0, y: size.height - 32, width: 90, height: 32)
    chrome.draw(in: buttons, from: buttons, operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
    guard let data = output.representation(using: .png, properties: [:]) else { return false }
    do {
        try data.write(to: url)
        return true
    } catch {
        return false
    }
}

/// Draws the status item's icon + count like the menu bar does, in the given appearance.
final class MenuBarStrip: NSView {
    var showsDot = false
    var count: Int?

    override func draw(_ dirtyRect: NSRect) {
        let dark = MenuBarIcon.isDark(effectiveAppearance)
        (dark ? NSColor(white: 0.16, alpha: 1) : NSColor(white: 0.93, alpha: 1)).setFill()
        bounds.fill()
        let image = MenuBarIcon.image(showsDot: showsDot)
        let origin = NSPoint(x: 10, y: (bounds.height - 18) / 2)
        image.draw(in: NSRect(origin: origin, size: MenuBarIcon.pointSize))
        if let count {
            let text = NSAttributedString(string: "\(count)", attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize - 1, weight: .medium),
                .foregroundColor: NSColor.labelColor,
            ])
            text.draw(at: NSPoint(x: origin.x + 21, y: (bounds.height - text.size().height) / 2))
        }
    }
}

/// Both variants (plain / dot) at 1× and 2×, in one strip per appearance.
func renderMenuBar(appearance: NSAppearance.Name, to url: URL) -> Bool {
    let container = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
    container.appearance = NSAppearance(named: appearance)
    let plain = MenuBarStrip(frame: NSRect(x: 0, y: 0, width: 110, height: 24))
    let dot = MenuBarStrip(frame: NSRect(x: 120, y: 0, width: 140, height: 24))
    dot.showsDot = true
    dot.count = 3
    container.addSubview(plain)
    container.addSubview(dot)
    let window = SnapshotWindow(contentRect: NSRect(x: -30_000, y: -30_000, width: 260, height: 24), styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: appearance)
    window.contentView = container
    window.orderFrontRegardless()
    settle(0.2)
    defer { window.orderOut(nil) }
    return writePNG(of: container, to: url)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

do {
    try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
} catch {
    FileHandle.standardError.write(Data("mergecue-snapshots: cannot create \(outputDirectory.path): \(error)\n".utf8))
    exit(1)
}

var written: [String] = []

// MARK: - Engine demo scenes

/// Runs `operation` on the main actor while spinning the run loop (top-level code cannot `await` UI work here).
func runBlocking<T>(_ operation: @escaping @MainActor () async throws -> T) -> Result<T, any Error> {
    var result: Result<T, any Error>?
    Task { @MainActor in
        do { result = .success(try await operation()) } catch { result = .failure(error) }
    }
    while result == nil { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    return result ?? .failure(CancellationError())
}

struct EngineScene {
    var name: String
    var size: NSSize?
    var configure: (AppModel) -> Void = { _ in }
    /// nil = the main window.
    var view: ((AppModel) -> AnyView)?
}

func renderEngineDemo() -> [String] {
    var template = Array("/tmp/mcsnap-XXXXXX".utf8CString)
    guard let created = mkdtemp(&template) else { return [] }
    let root = URL(filePath: String(cString: created), directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: root) }
    let paths = MergeCuePaths(root: root, fallbackSocketParent: root)
    let launched = runBlocking { () async throws -> (EngineBackend, AppState, TaskID?) in
        let backend = try await EngineBackend.launch(
            mode: .demo, paths: paths, appVersion: "0.1.0",
            runtimeOptions: RuntimeOptions(startsIPCServer: false, mappingSearchRoots: [])
        )
        await backend.reloadAgents()
        // A real task from GitHub #42's requested change (Waiting for agent: no claim is faked).
        let state = await backend.loadState()
        var taskID: TaskID?
        if let item = state.attention.first(where: { $0.providerKind == .github && $0.number == 42 && $0.thread != nil }) {
            taskID = try await backend.perform(.createTask(attentionID: item.id, type: .fixReview)).createdTaskID
        }
        return (backend, await backend.loadState(), taskID)
    }
    guard case .success(let (backend, state, taskID)) = launched else {
        if case .failure(let error) = launched {
            FileHandle.standardError.write(Data("mergecue-snapshots: demo runtime failed: \(error)\n".utf8))
        }
        return []
    }
    defer { _ = runBlocking { await backend.shutdown() } }
    var engineScenes: [EngineScene] = [
        EngineScene(name: "engine-demo-inbox", size: windowSize, configure: { model in
            model.screen = .inbox
            model.selectedAttentionID = model.state.attention.first { $0.providerKind == .github && $0.number == 42 }?.id
        }),
        EngineScene(name: "engine-demo-popover", view: { AnyView(PopoverView(model: $0)) }),
        EngineScene(name: "engine-demo-pr-detail", size: windowSize, configure: { model in
            model.screen = .changeRequests
            model.selectedChangeRequestID = model.state.changeRequests.first { $0.summary.providerKind == .gitlab }?.id
        }),
        EngineScene(name: "engine-demo-inbox-bitbucket", size: windowSize, configure: { model in
            model.screen = .inbox
            model.selectedAttentionID = model.state.attention.first { $0.providerKind == .bitbucketCloud }?.id
        }),
        EngineScene(name: "engine-demo-task-handoff", size: windowSize, configure: { model in
            model.screen = .tasks
            model.selectedTaskID = taskID
        }),
        EngineScene(name: "engine-demo-tasks", size: windowSize, configure: { $0.screen = .tasks }),
        EngineScene(name: "engine-demo-settings-accounts", size: windowSize, configure: { $0.screen = .settings; $0.settingsTab = .accounts }),
        EngineScene(name: "engine-demo-settings-repositories", size: windowSize, configure: { $0.screen = .settings; $0.settingsTab = .repositories }),
        EngineScene(name: "engine-demo-settings-agents", size: windowSize, configure: { $0.screen = .settings; $0.settingsTab = .agents }),
        EngineScene(name: "engine-demo-settings-general", size: windowSize, configure: { $0.screen = .settings; $0.settingsTab = .general }),
        EngineScene(name: "engine-demo-settings-data", size: windowSize, configure: { $0.screen = .settings; $0.settingsTab = .data }),
        EngineScene(name: "engine-demo-onboarding-welcome", size: NSSize(width: 900, height: 640),
                    view: { AnyView(MergeCuePreview.onboarding(model: $0, step: 0)) }),
        EngineScene(name: "engine-demo-onboarding-accounts", size: NSSize(width: 900, height: 640),
                    view: { AnyView(MergeCuePreview.onboarding(model: $0, step: 1)) }),
        EngineScene(name: "engine-demo-onboarding-agents", size: NSSize(width: 900, height: 640),
                    view: { AnyView(MergeCuePreview.onboarding(model: $0, step: 2)) }),
        EngineScene(name: "engine-demo-onboarding-accounts-github", size: NSSize(width: 900, height: 640),
                    view: { AnyView(MergeCuePreview.onboarding(model: $0, step: 1, githubForm: true)) }),
        EngineScene(name: "engine-demo-inbox-first-run-coach", size: windowSize, configure: {
            $0.screen = .inbox
            $0.showsFirstRunCoach = true
        }),
        EngineScene(name: "engine-demo-connect-github", view: { model in
            AnyView(MergeCuePreview.connectAccountSheet(model: model, kind: .github).background(Color(nsColor: .windowBackgroundColor)))
        }),
    ]
    // Bitbucket sends no diff hunk: the code under a comment comes from the pull request diff.
    let bitbucketPR: String? = state.changeRequests
        .first(where: { (snapshot: ChangeRequestSnapshot) -> Bool in snapshot.summary.providerKind == .bitbucketCloud && snapshot.key.number == 42 })?
        .id
    let bitbucketConversationItem: String? = state.attention
        .first(where: { (item: AttentionItem) -> Bool in item.providerKind == .bitbucketCloud && item.thread?.kind == .conversation })?
        .id
    let bitbucketDetail = EngineScene(name: "engine-demo-bitbucket-code-context", size: NSSize(width: 1360, height: 2400), configure: { model in
        model.screen = .changeRequests
        model.selectedChangeRequestID = bitbucketPR
    })
    // Top-level comments of one pull request read as one conversation.
    let bitbucketConversation = EngineScene(name: "engine-demo-bitbucket-conversation", size: windowSize, configure: { model in
        model.screen = .inbox
        model.selectedAttentionID = bitbucketConversationItem
    })
    engineScenes += [bitbucketDetail, bitbucketConversation]
    var names: [String] = []
    let now = Date()
    for scene in engineScenes where filter.map({ scene.name.contains($0) }) ?? true {
        for (suffix, appearance) in [("dark", NSAppearance.Name.darkAqua), ("light", NSAppearance.Name.aqua)] {
            let model = AppModel(backend: backend, initialState: state, environment: .fixed(now: now, userFullName: NSFullUserName()))
            for key in BoardKey.allCases { model.setViewMode(.list, for: key) }
            scene.configure(model)
            let url = outputDirectory.appending(path: "\(scene.name)-\(suffix).png")
            let ok = if let make = scene.view {
                renderView(make(model), size: scene.size, appearance: appearance, to: url)
            } else {
                renderWindow(model: model, size: scene.size ?? windowSize, appearance: appearance, to: url)
            }
            if ok { names.append(url.lastPathComponent) }
        }
    }
    return names
}

// Rendered first: the engine runtime starts while no snapshot windows exist yet (leftover offscreen hosting views
// keep the main run loop busy with layout and starve the start-up task).
// `--only engine…` renders only engine scenes; other filters only preview scenes.
if !arguments.contains("--no-engine-demo"), filter.map({ $0.hasPrefix("engine") }) ?? true {
    written += renderEngineDemo()
}

// Scenes made before the board (D74) document the list: they keep it. The board has its own scenes.
let boardScenes = Set(d74Scenes().map(\.name))
for scene in scenes + d48Scenes() + d53Scenes() + d60Scenes() + d74Scenes() + d88Scenes() + skillScenes() + appWave3Scenes() + sendBackScenes() + approvalCopyScenes() + legalScenes() + updateScenes() + fixAllScenes() + findingsScenes() + marketingScenes() where filter.map({ !$0.hasPrefix("engine") && scene.name.contains($0) }) ?? true {
    for (suffix, appearance) in [("dark", NSAppearance.Name.darkAqua), ("light", NSAppearance.Name.aqua)] {
        let model: AppModel
        if let prepare = scene.prepare {
            var state = MergeCuePreview.makeState(variant: scene.variant, now: now)
            prepare(&state)
            model = AppModel(backend: MergeCuePreview.makeBackend(variant: scene.variant, now: now), initialState: state,
                             environment: .fixed(now: now, userFullName: NSFullUserName()))
            for (id, excerpt) in PreviewBackend.logExcerpts(variant: scene.variant, now: now) { model.seedLogExcerpt(excerpt, checkID: id) }
        } else {
            model = MergeCuePreview.makeModel(variant: scene.variant, now: now)
        }
        if !boardScenes.contains(scene.name) {
            for key in BoardKey.allCases { model.setViewMode(.list, for: key) }
        }
        scene.configure(model)
        let url = outputDirectory.appending(path: "\(scene.name)-\(suffix).png")
        let ok = switch scene.kind {
        case .view(let make): renderView(make(model), size: scene.size, appearance: appearance, to: url)
        case .window: renderWindow(model: model, size: scene.size ?? windowSize, appearance: appearance, to: url)
        case .menuBar: renderMenuBar(appearance: appearance, to: url)
        }
        if ok {
            written.append(url.lastPathComponent)
        }
    }
}
print("mergecue-snapshots: wrote \(written.count) PNGs to \(outputDirectory.path(percentEncoded: false))")
for name in written { print("  \(name)") }
