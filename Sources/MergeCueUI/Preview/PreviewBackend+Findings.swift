import Foundation
import MergeCueCore

// Review with AI findings (D101) and the owner's pasted answer (D102) for the in-memory preview backend. Pasted
// findings are parsed as strictly as by the engine; nothing is ever posted.

extension PreviewBackend {
    private nonisolated struct FindingsFingerprint: Encodable {
        var taskID: String
        var content: String
        var version: Int
    }

    func executeFindings(_ command: AppCommand) throws -> AppCommandResult {
        switch command {
        case .submitOwnerResult(let id, let reply, let patch, let replies):
            let trimmed = reply?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let patchText = patch?.trimmingCharacters(in: .newlines) ?? ""
            guard !trimmed.isEmpty || !patchText.isEmpty || replies.contains(where: { $0.postableReply != nil }) else { throw AppBackendError.invalidInput("Paste the agent's reply, its patch, or both.") }
            try transition(id, .submitResult, .resultSubmitted, "You pasted the agent's answer; ready for your review. Nothing was posted.") { task in
                task.proposedReply = trimmed.isEmpty ? nil : SecretRedactor.redact(trimmed)
                task.threadReplies = replies
                task.resultSummary = "Answer pasted by you."
                task.lease = nil
            }
            if !patchText.isEmpty, let index = state.tasks.firstIndex(where: { $0.id == id }) {
                let files = UnifiedDiffIndex(patchText + "\n").files
                state.tasks[index].artifacts.append(Artifact(
                    id: IDGenerator.artifactID(), taskID: id, kind: .diff, createdAt: now,
                    title: "Patch pasted by you: \(files.count) file\(files.count == 1 ? "" : "s")",
                    content: SecretRedactor.redact(patchText + "\n"),
                    metadata: ["changed_count": String(files.count), "source": "owner_paste"], reportedBy: .user
                ))
            }
            return AppCommandResult(message: "Answer added to task \(id). Review it, then post or apply it from the task.", tone: .success)
        case .startReviewTask(let key):
            if state.tasks.contains(where: { $0.task.type == .review && $0.task.origin.changeRequest == key && !$0.task.isTerminal }) {
                return .none
            }
            guard let snapshot = state.changeRequests.first(where: { $0.key == key }) else { throw AppBackendError.notFound("The pull request") }
            let summary = snapshot.summary
            let id = TaskID.generate(avoiding: Set(state.tasks.map(\.id)))
            let task = MCTask(
                id: id, type: .review, createdAt: now,
                origin: TaskOrigin(changeRequest: key, changeRequestRef: summary.ref, title: summary.title, webURL: summary.webURL),
                trigger: TaskTriggerSnapshot(capturedAt: now, headSHA: summary.headSHA, sourceBranch: summary.sourceBranch,
                                             targetBranch: summary.targetBranch),
                handoffCode: "PREVIEW1"
            )
            state.tasks.append(TaskRecord(task: task, activities: [
                TaskActivity(id: nextActivityID(), taskID: id, at: now, actor: .user, actorName: "mona-dev", kind: .created,
                             message: "Review with AI started by you", toState: .waitingForAgent),
            ]))
            return .none
        case .submitPastedFindings(let id, let text):
            let parsed: ReviewFindingsBlock.Parsed
            do {
                parsed = try ReviewFindingsBlock.parse(text)
            } catch {
                throw AppBackendError.invalidInput(error.errorDescription ?? "The findings could not be read.")
            }
            guard let record = state.tasks.first(where: { $0.id == id }), record.task.type == .review else {
                throw AppBackendError.notFound("Task \(id)")
            }
            let findings = try previewFindings(parsed.findings, for: record.task)
            try transition(id, .submitResult, .resultSubmitted, "You pasted the agent's review. Nothing was posted.") { task in
                task.findings = findings
                task.resultSummary = parsed.summary
                task.lease = nil
            }
            return AppCommandResult(message: "\(findings.count) finding\(findings.count == 1 ? "" : "s") added as draft comments. Nothing was posted.", tone: .success)
        case .editFinding(let id, let findingID, let body):
            try updateFinding(id, findingID) { finding in
                let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
                finding.editedBody = trimmed.isEmpty || trimmed == finding.body ? nil : trimmed
            }
            return .none
        case .editReply(let id, let thread, let body):
            guard let index = state.tasks.firstIndex(where: { $0.id == id }) else { throw AppBackendError.notFound("Task \(id)") }
            let text = SecretRedactor.redact(body.trimmingCharacters(in: .whitespacesAndNewlines))
            guard !text.isEmpty else { throw AppBackendError.invalidInput("Write a reply first.") }
            if let position = state.tasks[index].task.threadReplies.firstIndex(where: { $0.thread == thread }) {
                state.tasks[index].task.threadReplies[position].reply = text
            } else {
                state.tasks[index].task.proposedReply = text
            }
            state.tasks[index].task.version += 1
            return .none
        case .setFindingDiscarded(let id, let findingID, let discarded):
            try updateFinding(id, findingID) { $0.status = discarded ? .discarded : .draft }
            return AppCommandResult(message: discarded ? "Finding discarded. Nothing was posted." : "Finding restored as a draft.")
        case .requestFindingsPreview(let id, let findingIDs):
            return AppCommandResult(preview: try makeFindingsPreview(taskID: id, findingIDs: findingIDs))
        default:
            return .none
        }
    }

