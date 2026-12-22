import AppKit
import Darwin
import MergeCueCore
import MergeCueRuntime
import MergeCueUI
import SwiftUI

// Scene helpers and the D48, D53, D60, D74 and D88 scene sets (moved out of main.swift).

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
    // The first detail ever opened asks about tabs: buttons under the text in a narrow panel, beside it in a wide one.
    for (name, width) in [("window-tabs-prompt-narrow", 2_000.0), ("window-tabs-prompt-wide", 100.0)] {
        list.append(Scene(name: name, size: windowSize, configure: { model in
            model.screen = .changeRequests
            model.detailTabsEnabled = nil
            model.setSplitWidth("pullRequests", width)
            model.selectedChangeRequestID = model.state.changeRequests.first?.key.id
        }, kind: window))
    }
    // The owner's case: the Inbox item menu, Fix all and the close button in the narrowest detail, with the prompt.
    list.append(Scene(name: "window-tabs-prompt-inbox", size: windowSize, configure: { model in
        model.screen = .inbox
        model.detailTabsEnabled = nil
        model.setSplitWidth("inbox", 2_000)
        model.selectedAttentionID = model.state.attention.first { $0.providerKind == .github && $0.number == 42 && $0.reason == .changesRequested }?.id
    }, kind: window))
    // D135: a result beside its pull request or its full activity, and the chevron back from a jump between screens.
    for (name, kind) in [("window-task-split-pr", TaskSidePanel.Kind.changeRequest), ("window-task-split-activity", .activity)] {
        list.append(Scene(name: name, size: windowSize, configure: { model in
            guard let record = model.state.tasks.first(where: { $0.state == .readyForReview && $0.task.type != .review }) else { return }
            model.showTask(record.id)
            model.showTaskPanel(kind, for: record)
        }, kind: window))
    }
    list.append(Scene(name: "window-back-settings", size: windowSize, configure: { model in
        model.screen = .inbox
        model.showSettings(.agents)
    }, kind: window))
    list.append(Scene(name: "window-back-pr", size: windowSize, configure: { model in
        model.screen = .inbox
        model.detailTabsEnabled = false
        if let key = model.state.changeRequests.first?.key { model.showChangeRequest(key) }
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
            model.selectedAgentKind = .codex
        }, kind: window),
        Scene(name: "window-task-merged-prompt", size: NSSize(width: windowSize.width, height: 1500), configure: { model in
            showCITask(model)
            model.selectedAgentKind = .codex
        }, kind: window, prepare: attachReviewToCITask),
        Scene(name: "window-review-handoff", size: windowSize, configure: { model in
            model.selectedAgentKind = .codex
            if let key = reviewRequested(model) { model.startReview(key) }
        }, kind: window),
        Scene(name: "window-review-handoff-mcp", size: windowSize, configure: { model in
            model.selectedAgentKind = .claudeCode
            if let key = reviewRequested(model) { model.startReview(key, focus: .logic) }
        }, kind: window),
        // D72: the panel beside the list and detail in a wide window, and a self-review of your own pull request.
        Scene(name: "window-review-panel-wide", size: NSSize(width: 1_560, height: windowSize.height), configure: { model in
            model.selectedAgentKind = .codex
            if let key = reviewRequested(model) { model.startReview(key) }
        }, kind: window),
        Scene(name: "window-review-panel-own", size: windowSize, configure: { model in
            model.selectedAgentKind = .codex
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
            model.selectedAgentKind = .claudeCode
        }, kind: window),
        Scene(name: "window-task-handoff-prompt-custom", size: windowSize, configure: { model in
            custom(model)
            showTask(.waitingForAgent)(model)
            model.selectedAgentKind = .codex
        }, kind: window),
    ]
}
