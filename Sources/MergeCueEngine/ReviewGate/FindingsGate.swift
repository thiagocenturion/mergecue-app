import Foundation
import MergeCueCore
import MergeCueStore

// The review gate for review findings (D101): posting one or more draft findings as new inline comments
// (`post_review_comment`). The preview shows exactly the text that is posted (the owner's edit or the agent's body,
// invisible characters removed) and the line it lands on; it can only be approved while the change request's head
// is still the one the findings were checked against. Right before posting, the head is read again; a moved head
// blocks the task and nothing is posted. Each posted finding is recorded at once, so a failure halfway never posts
// the same comment twice.

extension MergeCueEngine {
    /// The preview of posting `findingIDs` (nil: every draft finding) of a review task in `ready_for_review`.
    public func previewFindings(_ taskID: TaskID, findingIDs: [String]?) async throws(EngineError) -> ReviewPreview {
        try await uiCall {
            guard RemoteWritePolicy.isEnabled(.postReviewComment) else { throw EngineError.disabledByPolicy(.postReviewComment) }
            let task = try await requireTask(taskID)
            guard task.state == .readyForReview else {
                throw EngineError.invalidTransition("Previews are available when the review is ready for you (it is \(task.state.displayName.lowercased())).")
            }
            let preview = try await previewPostFindings(task, findingIDs: findingIDs)
            previews[preview.id] = preview
            return preview
        }
    }

    func previewPostFindings(_ task: MCTask, findingIDs: [String]?) async throws -> ReviewPreview {
        guard task.type == .review else {
            throw EngineError.unsupported("Only Review with AI tasks have findings to post.")
        }
        let drafts = task.findings.filter(\.isDraft)
        let chosen: [ReviewFinding]
        if let findingIDs {
            let wanted = Set(findingIDs)
            chosen = drafts.filter { wanted.contains($0.id) }
            guard chosen.count == wanted.count else {
                throw EngineError.invalidInput("Some of the selected findings were posted or discarded already. Select them again.")
            }
        } else {
            chosen = drafts
        }
        guard !chosen.isEmpty else {
            throw EngineError.unsupported("There are no draft findings to post.")
        }
        let ref = task.origin.changeRequestRef
        let abbreviation = task.origin.providerKind.changeRequestAbbreviation
        let snapshot = try await database.snapshot(task.origin.changeRequest)
        var (canApprove, reason) = try await remoteGate(task, capability: .createReviewComment)
        let reviewedHead = chosen.compactMap(\.headSHA).first
        let currentHead = snapshot?.summary.headSHA
        if canApprove, let reviewedHead, let currentHead, reviewedHead.caseInsensitiveCompare(currentHead) != .orderedSame {
            canApprove = false
            reason = "The \(abbreviation) changed since the agent reviewed it (\(reviewedHead.prefix(12)) → \(currentHead.prefix(12))), "
                + "so the line numbers may have moved. Copy the comments and post them on \(task.origin.providerKind.displayName), or review it again."
        }
        if canApprove, snapshot?.summary.state != .open {
            canApprove = false
            reason = "The \(abbreviation) is no longer open."
        }
        let texts = chosen.map { InvisibleText.sanitized($0.text) }
        let removed = texts.reduce(0) { $0 + $1.removedCount }
        let body: String = chosen.count == 1
            ? texts[0].text
            : zip(chosen, texts).map { "\($0.location) (\($0.severity.displayName.lowercased()))\n\($1.text)" }.joined(separator: "\n\n")
        let target = chosen.count == 1
            ? "\(chosen[0].location) on \(ref.string)"
            : "\(chosen.count) lines on \(ref.string)"
        return try makePreview(
            task: task, action: .postReviewComment,
            title: chosen.count == 1 ? "Post comment on \(ref.shortLabel)" : "Post \(chosen.count) comments on \(ref.shortLabel)",
            target: target,
            body: body, rawContent: Self.findingsContent(chosen),
            headSHA: reviewedHead ?? currentHead, threadVersion: nil,
            warnings: removed > 0
                ? ["MergeCue removed \(removed) invisible or text-direction character(s) from the agent's text. The comments are posted exactly as shown."]
                : [],
            canApprove: canApprove, blockedReason: reason,
            findingIDs: chosen.map(\.id)
        )
    }

    /// What a findings preview fingerprints and what is posted: id, place and sanitized text of each finding.
    static func findingsContent(_ findings: [ReviewFinding]) -> String {
        findings.map { "\($0.id)|\($0.path)|\($0.line)|\(InvisibleText.sanitized($0.text).text)" }.joined(separator: "\n")
    }

    /// Fresh state + write of an approved findings preview (called from `freshCheckAndWrite`).
    func writeFindings(_ preview: ReviewPreview, task: MCTask, account: Account) async throws -> GateWriteResult {
        let key = task.origin.changeRequest
        let abbreviation = task.origin.providerKind.changeRequestAbbreviation
        let provider = try await provider(for: account.id)
        let head = try await provider.headInfo(for: key)
        if head.state != .open {
            return .stale("The \(abbreviation) is \(head.state.rawValue).")
        }
        guard let expected = preview.headSHA else {
            return .stale("MergeCue doesn't know which commit the findings were checked against.")
        }
        if let current = head.headSHA, expected.caseInsensitiveCompare(current) != .orderedSame {
            return .stale("The head moved from \(expected.prefix(12)) to \(current.prefix(12)) since the review; the line numbers may no longer match.")
        }
        let chosen = preview.findingIDs.compactMap { id in task.findings.first { $0.id == id } }
        guard chosen.count == preview.findingIDs.count, chosen.allSatisfy(\.isDraft),
              ContentDigest.sha256Hex(Self.findingsContent(chosen)) == preview.contentDigest
        else {
            return .stale("The findings changed since the preview.")
        }
        var posted = 0
        for finding in chosen {
            // Atlassian asks for writes to be spaced out: never two Bitbucket POSTs back to back.
            if posted > 0, key.kind == .bitbucketCloud { try await env.clock.sleep(for: 1) }
            let comment = try await provider.createReviewComment(NewLineComment(
                path: finding.path, line: finding.line, oldLine: finding.oldLine, oldPath: finding.oldPath,
                body: InvisibleText.sanitized(finding.text).text, headSHA: expected
            ), on: key)
            posted += 1
            let latest = try await requireTask(task.id)
            try await persistUpdate(latest) { current in
                guard let index = current.findings.firstIndex(where: { $0.id == finding.id }) else { return }
                current.findings[index].status = .posted
                current.findings[index].postedAt = now
                current.findings[index].postedCommentID = comment.id
                current.findings[index].postedURL = comment.webURL
            }
            await recordActivity(task.id, actor: .system, kind: .note,
                                 message: "Comment posted on \(finding.location) (comment \(comment.id)).",
                                 data: ["finding_id": finding.id, "comment_id": comment.id])
        }
        return .written(posted == 1 ? "Comment posted on \(chosen[0].location)." : "\(posted) comments posted on \(task.origin.changeRequestRef.shortLabel).")
    }
}
