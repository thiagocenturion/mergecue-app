import Foundation
import MergeCueCore

/// How far a marketing story's task has come (one frame of a website clip each).
public nonisolated enum MarketingStage: String, Sendable, Hashable, CaseIterable {
    /// Created, the handoff to the coding agent on screen.
    case handoff
    /// Claimed by the agent, progress coming in.
    case working
    /// Result submitted: patch, tests and replies wait for the owner.
    case ready
    /// The owner approved: patch applied and the reply posted (simulated, preview data).
    case done
}

/// What a marketing task does at each stage: who works on it, what it changes and says.
nonisolated struct MarketingTaskSpec {
    var id: String
    var type: TaskType
    var snapshot: ChangeRequestSnapshot
    var attentionID: String
    var thread: ReviewThread?
    var check: CheckRun?
    var log: LogExcerpt?
    var createdFrom: String
    var mapped: String
    var agent: String
    var runID: String
    var investigating: String
    var editing: String
    var changedPaths: String
    var testCommand: String
    var testsPassed: Int
    var testOutput: String
    var diff: String
    var additions: Int
    var deletions: Int
    var files: Int
    var summary: String
    var reply: String?
    var risks: [String] = []
    /// Minutes since the task was created, in the working and ready frames.
    var workingFor: Double = 3
    var readyAfter: Double = 4
    /// Minutes since the result was submitted (ready and done frames).
    var readyAgo: Double = 0.5
    var attachments: [TaskAttachment] = []
    var coversAllFeedback = false
    var threadReplies: [ThreadReplyProposal] = []
}

