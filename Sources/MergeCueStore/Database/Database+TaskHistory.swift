import Foundation
import MergeCueCore

/// The history rows of one task: what `activities(task:)`, `artifacts(task:)` and `approvals(task:)` return.
public struct TaskHistoryRows: Sendable, Hashable {
    public var activities: [TaskActivity] = []
    public var artifacts: [Artifact] = []
    public var approvals: [ApprovalRecord] = []

    public init(activities: [TaskActivity] = [], artifacts: [Artifact] = [], approvals: [ApprovalRecord] = []) {
        self.activities = activities
        self.artifacts = artifacts
        self.approvals = approvals
    }
}

extension MergeCueDatabase {
    /// SQLite's bound-parameter limit is 32,766 on current builds (999 on old ones); stay well under either.
    static let historyBatchSize = 500

    /// The history of many tasks in three queries per batch of ids, instead of three per task (BP-M7). Each list is
    /// in the order the single-task reads use; a task with no rows maps to empty lists.
    public func history(tasks ids: [TaskID]) throws -> [TaskID: TaskHistoryRows] {
        var result: [TaskID: TaskHistoryRows] = [:]
        for id in ids { result[id] = TaskHistoryRows() }
        var start = 0
        while start < ids.count {
            let batch = Array(ids[start..<min(start + Self.historyBatchSize, ids.count)])
            start += batch.count
            let values = batch.map { SQLiteValue.text($0.rawValue) }
            let placeholders = Array(repeating: "?", count: batch.count).joined(separator: ", ")
            let activities = try connection.query(
                "SELECT task_id, data FROM task_activities WHERE task_id IN (\(placeholders)) ORDER BY at, seq", values
            ) { row in (row.text(0), decodeListRow(TaskActivity.self, from: row, column: 1)) }
            for case (let id, let activity?) in activities {
                guard let taskID = TaskID(rawValue: id) else { continue }
                result[taskID, default: TaskHistoryRows()].activities.append(activity)
            }
            let artifacts = try connection.query(
                "SELECT task_id, data FROM artifacts WHERE task_id IN (\(placeholders)) ORDER BY created_at, id", values
            ) { row in (row.text(0), decodeListRow(Artifact.self, from: row, column: 1)) }
            for case (let id, let artifact?) in artifacts {
                guard let taskID = TaskID(rawValue: id) else { continue }
                result[taskID, default: TaskHistoryRows()].artifacts.append(artifact)
            }
            let approvals = try connection.query(
                "SELECT task_id, data FROM approvals WHERE task_id IN (\(placeholders)) ORDER BY decided_at, id", values
            ) { row in (row.text(0), decodeListRow(ApprovalRecord.self, from: row, column: 1)) }
            for case (let id, let approval?) in approvals {
                guard let taskID = TaskID(rawValue: id) else { continue }
                result[taskID, default: TaskHistoryRows()].approvals.append(approval)
            }
        }
        return result
    }
}
