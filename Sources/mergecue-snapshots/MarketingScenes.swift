import AppKit
import MergeCueCore
import MergeCueUI
import SwiftUI

/// Website clips and screenshots (variant `marketing`): one short sequence of frames per use case we sell.
///   1 Review comment → Fix with AI   2 Red CI → task → Ready   3 Approve a reply
///   4 One inbox, three providers     5 Fix all feedback
/// Render with `--only marketing`. Preview data, labeled as such like every preview scene.
func marketingScenes() -> [Scene] {
    let item: @MainActor (AppModel, ProviderKind, Int, AttentionReason) -> String? = { model, kind, number, reason in
        model.state.attention.first { $0.providerKind == kind && $0.number == number && $0.reason == reason }?.id
    }
    let task: @MainActor (AppModel, String) -> TaskID? = { model, raw in
        model.state.tasks.first { $0.id.rawValue == raw }?.id
    }
    /// Approvals already seen and one detail at a time: the clips show the story, not first-run prompts.
    let tidy: @MainActor (AppModel) -> Void = { model in
        model.detailTabsEnabled = false
        for highlight in model.approvalHighlights { model.markApprovalsSeen(highlight.changeRequest) }
    }
    let inbox: @MainActor (AppModel, String?) -> Void = { model, id in
        tidy(model)
        model.screen = .inbox
        model.selectedAttentionID = id
    }
    let showTask: @MainActor (AppModel, String, ReviewTab) -> Void = { model, raw, tab in
        tidy(model)
        model.screen = .tasks
        model.selectedTaskID = task(model, raw)
        model.reviewTab = tab
    }
    let mkt = MarketingTaskRaw.self
    return [
        // 1. Review comment → Fix with AI (GitHub harborline/checkout-api #1287, Claude Code).
        Scene(name: "marketing-1a-popover-comment", variant: .marketing, configure: { tidy($0) }, kind: popover),
        Scene(name: "marketing-1b-inbox-comment", variant: .marketing, size: windowSize,
              configure: { inbox($0, item($0, .github, 1287, .changesRequested)) }, kind: window),
        Scene(name: "marketing-1c-handoff", variant: .marketing, size: windowSize,
              configure: { showTask($0, mkt.promo, .changes) }, kind: window,
              prepare: { MergeCuePreview.marketingFixReview(.handoff, &$0, now: now) }),
        Scene(name: "marketing-1d-working", variant: .marketing, size: windowSize,
              configure: { showTask($0, mkt.promo, .changes) }, kind: window,
              prepare: { MergeCuePreview.marketingFixReview(.working, &$0, now: now) }),
        Scene(name: "marketing-1e-ready", variant: .marketing, size: windowSize,
              configure: { showTask($0, mkt.promo, .changes) }, kind: window,
              prepare: { MergeCuePreview.marketingFixReview(.ready, &$0, now: now) }),
        Scene(name: "marketing-1f-popover-ready", variant: .marketing, configure: { model in
            tidy(model)
            model.collapsedPopoverSections = [.needsYou]
        }, kind: popover, prepare: { MergeCuePreview.marketingFixReview(.ready, &$0, now: now) }),

        // 2. Red CI → task → Ready (GitLab harborline/ledger !214, Codex).
        Scene(name: "marketing-2a-inbox-ci", variant: .marketing, size: windowSize,
              configure: { inbox($0, item($0, .gitlab, 214, .ciFailed)) }, kind: window),
        Scene(name: "marketing-2b-handoff", variant: .marketing, size: windowSize,
              configure: { model in
                  model.selectedAgentKind = .codex
                  showTask(model, mkt.settlement, .changes)
              }, kind: window,
              prepare: { MergeCuePreview.marketingFixCI(.handoff, &$0, now: now) }),
        Scene(name: "marketing-2c-working", variant: .marketing, size: windowSize,
              configure: { showTask($0, mkt.settlement, .changes) }, kind: window,
              prepare: { MergeCuePreview.marketingFixCI(.working, &$0, now: now) }),
        Scene(name: "marketing-2d-ready", variant: .marketing, size: windowSize,
              configure: { showTask($0, mkt.settlement, .changes) }, kind: window,
              prepare: { MergeCuePreview.marketingFixCI(.ready, &$0, now: now) }),

        // 3. Approve a reply (Bitbucket harborline/mobile-app #356).
        Scene(name: "marketing-3a-popover-ready", variant: .marketing, configure: { model in
            tidy(model)
            model.collapsedPopoverSections = [.needsYou, .inProgress]
        }, kind: popover),
        Scene(name: "marketing-3b-result", variant: .marketing, size: windowSize,
              configure: { showTask($0, mkt.savedCard, .changes) }, kind: window),
        Scene(name: "marketing-3c-approve-reply", variant: .marketing, kind: .view { model in
            AnyView(MergeCuePreview.approvalSheet(model: model, preview: MergeCuePreview.marketingReplyPreview(model: model))
                .background(Color(nsColor: .windowBackgroundColor)))
        }),
        Scene(name: "marketing-3d-posted", variant: .marketing, size: windowSize, configure: { model in
            showTask(model, mkt.savedCard, .reply)
            model.showBanner(.success, "Reply posted to @aiko.t on harborline/mobile-app #356.")
        }, kind: window, prepare: { MergeCuePreview.marketingAnswerQuestion(.done, &$0, now: now) }),
        Scene(name: "marketing-3e-popover-posted", variant: .marketing, configure: { model in
            tidy(model)
            model.collapsedPopoverSections = [.needsYou, .inProgress]
            model.showBanner(.success, "Reply posted to @aiko.t on #356.")
        }, kind: popover, prepare: { MergeCuePreview.marketingAnswerQuestion(.done, &$0, now: now) }),

        // 4. One inbox, three providers.
        Scene(name: "marketing-4a-popover", variant: .marketing, configure: { tidy($0) }, kind: popover),
        Scene(name: "marketing-4b-inbox", variant: .marketing, size: windowSize,
              configure: { inbox($0, item($0, .gitlab, 209, .reviewComment)) }, kind: window),
        Scene(name: "marketing-4c-pull-requests", variant: .marketing, size: windowSize, configure: { model in
            tidy(model)
            model.screen = .changeRequests
            model.setViewMode(.grid, for: .pullRequests)
        }, kind: window),

        // 5. Fix all feedback (GitHub harborline/web-dashboard #912: 4 threads + a failing e2e check).
        Scene(name: "marketing-5a-inbox-fixall", variant: .marketing, size: windowSize,
              configure: { inbox($0, item($0, .github, 912, .ciFailed)) }, kind: window),
        Scene(name: "marketing-5b-working", variant: .marketing, size: windowSize,
              configure: { showTask($0, mkt.payouts, .changes) }, kind: window,
              prepare: { MergeCuePreview.marketingFixAll(.working, &$0, now: now) }),
        Scene(name: "marketing-5c-ready", variant: .marketing, size: windowSize,
              configure: { showTask($0, mkt.payouts, .changes) }, kind: window,
              prepare: { MergeCuePreview.marketingFixAll(.ready, &$0, now: now) }),
        Scene(name: "marketing-5d-replies", variant: .marketing, size: NSSize(width: 720, height: 820), kind: .view { model in
            AnyView(MergeCuePreview.replyBatchSheet(model: model))
        }, prepare: { MergeCuePreview.marketingFixAll(.ready, &$0, now: now) }),
    ]
}

/// Task ids of the marketing stories (see `MarketingTaskIDs` in MergeCueUI).
enum MarketingTaskRaw {
    static let promo = "mc_pr0m07"
    static let settlement = "mc_c1jpy4"
    static let savedCard = "mc_rep1y5"
    static let payouts = "mc_f1xa11"
}
