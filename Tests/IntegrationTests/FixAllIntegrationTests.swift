import Foundation
import MergeCueCore
import MergeCueEngine
import MergeCueFixtures
import MergeCueRuntime
import MergeCueStore
import Testing

/// "Fix all feedback" (D99) over real processes and each provider's real adapter: one task for every open thread and
/// failing check, worked by an agent through `mergecue-mcp`, then every reply posted on its own thread.
@Suite("Fix all over real processes")
struct FixAllIntegrationTests {
    static func account(_ kind: ProviderKind) -> AccountKey {
        switch kind {
        case .github: GitHubFixtures.accountKey
        case .gitlab: GitLabFixtures.accountKey
        case .bitbucketCloud: BitbucketFixtures.accountKey
        }
    }

    /// A finished Fix all task on #42 of `kind`, with writes on.
    static func finishedTask(_ h: DemoHarness, _ kind: ProviderKind) async throws -> MCTask {
        await h.runtime.refresh()
        let key = try #require(try await h.items(kind).first { $0.changeRequest.number == 42 }?.changeRequest)
        let task = try await h.engine.createFixAllTask(key)
        #expect(task.coversAllFeedback)
        #expect(task.coveredThreads.count > 1, "\(kind): \(task.coveredThreads.count) threads")
        let (report, output) = try await h.runAgentSim(scenario: "fix-all", taskID: task.id)
        #expect(report["passed"]?.boolValue == true, "\(report.failedSimSteps) stderr: \(output.stderr.suffix(2000))")
        let done = try await h.engine.taskDetail(task.id).task
        #expect(done.state == .readyForReview)
        #expect(Set(done.threadReplies.map(\.thread)) == Set(done.coveredThreads))
        #expect(h.scenario.providerWrites(kind).isEmpty)
        try await h.engine.setWritesEnabled(account(kind), true)
        return done
    }

    /// Applies the agent's patch to the owner's checkout.
    static func applyPatch(_ h: DemoHarness, _ task: MCTask) async throws {
        let preview = try await h.engine.previewAction(task.id, .applyPatch)
        #expect(preview.canApprove, "\(preview.blockedReason ?? "")")
        let outcome = try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
        guard case .performed(.readyForReview, _) = outcome else { Issue.record("apply: \(outcome)"); return }
    }

    /// Previews and approves every reply, like the reply sheet does. Returns the last state.
    static func postAllReplies(_ h: DemoHarness, _ task: MCTask) async throws -> TaskState? {
        var last: TaskState?
        for thread in task.coveredThreads {
            var outcome = try await Self.postReply(h, task, thread)
            // The demo script adds a reviewer comment on a later sync. On a slow run it can land between the preview
            // and the click, which rightly stops the reply: sync and look again, as the owner would.
            if case .blocked(let reason) = outcome, reason.contains("thread changed") {
                await h.runtime.refresh()
                outcome = try await Self.postReply(h, task, thread)
            }
            guard case .performed(let state, _) = outcome else {
                Issue.record("\(thread.shortID): \(outcome)")
                return nil
            }
            last = state
        }
        return last
    }

    static func postReply(_ h: DemoHarness, _ task: MCTask, _ thread: ThreadKey) async throws -> ActionOutcome {
        let preview = try await h.engine.previewAction(task.id, .postReply, thread: thread)
        #expect(preview.canApprove, "\(preview.blockedReason ?? "")")
        return try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
    }

    @Test("one pass answers every thread", arguments: ProviderKind.allCases)
    func postsEveryReply(_ kind: ProviderKind) async throws {
        let h = try await DemoHarness.start(ipc: true)
        defer { h.home.remove() }
        let task = try await Self.finishedTask(h, kind)
        try await Self.applyPatch(h, task)
        #expect(try await Self.postAllReplies(h, task) == .done)

        let writes = h.scenario.providerWrites(kind)
        #expect(writes.count == task.coveredThreads.count, "\(writes.map { "\($0.method) \($0.url.path)" })")
        let sent = writes.map { String(decoding: $0.body ?? Data(), as: UTF8.self) }
        for thread in task.coveredThreads {
            let reply = try #require(task.proposedReply(for: thread))
            #expect(sent.filter { $0.contains(reply) }.count == 1, "\(thread.shortID)")
        }
        await h.runtime.stop()
    }

