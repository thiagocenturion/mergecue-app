import Foundation
import MCP
import MergeCueCore
import MergeCueIPC

extension MergeCueToolCatalog {
    /// Review task writes (D101). Local MergeCue state only: findings become draft comments the owner reviews.
    static let reviewWrites: [MergeCueToolDefinition] = [
        MergeCueToolDefinition(
            SubmitReviewFindingsParams.self,
            title: "Submit review findings",
            description: """
                Hand the findings of a review task (type review) to the owner; the task becomes ready_for_review. Each \
                finding is one comment on one line: file = a path in the pull request's diff (as get_diff lists it), \
                line = a line number on the new side of one of that file's hunks, severity = blocking, suggestion, nit \
                or question, body = the comment text (plain text or Markdown). At most \
                \(ReviewFindingLimits.maxFindings) findings; send an empty list when you found nothing, with a short \
                summary. MergeCue checks every file and line against the diff and rejects the whole call \
                (validation_failed, listing each problem) when one does not match. Returns {version, state, \
                accepted}. Nothing is posted: the owner reads each finding as a draft comment, edits or discards it, \
                and approves posting it in MergeCue.
                """,
            inputSchema: JSONSchema.object([
                "task_id": SchemaFields.taskID(),
                "lease_id": SchemaFields.leaseID,
                "expected_version": SchemaFields.expectedVersion,
                "summary": JSONSchema.string("Overall verdict in one or two sentences (plain text or Markdown).", minLength: 1, maxLength: ReviewFindingLimits.maxSummaryLength),
                "findings": JSONSchema.array(
                    "Your findings, most important first; an empty list when there are none.",
                    items: JSONSchema.object([
                        "file": JSONSchema.string("Path of the file in the diff, e.g. Sources/App/Retry.swift.", minLength: 1, maxLength: ReviewFindingLimits.maxPathLength),
                        "line": JSONSchema.integer("Line number on the new side of the diff (a context or added line of a hunk).", minimum: ReviewFindingLimits.lineRange.lowerBound, maximum: ReviewFindingLimits.lineRange.upperBound),
                        "severity": JSONSchema.string("How much it matters.", enumValues: Enums.severities),
                        "body": JSONSchema.string("The comment, written to the pull request's author.", minLength: 1, maxLength: ReviewFindingLimits.maxBodyLength),
                    ], required: ["file", "line", "severity", "body"], description: "One finding."),
                    maxItems: ReviewFindingLimits.maxFindings
                ),
            ], required: ["task_id", "lease_id", "expected_version", "findings"])
        ),
    ]
}
