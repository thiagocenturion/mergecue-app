import Foundation
import MergeCueCore
import MergeCueIPC
import MergeCueStore

// `submit_review_findings` (D101): a review task's findings, checked against the provider's diff and stored as
// draft inline comments. Same check order as the other lease-holding writes (AgentWriteHandlers.swift). Nothing is
// posted: the owner reviews each finding and approves posting it in the app.

extension MergeCueEngine {
    func submitReviewFindings(_ params: SubmitReviewFindingsParams) async throws -> SubmitReviewFindingsResult {
        let (task, lease) = try await loadForAgentWrite(params.taskID, leaseID: params.leaseID, expectedVersion: params.expectedVersion)
        guard task.type == .review else {
            throw IPCError.validationFailed(
                "Task \(task.id.rawValue) is a \(task.type.rawValue) task. submit_review_findings is only for review tasks; use submit_result."
            )
        }
        try requireTransition(task, .submitResult)
        let stored: [ReviewFinding]
        do {
            stored = try await checkedFindings(params.findings, for: task, by: .agent)
        } catch let error as ReviewFindingsError {
            throw IPCError.validationFailed(
                (error.errorDescription ?? "The findings were not accepted.")
                    + " Fix them and call submit_review_findings again (file = a path from get_diff, line = a line on the new side of one of its hunks)."
            )
        }
        let summary = params.summary.map { SecretRedactor.redact($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        var newArtifacts: [Artifact] = []
        if let summary, !summary.isEmpty {
            newArtifacts.append(Artifact(
                id: ids.artifactID(), taskID: task.id, kind: .summary, createdAt: now, title: "Review summary",
                content: summary, metadata: ["findings": String(stored.count)], reportedBy: .agent
            ))
        }
        for artifact in newArtifacts {
            try await database.insertArtifact(artifact)
        }
        let updated = try await transition(
            task, on: .submitResult, by: .agent, actorName: lease.agentName,
            message: "Review submitted by \(lease.agentName): \(Self.findingCount(stored.count)), ready for your review. Nothing was posted.",
            data: ["findings": String(stored.count)]
        ) {
            $0.findings = stored
            $0.resultSummary = (summary?.isEmpty ?? true) ? nil : summary
            $0.artifactIDs.append(contentsOf: newArtifacts.map(\.id))
            $0.lease = nil
        }
        await appendAudit(
            actor: "agent:\(lease.agentName)", action: IPCMethod.submitReviewFindings.rawValue, target: task.id.rawValue,
            outcome: .succeeded, detail: "\(stored.count) finding(s)", taskID: task.id
        )
        await notifyResultReady(updated, agentName: lease.agentName)
        return SubmitReviewFindingsResult(version: updated.version, state: updated.state, accepted: stored.count)
    }
}
