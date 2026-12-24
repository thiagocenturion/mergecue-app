import AppKit
import MergeCueCore
import MergeCueUI
import SwiftUI

/// B5, N2 and "Fix all feedback" (D99) scenes.
func fixAllScenes() -> [Scene] {
    let ownWithFeedback: (AppModel) -> ChangeRequestSnapshot? = { model in
        model.state.changeRequests.first { model.fixAllFeedbackOffer($0.key) != nil }
    }
    return [
        Scene(name: "window-fixall-pr-board", size: windowSize, configure: { model in
            model.screen = .changeRequests
            model.selectedChangeRequestID = ownWithFeedback(model)?.id
        }, kind: window),
        Scene(name: "window-fixall-inbox", size: windowSize, configure: { model in
            model.screen = .inbox
            if let snapshot = ownWithFeedback(model) {
                model.selectedAttentionID = model.state.attention.first { $0.changeRequest == snapshot.key }?.id
            }
        }, kind: window),
        Scene(name: "window-fixall-review", size: windowSize, configure: { model in
            model.screen = .tasks
            model.selectedTaskID = model.state.tasks.first { $0.task.coversAllFeedback }?.id
        }, kind: window, prepare: { MergeCuePreview.addFixAllResult(&$0, now: now) }),
        Scene(name: "sheet-fixall-replies", size: NSSize(width: 720, height: 820), kind: .view { model in
            AnyView(MergeCuePreview.replyBatchSheet(model: model))
        }, prepare: { MergeCuePreview.addFixAllResult(&$0, now: now) }),
        Scene(name: "sheet-fixall-choose", kind: .view { model in
            AnyView(MergeCuePreview.feedbackSelectionSheet(model: model))
        }, prepare: { MergeCuePreview.addReviewThreads(&$0, now: now) }),
        Scene(name: "sheet-fixall-paste", kind: .view { model in
            AnyView(MergeCuePreview.pasteRepliesSheet(model: model))
        }, prepare: { MergeCuePreview.addFixAllResult(&$0, now: now) }),
        Scene(name: "sheet-triage-shortcuts", kind: .view { _ in
            AnyView(MergeCuePreview.triageCheatSheet())
        }),
    ]
}
