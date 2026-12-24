import Foundation
import MergeCueCore
import SwiftUI

/// Frames of the website clips (variant `marketing`): each function moves one story to a stage, on top of
/// `makeState(variant: .marketing, now:)`. Preview data only; nothing here is ever live.
extension MergeCuePreview {
    /// Use case 1, harborline/checkout-api #1287: Tomás's blocking comment handed to Claude Code.
    public nonisolated static func marketingFixReview(_ stage: MarketingStage, _ state: inout AppState, now: Date) {
        placeMarketingTask(&state, now: now) { $0.marketingPromoTask($1, $2, stage: stage) }
    }

    /// Use case 2, harborline/ledger !214: the red `test:unit` job handed to Codex.
    public nonisolated static func marketingFixCI(_ stage: MarketingStage, _ state: inout AppState, now: Date) {
        placeMarketingTask(&state, now: now) { $0.marketingSettlementTask($1, $2, stage: stage) }
    }

    /// Use case 3, harborline/mobile-app #356: Aiko's question answered (`.ready` is the variant's own state; `.done`
    /// shows the patch applied and the reply posted).
    public nonisolated static func marketingAnswerQuestion(_ stage: MarketingStage, _ state: inout AppState, now: Date) {
        placeMarketingTask(&state, now: now) { $0.marketingSavedCardTask($1, $2, stage: stage) }
    }

    /// Use case 5, harborline/web-dashboard #912: one Fix all task for four threads and the failing e2e check.
    public nonisolated static func marketingFixAll(_ stage: MarketingStage, _ state: inout AppState, now: Date) {
        placeMarketingTask(&state, now: now) { $0.marketingPayoutsTask($1, $2, stage: stage) }
    }

    /// Replaces (or adds) one story's task and links its inbox items; a finished task resolves them.
    nonisolated static func placeMarketingTask(
        _ state: inout AppState, now: Date,
        _ make: (PreviewWorld, MarketingCatalog, MarketingAttentionIDs) -> TaskRecord
    ) {
        let world = PreviewWorld(now: now)
        let catalog = world.makeMarketingCatalog()
        let ids = world.makeMarketingAttention(catalog).1
        let record = make(world, catalog, ids)
        state.tasks.removeAll { $0.id == record.id }
        state.tasks.append(record)
        world.linkTasks(&state)
        guard record.task.isTerminal else { return }
        let covered = Set([record.task.origin.attentionItemID].compactMap(\.self) + record.task.attachments.map(\.attentionItemID))
        for index in state.attention.indices where covered.contains(state.attention[index].id) {
            state.attention[index].linkedTaskID = record.id
            state.attention[index].isUnread = false
            state.attention[index].disposition = .resolved
        }
    }

    /// The approval preview of use case 3's reply, as the preview backend would build it (snapshots render without
    /// awaiting the backend).
    public static func marketingReplyPreview(model: AppModel) -> ActionPreview {
        let record = model.state.tasks.first { $0.id.rawValue == MarketingTaskIDs.savedCard }
        let task = record?.task
        let account = model.state.accounts.first { $0.id == task?.origin.account }
        let anchor = task?.trigger.anchor
        let ref = task.map { "\($0.origin.changeRequestRef.repoFullPath) \($0.origin.providerKind.formattedNumber($0.origin.changeRequest.number))" } ?? ""
        let accountName = account.map { "\($0.kind.displayName) · \($0.account.displayLabel)" } ?? "Bitbucket"
        return ActionPreview(
            id: "pv_marketing_reply", taskID: task?.id ?? TaskID.generate(), action: .postReply,
            title: "Post reply on \(ref)",
            target: "\(accountName) · thread · \(anchor?.path ?? "")\(anchor?.line.map { ":\($0)" } ?? "")",
            body: task?.proposedReply ?? "", headSHA: task?.trigger.headSHA, fingerprint: "b19d04e7a6c2f3851e0a7d4c9b2f6e83",
            warnings: ["MergeCue re-checks the thread and head right before posting.",
                       "Preview data: approving records your decision, but nothing is written or posted."],
            canApprove: true, createdAt: model.now, isSimulated: true, thread: task?.origin.thread
        )
    }
}