nonisolated extension PreviewWorld {
    // swiftlint:disable:next function_body_length
    func marketingTask(_ spec: MarketingTaskSpec, stage: MarketingStage) -> TaskRecord {
        let id = taskID(spec.id)
        let snapshot = spec.snapshot
        let event: ChangeEventType = spec.check != nil ? .ciFailed : .reviewComment
        let created: Date = switch stage {
        case .handoff: ago(minutes: 0.3)
        case .working: ago(minutes: spec.workingFor)
        case .ready, .done: ago(minutes: spec.readyAgo + spec.readyAfter)
        }
        let base = snapshot.summary.headSHA ?? ""
        var task = MCTask(
            id: id, type: spec.type, state: .waitingForAgent, version: 1, createdAt: created, updatedAt: created,
            origin: origin(snapshot, attentionID: spec.attentionID, thread: spec.thread?.key, check: spec.check?.key),
            trigger: trigger(snapshot, event: event, capturedAt: created, thread: spec.thread, log: spec.log),
            checkout: worktree(id, mapped: spec.mapped, snapshot: snapshot, base: base),
            attachments: spec.attachments, coversAllFeedback: spec.coversAllFeedback
        )
        var activities = [activity(id, 1, at: created, .user, sofia(snapshot.summary.providerKind).username, .created, spec.createdFrom,
                                   to: .waitingForAgent)]
        guard stage != .handoff else { return TaskRecord(task: task, activities: activities) }

        // Working and later: the agent claimed it right away and reports its phases.
        let start = created.timeIntervalSince(now) / 60 * -1
        let end = stage == .working ? 0.3 : spec.readyAgo
        let span = start - end
        func at(_ fraction: Double) -> Date { ago(minutes: start - span * fraction) }
        task.agentLabel = spec.agent
        task.state = .working
        task.version = 6
        activities += [
            activity(id, 2, at: at(0.05), .agent, spec.agent, .claimed, "Claimed the task", from: .waitingForAgent, to: .working),
            activity(id, 3, at: at(0.12), .agent, spec.agent, .progress, "Investigating: \(spec.investigating)", data: ["phase": "investigating"]),
            activity(id, 4, at: at(0.45), .agent, spec.agent, .progress, "Editing: \(spec.editing)", data: ["phase": "editing"]),
            activity(id, 5, at: at(0.7), .agent, spec.agent, .changesReported,
                     "Reported \(spec.files) changed file\(spec.files == 1 ? "" : "s")", data: ["changed_paths": spec.changedPaths]),
            activity(id, 6, at: at(0.82), .agent, spec.agent, .progress, "Testing: \(spec.testCommand)", data: ["phase": "testing"]),
        ]
        if stage == .working {
            task.updatedAt = at(0.82)
            task.lease = AgentLease(agentName: spec.agent, runID: spec.runID, leaseID: "lease_\(spec.id)", claimedAt: at(0.05),
                                    heartbeatAt: now.addingTimeInterval(-15), expiresAt: later(minutes: 10))
            return TaskRecord(task: task, activities: activities)
        }

        let artifacts = [
            Artifact(id: "art_\(spec.id.dropFirst(3))_diff", taskID: id, kind: .diff, createdAt: at(0.7), title: "Worktree diff (recomputed by MergeCue)",
                     content: spec.diff, metadata: ["files_changed": "\(spec.files)", "additions": "\(spec.additions)", "deletions": "\(spec.deletions)",
                                                     "base_sha": base], reportedBy: .system),
            Artifact(id: "art_\(spec.id.dropFirst(3))_test", taskID: id, kind: .testRun, createdAt: at(0.9), title: spec.testCommand,
                     content: spec.testOutput, metadata: ["command": spec.testCommand, "status": "passed", "exit_code": "0",
                                                          "passed": "\(spec.testsPassed)", "failed": "0", "skipped": "0"],
                     reportedBy: .agent),
        ] + (spec.reply.map {
            [Artifact(id: "art_\(spec.id.dropFirst(3))_reply", taskID: id, kind: .proposedReply, createdAt: at(1),
                      title: "Proposed reply to @\(spec.thread?.rootComment?.author.username ?? "reviewer")", content: $0, reportedBy: .agent)]
        } ?? [])
        task.state = .readyForReview
        task.version = 11
        task.updatedAt = at(1)
        task.artifactIDs = artifacts.map(\.id)
        task.resultSummary = spec.summary
        task.proposedReply = spec.reply
        task.knownRisks = spec.risks
        task.threadReplies = spec.threadReplies
        activities += [
            activity(id, 7, at: at(0.9), .agent, spec.agent, .testsReported, "\(spec.testCommand): \(spec.testsPassed) passed, 0 failed",
                     data: ["status": "passed"]),
            activity(id, 8, at: at(1), .agent, spec.agent, .resultSubmitted,
                     spec.reply == nil && spec.threadReplies.isEmpty ? "Submitted result" : "Submitted result with a proposed reply",
                     from: .working, to: .readyForReview),
        ]
        guard stage == .done else { return TaskRecord(task: task, activities: activities, artifacts: artifacts) }

        // Done: the owner approved the patch and the reply a minute ago.
        let owner = sofia(snapshot.summary.providerKind).username
        let provider = snapshot.summary.providerKind.displayName
        task.state = .done
        task.version = 15
        task.updatedAt = ago(minutes: 0.2)
        task.approvals = [
            ApprovalRecord(id: "apr_\(spec.id.dropFirst(3))_1", taskID: id, action: .applyPatch, decision: .approved,
                           decidedAt: ago(minutes: 1), previewFingerprint: "7c2e9a41f0b3d58e"),
            ApprovalRecord(id: "apr_\(spec.id.dropFirst(3))_2", taskID: id, action: .postReply, decision: .approved,
                           decidedAt: ago(minutes: 0.3), previewFingerprint: "b19d04e7a6c2f385"),
        ]
        activities += [
            activity(id, 9, at: ago(minutes: 1), .user, owner, .approved, "Approved Apply patch", from: .readyForReview, to: .approvedAction),
            activity(id, 10, at: ago(minutes: 0.9), .system, nil, .actionSucceeded, "Patch applied to \(spec.mapped)",
                     from: .approvedAction, to: .readyForReview),
            activity(id, 11, at: ago(minutes: 0.3), .user, owner, .approved, "Approved Post reply", from: .readyForReview, to: .approvedAction),
            activity(id, 12, at: ago(minutes: 0.2), .system, nil, .completed,
                     "Reply posted to @\(spec.thread?.rootComment?.author.username ?? "reviewer") on \(provider)", from: .approvedAction, to: .done),
        ]
        return TaskRecord(task: task, activities: activities, artifacts: artifacts)
    }
}