    /// The same without MCP (D128): the owner pastes one answer with a numbered reply per comment.
    @Test("one pasted answer replies on every thread", arguments: ProviderKind.allCases)
    func pastedAnswerPostsEveryReply(_ kind: ProviderKind) async throws {
        let h = try await DemoHarness.start(ipc: false)
        defer { h.home.remove() }
        try await h.engine.setAgentIntegration(.promptsOnly)
        await h.runtime.refresh()
        let key = try #require(try await h.items(kind).first { $0.changeRequest.number == 42 }?.changeRequest)
        let task = try await h.engine.createFixAllTask(key)
        let numbered = task.numberedThreads
        #expect(numbered.count > 1)
        let pasted = numbered.map { "Reply \($0.number): Pasted answer \($0.number)." }.joined(separator: "\n")
        let answer = PastedAgentAnswer.split(pasted)
        #expect(answer.replies.map(\.number) == numbered.map(\.number))
        let replies = zip(numbered, answer.replies).map { ThreadReplyProposal(thread: $0.thread, outcome: $1.outcome, reply: $1.text) }
        try await h.engine.submitOwnerResult(task.id, reply: nil, threadReplies: replies)
        try await h.engine.setWritesEnabled(Self.account(kind), true)
        #expect(h.scenario.providerWrites(kind).isEmpty)
        #expect(try await Self.postAllReplies(h, task) == .done)
        let sent = h.scenario.providerWrites(kind).map { String(decoding: $0.body ?? Data(), as: UTF8.self) }
        #expect(sent.count == numbered.count)
        for entry in numbered { #expect(sent.filter { $0.contains("Pasted answer \(entry.number).") }.count == 1) }
        await h.runtime.stop()
    }

    /// A head that moves between the preview and the click still stops the write, and costs nothing: the agent's
    /// replies stay ready, and a new preview posts them.
    @Test("a push after the preview stops the reply, then it can be posted again", arguments: ProviderKind.allCases)
    func pushAfterPreview(_ kind: ProviderKind) async throws {
        let h = try await DemoHarness.start(ipc: true)
        defer { h.home.remove() }
        let task = try await Self.finishedTask(h, kind)
        try await Self.applyPatch(h, task)
        let preview = try await h.engine.previewAction(task.id, .postReply, thread: task.coveredThreads[0])
        _ = try h.scenario.simulateForcePush(kind)
        let outcome = try await h.engine.perform(previewID: preview.id, approval: PreviewApproval(fingerprint: preview.fingerprint))
        guard case .blocked(let reason) = outcome else { Issue.record("expected blocked, got \(outcome)"); return }
        #expect(reason.contains("head moved"))
        #expect(h.scenario.providerWrites(kind).isEmpty)
        #expect(try await h.engine.taskDetail(task.id).task.state == .readyForReview)
        #expect(try await Self.postAllReplies(h, task) == .done)
        await h.runtime.stop()
    }

    /// The natural order: apply the patch, push it yourself, then post the replies before the next sync.
    @Test("replies go out after the owner pushed the fix", arguments: ProviderKind.allCases)
    func repliesAfterPush(_ kind: ProviderKind) async throws {
        let h = try await DemoHarness.start(ipc: true)
        defer { h.home.remove() }
        let task = try await Self.finishedTask(h, kind)
        try await Self.applyPatch(h, task)
        _ = try h.scenario.simulateForcePush(kind)
        #expect(try await Self.postAllReplies(h, task) == .done)
        #expect(h.scenario.providerWrites(kind).count == task.coveredThreads.count)
        await h.runtime.stop()
    }
}
