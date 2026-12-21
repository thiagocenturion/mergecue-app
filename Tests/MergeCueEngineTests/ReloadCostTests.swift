import Foundation
import MergeCueCore
import MergeCueIPC
import MergeCueStore
import Testing
@testable import MergeCueEngine

/// BP-M7: what a UI reload costs as task history grows, and what a heartbeat adds to it.
@Suite("Reload cost with task history (BP-M7)")
struct ReloadCostTests {
    /// Adds `count` finished tasks (copies of `template`), each with `activities` history rows.
    static func addFinishedTasks(_ h: Harness, template: MCTask, count: Int, activities: Int) async throws {
        var generator = SystemRandomNumberGenerator()
        for index in 0..<count {
            var task = template
            task.id = TaskID.generate(using: &generator)
            task.state = .done
            task.version = 1
            task.lease = nil
            task.updatedAt = Fixture.start.addingTimeInterval(TimeInterval(-index * 60))
            try await h.db.insertTask(task)
            for step in 0..<activities {
                try await h.db.appendActivity(TaskActivity(
                    id: "act_\(task.id.rawValue)_\(step)", taskID: task.id,
                    at: task.updatedAt.addingTimeInterval(TimeInterval(-step)), actor: .agent, actorName: "claude-code",
                    kind: .progress, message: "Step \(step) of the finished task's history."
                ))
            }
        }
    }

    @Test func aHeartbeatRenewsTheLeaseWithoutAddingHistory() async throws {
        let h = try await Harness.make()
        let (task, claim) = try await h.claimedTask()
        let before = try await h.activities(task.id).count
        for _ in 0..<5 {
            h.clock.advance(by: 60)
            _ = try await h.ok(HeartbeatParams(taskID: task.id, leaseID: claim.leaseID))
        }
        let after = try await h.task(task.id)
        #expect(try await h.activities(task.id).count == before)
        #expect(after.lease?.heartbeatAt == h.clock.now)
        #expect(after.lease?.expiresAt == h.clock.now.addingTimeInterval(600))
        #expect(after.version == task.version + 5)
        #expect(after.state == .working)
    }

    @Test func finishedTaskDetailsAreReusedUntilTheTaskChanges() async throws {
        let h = try await Harness.make()
        let template = try await h.engine.createTask(fromAttention: h.threadItemID)
        try await Self.addFinishedTasks(h, template: template, count: 3, activities: 2)
        let first = try await h.engine.taskDetails()
        #expect(first.count == 4)
        #expect(first.filter(\.task.isTerminal).allSatisfy { $0.activities.count == 2 })
        // A note added to a finished task (it emits .tasks(id)) shows on the next reload.
        let finished = try #require(first.first { $0.task.isTerminal })
        try await h.engine.recordHandoffCopied(finished.task.id)
        let second = try await h.engine.taskDetails()
        #expect(second.first { $0.task.id == finished.task.id }?.activities.count == 3)
        // Same tasks, same order, same history as reading each task on its own.
        for detail in second {
            let single = try await h.engine.taskDetail(detail.task.id)
            #expect(detail.activities.map(\.id) == single.activities.map(\.id))
            #expect(detail.artifacts.map(\.id) == single.artifacts.map(\.id))
            #expect(detail.approvals.map(\.id) == single.approvals.map(\.id))
        }
        #expect(second.map(\.task.id) == first.map(\.task.id))
    }

    /// Prints reload timings for a long history. Opt-in: `MERGECUE_BENCH=1 swift test --filter ReloadCostTests`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["MERGECUE_BENCH"] == "1"))
    func benchSnapshotWithLongHistory() async throws {
        let h = try await Harness.make()
        let template = try await h.engine.createTask(fromAttention: h.threadItemID)
        try await Self.addFinishedTasks(h, template: template, count: 500, activities: 30)
        let clock = ContinuousClock()
        _ = try await h.engine.snapshot()
        var samples: [Duration] = []
        for _ in 0..<10 {
            samples.append(try await clock.measure { _ = try await h.engine.snapshot() })
        }
        let sorted = samples.sorted()
        print("BENCH snapshot, 500 finished tasks x 30 activities: median \(sorted[5]), min \(sorted[0]), max \(sorted[9])")
    }
}
