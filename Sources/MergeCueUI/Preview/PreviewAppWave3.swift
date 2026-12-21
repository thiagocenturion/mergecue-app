import MergeCueCore
import SwiftUI

/// Snapshot entry points for app wave 3 views (preview data only).
extension MergeCuePreview {
    /// "Send back to the agent" for the preview's ready-for-review task, with `note` typed in.
    @MainActor
    public static func sendBackSheet(model: AppModel, note: String) -> some View {
        Group {
            if let record = model.state.tasks.first(where: { $0.task.state == .readyForReview }) {
                SendBackSheet(model: model, record: record, note: note) {}
            }
        }
    }

    /// Marks the preview's ready-for-review task as sent back with `note` (synchronously, for snapshots) and returns
    /// its id.
    @MainActor
    public static func sendBack(_ state: inout AppState, note: String) -> TaskID? {
        guard let index = state.tasks.firstIndex(where: { $0.task.state == .readyForReview }) else { return nil }
        state.tasks[index].task.ownerFeedback = OwnerFeedback.make(note: note, createdAt: state.tasks[index].task.updatedAt,
                                                                   previousSummary: state.tasks[index].task.resultSummary)
        state.tasks[index].task.state = .waitingForAgent
        state.tasks[index].task.lease = nil
        return state.tasks[index].id
    }
}
