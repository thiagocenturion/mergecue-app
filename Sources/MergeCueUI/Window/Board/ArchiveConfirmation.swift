import MergeCueCore
import SwiftUI

/// Asks before archiving an open pull request (D89): it leaves the board and MergeCue stops checking it until the
/// owner unarchives it. Merged and closed ones archive at once (D83). "Don't ask again" turns the question off;
/// Settings › General turns it back on (D91).
struct ArchiveConfirmation: ViewModifier {
    let model: AppModel

    func body(content: Content) -> some View {
        let ids = model.pendingArchive ?? []
        content.confirmationDialog(
            title(ids),
            isPresented: Binding(get: { model.pendingArchive != nil }, set: { if !$0 { model.pendingArchive = nil } }),
            titleVisibility: .visible
        ) {
            Button("Archive") {
                model.pendingArchive = nil
                withAnimation(Motion.smooth) { model.archivePullRequests(ids) }
            }
            .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) { model.pendingArchive = nil }
        } message: {
            Text(message(ids))
        }
        .dialogSuppressionToggle(isSuppressed: Binding(
            get: { !model.finishedPullRequests.asksBeforeArchivingOpen },
            set: { model.finishedPullRequests.asksBeforeArchivingOpen = !$0 }
        ))
    }

    private func snapshots(_ ids: [String]) -> [ChangeRequestSnapshot] {
        ids.compactMap { model.snapshot(id: $0) }
    }

    private func title(_ ids: [String]) -> String {
        let open = snapshots(ids).filter { $0.summary.state == .open }
        if ids.count == 1, let only = open.first { return "Archive “\(only.summary.title)”?" }
        return open.count == 1 ? "Archive 1 open pull request?" : "Archive \(open.count) open pull requests?"
    }

    private func message(_ ids: [String]) -> String {
        let providers = Set(snapshots(ids).map(\.summary.providerKind.displayName)).sorted()
        let provider = providers.count == 1 ? providers[0] : "the provider"
        return "It is still open. It moves to Archived, and MergeCue stops checking it for new commits, comments "
            + "and checks until you unarchive it. Nothing changes on \(provider)."
    }
}
