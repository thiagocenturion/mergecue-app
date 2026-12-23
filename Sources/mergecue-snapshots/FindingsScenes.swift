import AppKit
import MergeCueCore
import MergeCueUI
import SwiftUI

/// Review with AI findings (D101) and the owner's pasted answer (D102).
func findingsScenes() -> [Scene] {
    let openReview: (AppModel) -> Void = { model in
        guard let key = MergeCuePreview.reviewedChangeRequest(model.state) else { return }
        model.screen = .reviews
        model.selectedChangeRequestID = key.id
        model.reviewHandoff = ReviewHandoffRequest(changeRequestID: key.id, focus: .full)
    }
    return [
        Scene(name: "window-review-findings", size: NSSize(width: 1_560, height: 1_100), configure: openReview,
              kind: window, prepare: { MergeCuePreview.addReviewTask(&$0, now: now) }),
        Scene(name: "window-review-clean", size: NSSize(width: 1_560, height: 900), configure: openReview,
              kind: window, prepare: { MergeCuePreview.addReviewTask(&$0, now: now, clean: true) }),
        Scene(name: "window-task-review-clean", size: NSSize(width: 1_400, height: 800), configure: { model in
            model.screen = .tasks
            model.selectedTaskID = model.state.tasks.first { $0.task.type == .review }?.id
        }, kind: window, prepare: { state in
            MergeCuePreview.addReviewTask(&state, now: now, clean: true)
            for index in state.accounts.indices { state.accounts[index].account.writesEnabled = true }
        }),
        Scene(name: "window-review-task-handoff", size: windowSize, configure: { model in
            model.selectedAgentKind = .codex
            openReview(model)
        }, kind: window, prepare: { MergeCuePreview.addReviewTask(&$0, now: now, ready: false) }),
        Scene(name: "window-pr-draft-comments", size: NSSize(width: 1_560, height: 1_300), configure: { model in
            guard let key = MergeCuePreview.reviewedChangeRequest(model.state) else { return }
            model.screen = .reviews
            model.selectedChangeRequestID = key.id
        }, kind: window, prepare: { MergeCuePreview.addReviewTask(&$0, now: now) }),
        Scene(name: "window-task-review-findings", size: NSSize(width: 1_400, height: 1_200), configure: { model in
            model.screen = .tasks
            model.selectedTaskID = model.state.tasks.first { $0.task.type == .review }?.id
        }, kind: window, prepare: { MergeCuePreview.addReviewTask(&$0, now: now) }),
        Scene(name: "window-task-paste-answer", size: windowSize, configure: { model in
            model.selectedAgentKind = .codex
            model.screen = .tasks
            model.selectedTaskID = model.state.tasks.first { $0.state == .waitingForAgent }?.id
        }, kind: window),
        Scene(name: "sheet-paste-findings", size: NSSize(width: 620, height: 560), kind: .view { model in
            AnyView(MergeCuePreview.pasteFindingsSheet(model: model))
        }, prepare: { MergeCuePreview.addReviewTask(&$0, now: now, ready: false) }),
        Scene(name: "sheet-paste-answer", size: NSSize(width: 620, height: 640), kind: .view { model in
            AnyView(MergeCuePreview.pasteAnswerSheet(model: model))
        }),
    ]
}
