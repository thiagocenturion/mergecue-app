import Foundation
import MergeCueCore
import MergeCueStore

// "Review with AI" tasks (D101): the agent reviews a pull/merge request and hands back findings, each a draft
// inline comment on a line of the new side of its diff. Findings come from MCP `submit_review_findings` or from the
// owner's "Paste findings" (Without MCP); both are checked against the provider's diff and stored on the task. The
// owner edits, discards or posts them; posting goes through the review gate (`post_review_comment`).

extension MergeCueEngine {
    /// Largest provider diff read to check findings against.
    static let maxFindingsDiffBytes = 1024 * 1024

    // MARK: Create

    /// "Review with AI": a `review` task for an open change request, in `waiting_for_agent`. Idempotent: while the
    /// change request has an active review task, that task is returned.
    public func createReviewTask(for key: ChangeRequestKey) async throws(EngineError) -> MCTask {
        try await uiCall {
            if let existing = try await activeReviewTask(for: key) { return existing }
            guard let snapshot = try await database.snapshot(key) else {
                throw EngineError.notFound("Change request \(key.kind.formattedNumber(key.number))")
            }
            guard snapshot.summary.state == .open else {
                throw EngineError.invalidInput("Only open \(key.kind.changeRequestNoun)s can be reviewed.")
            }
            let summary = snapshot.summary
            let origin = TaskOrigin(
                changeRequest: summary.key, changeRequestRef: summary.ref, title: summary.title, webURL: summary.webURL
            )
            let trigger = TaskTriggerSnapshot(
                capturedAt: now, headSHA: summary.headSHA, sourceBranch: summary.sourceBranch, targetBranch: summary.targetBranch
            )
            let task = try await insertCreatedTask(type: .review, origin: origin, trigger: trigger, ruleID: nil, reason: "Review with AI")
            await prepareCheckoutQuietly(task.id)
            return try await requireTask(task.id)
        }
    }

    /// The change request's active (non-terminal) review task, if any.
    func activeReviewTask(for key: ChangeRequestKey) async throws -> MCTask? {
        try await database.tasks(states: TaskState.active).first { $0.type == .review && $0.origin.changeRequest == key }
    }

    /// For a review handed to an agent (again), the commit it reads from now on: a review is about the commits that were
    /// there when it started, so the app can tell when newer ones arrived (D148). Nil for other tasks.
    func reviewStartHead(_ task: MCTask) async -> String? {
        guard task.type == .review else { return nil }
        return try? await database.snapshot(task.origin.changeRequest)?.summary.headSHA
    }

    // MARK: Owner paste (Without MCP)

    /// "Paste findings": the owner hands in the findings block of a review the agent ran Without MCP. Checked exactly
    /// like `submit_review_findings`; the task goes `waiting_for_agent` / `working` → `ready_for_review` (user).
    @discardableResult
    public func submitOwnerFindings(_ id: TaskID, findings: [ReviewFindingInput], summary: String?) async throws(EngineError) -> MCTask {
        try await uiCall {
            let task = try await requireTask(id)
            guard task.type == .review else {
                throw EngineError.invalidInput("Findings can only be added to a Review with AI task.")
            }
            guard TaskStateMachine.canTransition(from: task.state, on: .submitResult, by: .user) else {
                throw EngineError.invalidTransition("Findings can be pasted while the review waits for the agent (it is \(task.state.displayName.lowercased())).")
            }
            let trimmedSummary = summary?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let trimmedSummary, trimmedSummary.unicodeScalars.count > ReviewFindingLimits.maxSummaryLength {
                throw EngineError.invalidInput("The summary is longer than \(ReviewFindingLimits.maxSummaryLength) characters.")
            }
            let stored: [ReviewFinding]
            do {
                stored = try await checkedFindings(findings, for: task, by: .user)
            } catch let error as ReviewFindingsError {
                throw EngineError.invalidInput(error.localizedDescription)
            }
            let updated = try await transition(
                task, on: .submitResult, by: .user,
                message: "You pasted the agent's review: \(Self.findingCount(stored.count)). Nothing was posted.",
                data: ["findings": String(stored.count), "source": "owner_paste"]
            ) {
                $0.findings = stored
                $0.resultSummary = (trimmedSummary?.isEmpty ?? true) ? nil : trimmedSummary.map(SecretRedactor.redact)
                $0.lease = nil
            }
            forgetPreviews(for: id)
            await appendAudit(actor: "user", action: "submit_review_findings", target: id.rawValue, outcome: .succeeded,
                              detail: "\(stored.count) finding(s) pasted by the owner", taskID: id)
            return updated
        }
    }

