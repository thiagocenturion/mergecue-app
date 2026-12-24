import Foundation
import MergeCueCore

/// What the owner is typing over an agent's proposed reply (D136). It is saved to the task shortly after each
/// change, and always before a preview: the preview shows, and posting sends, exactly this text.
struct ReplyDraft: Equatable {
    var task: TaskID
    var thread: ThreadKey?
    var text: String
}

extension AppModel {
    private static func replyKey(_ task: TaskID, _ thread: ThreadKey?) -> String { "\(task.rawValue)|\(thread?.id ?? "")" }

    /// The reply as the owner sees it: what they typed, else what the task holds.
    func replyText(_ record: TaskRecord, thread: ThreadKey?) -> String {
        replyDrafts[Self.replyKey(record.id, thread)]?.text ?? storedReply(record, thread: thread) ?? ""
    }

    private func storedReply(_ record: TaskRecord, thread: ThreadKey?) -> String? {
        (thread ?? record.task.origin.thread).flatMap { record.task.proposedReply(for: $0) } ?? record.task.proposedReply
    }

    /// The agent's own words, when the reply now says something else.
    func agentReply(_ record: TaskRecord, thread: ThreadKey?) -> String? {
        let id = (thread ?? record.task.origin.thread)?.shortID ?? ""
        let original = record.artifacts.last { $0.kind == .proposedReply && ($0.metadata["thread_id"] ?? id) == id }?.content
        guard let original, original.trimmingCharacters(in: .whitespacesAndNewlines)
            != replyText(record, thread: thread).trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        return original
    }

    /// Only a result that waits for the owner, and only until the reply is posted.
    func canEditReply(_ record: TaskRecord, thread: ThreadKey?) -> Bool {
        guard record.state == .readyForReview, let thread = thread ?? record.task.origin.thread else { return false }
        return !record.settledTargets("performed_target").contains("\(RemoteActionKind.postReply.rawValue):\(thread.id)")
    }

    func editReply(_ record: TaskRecord, thread: ThreadKey?, text: String) {
        let key = Self.replyKey(record.id, thread)
        replyDrafts[key] = ReplyDraft(task: record.id, thread: thread, text: text)
        replySaves[key]?.cancel()
        replySaves[key] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            await self?.saveReply(key)
        }
    }

    /// The field lost the focus or went away: save, then show the task's own text again.
    func finishReply(_ task: TaskID, thread: ThreadKey?) async {
        let key = Self.replyKey(task, thread)
        guard replyDrafts[key] != nil else { return }
        replySaves[key]?.cancel()
        let text = replyDrafts[key]?.text
        // A failed save keeps the words (the banner says why).
        if await saveReply(key), replyDrafts[key]?.text == text { replyDrafts[key] = nil }
    }

    /// Before a preview is built: everything typed on this task is on the task. False: something could not be saved.
    func saveReplies(of task: TaskID) async -> Bool {
        // An emptied reply never goes out with its old words.
        if replyDrafts.values.contains(where: { $0.task == task && $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            showBanner(.attention, "The reply is empty. Write one before posting.")
            return false
        }
        var saved = true
        for key in replyDrafts.filter({ $0.value.task == task }).keys.sorted() {
            replySaves[key]?.cancel()
            if await !saveReply(key) { saved = false }
        }
        return saved
    }

    /// Drops what was typed (the result was discarded or sent back).
    func forgetReplies(of task: TaskID) {
        for key in replyDrafts.filter({ $0.value.task == task }).keys {
            replySaves[key]?.cancel()
            replySaves[key] = nil
            replyDrafts[key] = nil
        }
    }

    /// Whether the owner cleared the reply: there is nothing to post.
    func replyIsBlank(_ record: TaskRecord, thread: ThreadKey? = nil) -> Bool {
        replyText(record, thread: thread).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @discardableResult
    private func saveReply(_ key: String) async -> Bool {
        guard let draft = replyDrafts[key] else { return true }
        // An emptied field is not saved; leaving it brings the reply back.
        guard !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let record = task(draft.task), record.state == .readyForReview,
              storedReply(record, thread: draft.thread) != draft.text else { return true }
        guard await send(.editReply(draft.task, thread: draft.thread, body: draft.text)) != nil else { return false }
        // The open sheet reviews the owner's own edit; a reply that changes any other way still stops its posting.
        if replyBatch?.taskID == draft.task, let thread = draft.thread, let edited = task(draft.task)?.task.proposedReply(for: thread),
           let index = replyBatch?.entries.firstIndex(where: { $0.thread == thread }) {
            replyBatch?.entries[index].reply = edited
        }
        return true
    }
}
