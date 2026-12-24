import Foundation
import MergeCueCore

// MARK: - submit_review_findings

/// `{task_id, lease_id, expected_version, summary?, findings: [{file, line, severity, body}]}` (D101): a review
/// task's findings, each a comment on a line of the new side of the pull request's diff. MergeCue checks every file
/// and line against the diff, stores the findings as drafts and moves the task to `ready_for_review`; the owner
/// edits, discards or posts each one after approving it in the app.
public struct SubmitReviewFindingsParams: IPCMethodParams, Hashable {
    public typealias Output = SubmitReviewFindingsResult
    public static let method = IPCMethod.submitReviewFindings

    public var taskID: TaskID
    public var leaseID: String
    public var expectedVersion: Int
    public var summary: String?
    public var findings: [ReviewFindingInput]

    public init(taskID: TaskID, leaseID: String, expectedVersion: Int, summary: String? = nil, findings: [ReviewFindingInput]) {
        self.taskID = taskID
        self.leaseID = leaseID
        self.expectedVersion = expectedVersion
        self.summary = summary
        self.findings = findings
    }

    public func validate() throws(IPCError) {
        try IPCValidation.requireText(leaseID, field: "lease_id", maxLength: IPCLimits.maxLeaseIDLength)
        if let summary {
            try IPCValidation.requireText(summary, field: "summary", maxLength: ReviewFindingLimits.maxSummaryLength, kind: .multiline)
        }
        if findings.count > ReviewFindingLimits.maxFindings {
            throw IPCError.invalidParams(
                "'findings' must contain at most \(ReviewFindingLimits.maxFindings) entries (got \(findings.count)); send the most important ones."
            )
        }
        for (index, finding) in findings.enumerated() {
            let field = "findings[\(index)]"
            try IPCValidation.requireText(finding.file, field: "\(field).file", maxLength: ReviewFindingLimits.maxPathLength)
            try IPCValidation.requireRange(finding.line, field: "\(field).line", ReviewFindingLimits.lineRange)
            try IPCValidation.requireText(finding.body, field: "\(field).body", maxLength: ReviewFindingLimits.maxBodyLength, kind: .multiline)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case summary, findings
        case taskID = "task_id"
        case leaseID = "lease_id"
        case expectedVersion = "expected_version"
    }
}

/// `{version, state, accepted}`: the task's new version and state, and how many findings were stored.
public struct SubmitReviewFindingsResult: Codable, Sendable, Hashable {
    public var version: Int
    public var state: TaskState
    public var accepted: Int

    public init(version: Int, state: TaskState, accepted: Int) {
        self.version = version
        self.state = state
        self.accepted = accepted
    }

    private enum CodingKeys: String, CodingKey {
        case version, state, accepted
    }
}