    // MARK: Edit, discard, restore

    /// Replaces the text a draft finding posts (the agent's text stays for the history). An empty edit restores it.
    @discardableResult
    public func editFinding(_ id: TaskID, findingID: String, body: String) async throws(EngineError) -> MCTask {
        try await uiCall {
            let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.unicodeScalars.count > ReviewFindingLimits.maxBodyLength {
                throw EngineError.invalidInput("A comment can be at most \(ReviewFindingLimits.maxBodyLength) characters.")
            }
            return try await updateFinding(id, findingID: findingID) { finding in
                guard finding.isDraft else { throw EngineError.invalidInput("Only draft findings can be edited.") }
                finding.editedBody = trimmed.isEmpty || trimmed == finding.body ? nil : trimmed
            }
        }
    }

    /// Sets a finding aside (`discarded`) or brings it back (`draft`). Posted findings stay posted.
    @discardableResult
    public func setFindingDiscarded(_ id: TaskID, findingID: String, discarded: Bool) async throws(EngineError) -> MCTask {
        try await uiCall {
            try await updateFinding(id, findingID: findingID) { finding in
                guard finding.status != .posted else { throw EngineError.invalidInput("This finding is already posted.") }
                finding.status = discarded ? .discarded : .draft
            }
        }
    }

    private func updateFinding(_ id: TaskID, findingID: String, _ change: (inout ReviewFinding) throws -> Void) async throws -> MCTask {
        let task = try await requireTask(id)
        guard task.state == .readyForReview else {
            throw EngineError.invalidTransition("Findings can be changed while the review is ready for you (it is \(task.state.displayName.lowercased())).")
        }
        guard let index = task.findings.firstIndex(where: { $0.id == findingID }) else {
            throw EngineError.notFound("Finding \(findingID)")
        }
        var finding = task.findings[index]
        try change(&finding)
        let updated = try await persistUpdate(task) { $0.findings[index] = finding }
        // A preview shows the text as it was: an edit or discard invalidates it.
        forgetPreviews(for: id)
        return updated
    }

    // MARK: Checking findings

    /// Checks `inputs` against the provider's current diff of the task's change request and returns them as stored
    /// findings: bodies sanitized (invisible characters removed) and redacted, ids stable per submission.
    func checkedFindings(_ inputs: [ReviewFindingInput], for task: MCTask, by actor: TransitionActor) async throws -> [ReviewFinding] {
        let payload: DiffPayload
        do {
            payload = try await provider(for: task.origin.account).diff(for: task.origin.changeRequest, maxBytes: Self.maxFindingsDiffBytes)
        } catch let error as ProviderError {
            throw ReviewFindingsError(problems: [
                "MergeCue could not read the \(task.origin.providerKind.changeRequestAbbreviation)'s diff to check the findings (\(error.errorDescription ?? error.code)). Try again.",
            ])
        }
        let index = UnifiedDiffIndex(payload.unifiedDiff)
        let accepted = try ReviewFindingsValidator.validate(inputs, against: index, diffTruncated: payload.truncated)
        var head = payload.headSHA
        if head == nil { head = try? await database.snapshot(task.origin.changeRequest)?.summary.headSHA }
        if head == nil { head = task.trigger.headSHA }
        let submission = task.version
        return accepted.enumerated().map { offset, item in
            let body = SecretRedactor.redact(InvisibleText.sanitized(item.input.body).text)
            return ReviewFinding(
                id: ReviewFinding.makeID(taskID: task.id, submission: submission, index: offset, input: item.input),
                path: item.input.file, line: item.input.line, severity: item.input.severity, body: body,
                headSHA: head, diffHunk: item.diffHunk.map { SecretRedactor.redact($0) },
                oldLine: item.oldLine, oldPath: item.oldPath, reportedBy: actor, createdAt: now
            )
        }
    }

    static func findingCount(_ count: Int) -> String {
        count == 0 ? "no findings" : count == 1 ? "1 finding" : "\(count) findings"
    }
}