    /// Pasted findings as drafts. The preview world has no provider diff, so files and lines are taken as pasted
    /// (the engine checks them against the real diff).
    private func previewFindings(_ inputs: [ReviewFindingInput], for task: MCTask) throws -> [ReviewFinding] {
        let head = state.changeRequests.first { $0.key == task.origin.changeRequest }?.summary.headSHA
        guard inputs.count <= ReviewFindingLimits.maxFindings else {
            throw AppBackendError.invalidInput("Paste at most \(ReviewFindingLimits.maxFindings) findings.")
        }
        let accepted = inputs.map { ReviewFindingsValidator.Accepted(input: $0, diffHunk: nil) }
        return accepted.enumerated().map { offset, item in
            ReviewFinding(id: ReviewFinding.makeID(taskID: task.id, submission: task.version, index: offset, input: item.input),
                          path: item.input.file, line: item.input.line, severity: item.input.severity,
                          body: SecretRedactor.redact(InvisibleText.sanitized(item.input.body).text), headSHA: head,
                          diffHunk: item.diffHunk, reportedBy: .user, createdAt: now)
        }
    }

    private func updateFinding(_ id: TaskID, _ findingID: String, _ change: (inout ReviewFinding) -> Void) throws {
        guard let index = state.tasks.firstIndex(where: { $0.id == id }) else { throw AppBackendError.notFound("Task \(id)") }
        guard let position = state.tasks[index].task.findings.firstIndex(where: { $0.id == findingID }) else {
            throw AppBackendError.notFound("The finding")
        }
        guard state.tasks[index].task.findings[position].status != .posted else {
            throw AppBackendError.invalidInput("This finding is already posted.")
        }
        change(&state.tasks[index].task.findings[position])
        state.tasks[index].task.version += 1
    }

    func makeFindingsPreview(taskID: TaskID, findingIDs: [String]?) throws -> ActionPreview {
        guard let record = state.tasks.first(where: { $0.id == taskID }) else { throw AppBackendError.notFound("Task \(taskID)") }
        let task = record.task
        guard task.state == .readyForReview else {
            throw AppBackendError.invalidTransition("Findings can be posted while the review is ready for you.")
        }
        let drafts = task.findings.filter(\.isDraft)
        let chosen = findingIDs.map { ids in drafts.filter { ids.contains($0.id) } } ?? drafts
        guard !chosen.isEmpty else { throw AppBackendError.invalidInput("There are no draft findings to post.") }
        let account = state.accounts.first { $0.id == task.origin.account }
        var blocked: String?
        if let support = account?.capabilities.support(for: .createReviewComment), !support.isUsable {
            blocked = "\(Capability.createReviewComment.displayName): \(support.userFacingDescription)"
        }
        if account?.account.writesEnabled != true {
            blocked = blocked ?? "Remote writes are off for this account. Turn them on in Settings › Accounts to post."
        }
        let ref = task.origin.changeRequestRef
        let body = chosen.count == 1 ? chosen[0].text : chosen.map { "\($0.location) (\($0.severity.displayName.lowercased()))\n\($0.text)" }.joined(separator: "\n\n")
        let content = chosen.map { "\($0.id)|\($0.text)" }.joined(separator: "\n")
        let fingerprint = (try? MergeCueCoding.digest(FindingsFingerprint(taskID: taskID.rawValue, content: content, version: task.version)))
            ?? UUID().uuidString
        let preview = ActionPreview(
            id: IDGenerator.previewID(), taskID: taskID, action: .postReviewComment,
            title: chosen.count == 1 ? "Post comment on \(ref.shortLabel)" : "Post \(chosen.count) comments on \(ref.shortLabel)",
            target: chosen.count == 1 ? "\(chosen[0].location) on \(ref.string)" : "\(chosen.count) lines on \(ref.string)",
            body: body, headSHA: chosen.first?.headSHA, fingerprint: fingerprint,
            warnings: ["Preview data: approving records your decision, but nothing is written or posted."],
            canApprove: blocked == nil, blockedReason: blocked, createdAt: now, isSimulated: true, findingIDs: chosen.map(\.id)
        )
        previews[preview.id] = preview
        return preview
    }

    /// Marks the previewed findings posted (simulated) and finishes the task when no draft is left.
    func approveFindings(_ preview: ActionPreview) throws -> AppCommandResult {
        try transition(preview.taskID, .approveAction(.postReviewComment), .approved, "Approved \(preview.action.displayName)")
        try record(preview, decision: .approved)
        guard let index = state.tasks.firstIndex(where: { $0.id == preview.taskID }) else { throw AppBackendError.notFound("Task \(preview.taskID)") }
        var task = state.tasks[index].task
        for position in task.findings.indices where preview.findingIDs.contains(task.findings[position].id) {
            task.findings[position].status = .posted
            task.findings[position].postedAt = now
        }
        let remaining = task.findings.contains(where: \.isDraft)
        let from = task.state
        let next = (try? TaskStateMachine.next(from: from, on: TaskStateMachine.triggerAfterSuccessfulAction(moreActionsRemain: remaining), by: .system)) ?? from
        task.state = next
        task.version += 1
        task.updatedAt = now
        state.tasks[index].task = task
        appendActivity(preview.taskID, .system, nil, next == .done ? .completed : .actionSucceeded,
                       "\(preview.findingIDs.count) comment(s) posted (simulated)", from: from, to: next)
        previews[preview.id] = nil
        return AppCommandResult(message: "Approved. Preview data, nothing was posted.")
    }
}
