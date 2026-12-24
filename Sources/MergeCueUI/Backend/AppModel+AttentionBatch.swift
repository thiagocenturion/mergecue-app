import Foundation
import MergeCueCore
import SwiftUI

/// A change to one attention item that the UI shows before the backend confirms it (D62).
public nonisolated enum AttentionEdit: Sendable, Hashable {
    case read(Bool)
    case acknowledge
    case snooze(until: Date)
    case dismiss

    /// The edit a command makes, nil for commands that are not simple attention edits.
    init?(_ command: AppCommand) {
        switch command {
        case .markRead(_, let read): self = .read(read)
        case .acknowledge: self = .acknowledge
        case .snooze(_, let until): self = .snooze(until: until)
        case .dismissAttention: self = .dismiss
        default: return nil
        }
    }

    static func attentionID(of command: AppCommand) -> String? {
        switch command {
        case .markRead(let id, _), .acknowledge(let id), .snooze(let id, _), .dismissAttention(let id): id
        default: nil
        }
    }

    /// Applies the edit the way the backends do.
    func apply(to item: inout AttentionItem) {
        switch self {
        case .read(let read):
            item.isUnread = !read
        case .acknowledge:
            item.disposition = .acknowledged
            item.isUnread = false
        case .snooze(let until):
            item.disposition = .snoozed(until: until)
            item.isUnread = false
        case .dismiss:
            item.disposition = .dismissed
            item.isUnread = false
        }
    }
}

/// An edit waiting for the backend, tagged with the batch that made it.
struct PendingAttentionEdit: Sendable, Hashable {
    var batch: UUID
    var edit: AttentionEdit
}

extension AppModel {
    /// Marks read, acknowledges, snoozes or dismisses several items as one step (D62): the list changes at once (one
    /// animation, so a card leaves in one go instead of item by item), then the commands run and the state is
    /// reloaded once. Until then every reload (sync, the engine's change events after each command) keeps the
    /// edits, so nothing flickers back. A failure shows one banner and the reload restores the real state.
    public func sendAttentionBatch(_ commands: [AppCommand]) async {
        let edits: [(String, AttentionEdit)] = commands.compactMap { command in
            guard let id = AttentionEdit.attentionID(of: command), let edit = AttentionEdit(command) else { return nil }
            return (id, edit)
        }
        guard !edits.isEmpty else { return }
        let batch = UUID()
        for (id, edit) in edits { pendingAttentionEdits[id] = PendingAttentionEdit(batch: batch, edit: edit) }
        applyAnimated(state)

        var failure: String?
        for command in commands {
            do {
                _ = try await backend.perform(command)
            } catch {
                failure = failure ?? ((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
            }
        }
        for (id, _) in edits where pendingAttentionEdits[id]?.batch == batch { pendingAttentionEdits[id] = nil }
        if let failure {
            lastCommandError = failure
            showBanner(.critical, failure)
        }
        await reload()
    }

    /// `newState` with the edits still waiting for the backend applied.
    func withPendingAttentionEdits(_ newState: AppState) -> AppState {
        guard !pendingAttentionEdits.isEmpty else { return newState }
        var edited = newState
        for index in edited.attention.indices {
            pendingAttentionEdits[edited.attention[index].id]?.edit.apply(to: &edited.attention[index])
        }
        return edited
    }
}
