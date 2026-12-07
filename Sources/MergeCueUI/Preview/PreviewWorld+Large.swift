import Foundation
import MergeCueCore

/// The `large` preview variant (D63): the standard preview plus many synthetic pull/merge requests with many review
/// threads each, to measure and check the long lists (Inbox, Pull requests, Reviews, Tasks) and their scrolling.
/// Like the rest of the preview this is **preview data**: deterministic, labeled as such, never live.
nonisolated extension PreviewWorld {
    /// Extra change requests appended by the `large` variant.
    static let largeChangeRequestCount = 90
    /// Review threads per extra change request (each thread gets an attention item).
    static let largeThreadsPerChangeRequest = 8

    /// Synthetic change requests, their attention items and a task for every fifth one.
    func makeLargeAdditions() -> (snapshots: [ChangeRequestSnapshot], attention: [AttentionItem], tasks: [TaskRecord]) {
        var snapshots: [ChangeRequestSnapshot] = []
        var attention: [AttentionItem] = []
        var tasks: [TaskRecord] = []
        let reviewers = ["rkoval", "jpark", "priya.n", "oscar.b", "lucia.m", "dchen", "nina.w", "tkim"]
        let reasons: [AttentionReason] = [.reviewComment, .reviewerQuestion, .codeSuggestion, .changesRequested, .reply]

        for index in 0..<Self.largeChangeRequestCount {
            let account = [gh, gl, bb][index % 3]
            let kind = account.kind
            let repo = repository(account, id: "stress-\(kind.rawValue)-\(index % 7)", path: "stress-org/service-\(index % 7)")
            let mona = mona(kind)
            let other = person(reviewers[index % reviewers.count], "Reviewer \(index % reviewers.count)", kind)
            let involvement: Set<Involvement> = switch index % 3 {
            case 0: [.authored]
            case 1: [.reviewRequested]
            default: [.participated]
            }
            let authored = involvement.contains(.authored)
            let updated = ago(minutes: Double(index * 37 % 4_000) + 3)
            let summary = summary(
                repo, remoteID: "stress-\(index)", number: 1_000 + index,
                title: "Preview stress change \(index): refactor the \(["billing", "ledger", "search", "auth", "export"][index % 5]) pipeline",
                author: authored ? mona : other, involvement: involvement, source: "feature/stress-\(index)",
                head: String(format: "%040x", 0xA11CE + index), created: ago(days: Double(index % 9) + 1), updated: updated
            )

            var threads: [ReviewThread] = []
            for threadIndex in 0..<Self.largeThreadsPerChangeRequest {
                let author = person(reviewers[(index + threadIndex) % reviewers.count], "Reviewer \((index + threadIndex) % reviewers.count)", kind)
                let at = updated.addingTimeInterval(-Double(threadIndex) * 900)
                let base = "\(index)\(threadIndex)"
                // Every fourth thread shares its line with the previous one (one conversation, two threads).
                let line = 20 + (threadIndex - (threadIndex % 4 == 3 ? 1 : 0)) * 11
                let anchor = DiffAnchor(path: "Sources/Stress/File\(threadIndex % 4).swift", line: line, side: .new,
                                        commitSHA: summary.headSHA, diffHunk: "@@ -\(line),3 +\(line),4 @@\n context\n-old line\n+new line\n+another line")
                threads.append(thread(summary, id: "stress-thread-\(base)", anchor: anchor, resolved: threadIndex % 5 == 4, comments: [
                    comment("9\(base)1", author, "Preview data: please revisit this branch of the \(threadIndex) case.", at: at.addingTimeInterval(-600)),
                    comment("9\(base)2", mona, "Preview data: updated, thanks.", at: at.addingTimeInterval(-300), replyTo: "9\(base)1"),
                    comment("9\(base)3", author, "Preview data: one more nit on naming.", at: at, replyTo: "9\(base)1"),
                ]))
            }
            threads.append(thread(summary, id: "stress-conv-\(index)", kind: .conversation, resolved: nil, resolvable: false, comments: [
                comment("8\(index)1", other, "Preview data: overall looks good.", at: updated.addingTimeInterval(-3_000)),
            ]))
            let failing = index % 4 == 0
            let checks = [check(summary, .githubCheckRun, id: "stress-check-\(index)", name: "ci / unit-tests",
                                status: failing ? .failure : .success, required: true, detailsPath: "actions/runs/\(index)")]
            let snapshot = ChangeRequestSnapshot(
                summary: summary, description: "Preview data: a synthetic change request for list performance checks.",
                reviewers: involvement.contains(.reviewRequested) ? [Reviewer(person: mona, state: .pending)] : [],
                threads: threads, checks: checks, fetchedAt: updated
            )
            snapshots.append(snapshot)

            func add(dedupe: String, reason: AttentionReason, summary text: String, thread: ThreadKey? = nil, check: CheckKey? = nil,
                     at: Date, unread: Bool, disposition: AttentionDisposition = .open) -> AttentionItem {
                let item = AttentionItem(
                    dedupeKey: dedupe, changeRequest: snapshot.key, repoFullPath: repo.fullPath, title: summary.title,
                    reason: reason, summary: text, thread: thread, check: check,
                    eventIDs: ["evt_preview_" + String(AttentionItem.makeID(dedupeKey: dedupe).dropFirst(4))],
                    createdAt: at, updatedAt: at, isUnread: unread, disposition: disposition
                )
                attention.append(item)
                return item
            }

            var first: AttentionItem?
            for (threadIndex, thread) in threads.prefix(Self.largeThreadsPerChangeRequest).enumerated() {
                let item = add(dedupe: AttentionItem.dedupeKey(thread: thread.key), reason: reasons[(index + threadIndex) % reasons.count],
                               summary: "Comment from @\(thread.comments[0].author.username) on File\(threadIndex % 4).swift",
                               thread: thread.key, at: thread.lastActivityAt, unread: threadIndex % 3 == 0,
                               disposition: threadIndex % 6 == 5 ? .acknowledged : .open)
                first = first ?? item
            }
            if failing {
                _ = add(dedupe: AttentionItem.dedupeKey(changeRequest: snapshot.key, checkName: checks[0].name), reason: .ciFailed,
                        summary: "ci / unit-tests failed", check: checks[0].key, at: updated, unread: index % 8 == 0)
            }
            if involvement.contains(.reviewRequested) {
                _ = add(dedupe: AttentionItem.dedupeKey(changeRequest: snapshot.key, reason: .reviewRequested), reason: .reviewRequested,
                        summary: "@\(other.username) requested your review", at: updated, unread: true)
            }

            if index % 5 == 0, let first, let thread = threads.first,
               let id = TaskID(rawValue: "mc_st" + String(format: "%04d", index)) {
                let task = MCTask(id: id, type: .fixReview, createdAt: updated,
                                  origin: origin(snapshot, attentionID: first.id, thread: thread.key),
                                  trigger: trigger(snapshot, event: .reviewComment, capturedAt: updated, thread: thread),
                                  checkout: TaskCheckout(policy: .isolatedWorktree, mappedCheckoutPath: "~/Developer/stress",
                                                         baseSHA: summary.headSHA, sourceBranch: summary.sourceBranch,
                                                         targetBranch: summary.targetBranch))
                tasks.append(TaskRecord(task: task, activities: [
                    activity(id, 1, at: updated, .user, "mona-dev", .created, "Created from a preview comment", to: .waitingForAgent),
                ]))
                if let position = attention.firstIndex(where: { $0.id == first.id }) { attention[position].linkedTaskID = id }
            }
        }
        return (snapshots, attention, tasks)
    }
}
