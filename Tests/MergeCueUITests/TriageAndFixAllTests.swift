import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// N2 (single-key triage) and "Fix all feedback" (D99) through the preview backend.
@Suite("Triage keys and Fix all feedback")
@MainActor
struct TriageAndFixAllTests {
    // MARK: Keys

    @Test func lettersMapToCommandsAndEverythingElseIsIgnored() {
        #expect(TriageCommand(character: "e") == .done)
        #expect(TriageCommand(character: "E") == .done)
        #expect(TriageCommand(character: "s") == .snooze)
        #expect(TriageCommand(character: "u") == .toggleRead)
        #expect(TriageCommand(character: "f") == .fixWithAI)
        #expect(TriageCommand(character: "o") == .openOnProvider)
        #expect(TriageCommand(character: "j") == .next)
        #expect(TriageCommand(character: "k") == .previous)
        #expect(TriageCommand(character: "?") == .cheatSheet)
        #expect(TriageCommand(character: "x") == nil)
        #expect(TriageCommand(character: "") == nil)
    }

    @Test func keysNeverComeFromTextFieldsOrShortcuts() {
        #expect(TriageKeyFilter.accepts(commandOrControlOrOption: false, textFieldHasFocus: false))
        #expect(!TriageKeyFilter.accepts(commandOrControlOrOption: false, textFieldHasFocus: true))
        #expect(!TriageKeyFilter.accepts(commandOrControlOrOption: true, textFieldHasFocus: false))
    }

    @Test func cheatSheetHidesFixWithAIWhenAIIsOff() {
        #expect(TriageCommand.cheatSheet(showsAI: true).contains(.fixWithAI))
        #expect(!TriageCommand.cheatSheet(showsAI: false).contains(.fixWithAI))
        #expect(!TriageCommand.voiceOverActions(showsAI: false).contains(.fixWithAI))
        #expect(TriageCommand.cheatSheet(showsAI: true).allSatisfy { !$0.title.contains("\u{2014}") && !$0.detail.contains("\u{2014}") })
    }

    @Test func snoozePresets() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Lisbon"))
        // Wednesday 2026-12-16 13:45.
        let wednesday = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 13, minute: 45)))
        #expect(SnoozePreset.oneHour.date(after: wednesday, calendar: calendar) == wednesday.addingTimeInterval(3_600))
        let tomorrow = SnoozePreset.tomorrowMorning.date(after: wednesday, calendar: calendar)
        #expect(calendar.dateComponents([.day, .hour, .minute], from: tomorrow) == DateComponents(day: 17, hour: 9, minute: 0))
        let monday = SnoozePreset.mondayMorning.date(after: wednesday, calendar: calendar)
        #expect(calendar.dateComponents([.weekday, .day, .hour], from: monday) == DateComponents(day: 21, hour: 9, weekday: 2))
        // On a Monday, "Monday 9:00" is next week's.
        let onMonday = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 8)))
        #expect(calendar.component(.day, from: SnoozePreset.mondayMorning.date(after: onMonday, calendar: calendar)) == 28)
    }

    // MARK: Inbox triage

    @Test func doneReadAndSnoozeActOnTheSelectedConversation() async throws {
        let model = await makeModel()
        let item = try #require(model.state.attention.first { $0.isActionable(now: testNow) && $0.isUnread })
        model.selectedAttentionID = item.id
        let target = try #require(model.inboxTriageTarget)

        #expect(model.handlesTriage(.toggleRead, on: target))
        await model.triage(.toggleRead, on: target, surface: .window)
        #expect(!model.conversationIsUnread(try #require(model.attentionItem(item.id))))

        await model.triage(.snooze, on: target, surface: .window)
        #expect(model.snoozeRequest?.surface == .window)
        await model.applySnooze(.tomorrowMorning)
        #expect(model.snoozeRequest == nil)
        guard case .snoozed = try #require(model.attentionItem(item.id)).disposition else {
            Issue.record("expected a snooze")
            return
        }

        let other = try #require(model.state.attention.first { $0.isActionable(now: testNow) && $0.id != item.id })
        await model.triage(.done, on: .attention(other.id), surface: .window)
        #expect(try #require(model.attentionItem(other.id)).disposition == .acknowledged)
    }

    @Test func openOnProviderAndCheatSheet() async throws {
        let recorder = EnvironmentRecorder()
        let model = await makeModel(recorder: recorder)
        let item = try #require(model.state.attention.first { model.providerURL(for: $0) != nil })
        #expect(model.handlesTriage(.openOnProvider, on: .attention(item.id)))
        // The preview's links are synthetic, so the backend answers with a banner instead of opening them.
        let handled = await model.triage(.openOnProvider, on: .attention(item.id), surface: .window)
        #expect(handled)
        #expect(!recorder.opened.isEmpty || !model.banners.isEmpty)

        #expect(model.handleTriageKey(.cheatSheet, on: nil, surface: .popover))
        #expect(model.handlesTriage(.cheatSheet, on: nil))
        await model.triage(.cheatSheet, on: nil, surface: .popover)
        #expect(model.triageCheatSheet == .popover)
        // Nothing selected: keys other than `?` are not swallowed.
        #expect(!model.handleTriageKey(.done, on: nil, surface: .window))
    }

    @Test func popoverRowsAreTriageTargets() async throws {
        let model = await makeModel()
        model.movePopoverSelection(by: 1)
        let target = try #require(model.popoverTriageTarget)
        if case .attention(let id) = target {
            #expect(model.popoverRows.first?.attentionID == id)
        }
    }

    // MARK: Fix all feedback

    /// Fix all with everything left checked.
    private func fixAll(_ model: AppModel, _ key: ChangeRequestKey) async {
        await model.fixAllFeedback(key)
        if model.feedbackSelection != nil { await model.startSelectedFeedback() }
    }

    @Test func fixAllListsTheFeedbackAndStartsWithWhatStaysChecked() async throws {
        let model = await makeModel()
        await (try #require(model.backend as? PreviewBackend)).editState { MergeCuePreview.addReviewThreads(&$0, now: testNow) }
        await model.reload()
        let own = try fixAllCandidate(model)
        await model.fixAllFeedback(own.key)
        let selection = try #require(model.feedbackSelection)
        #expect(model.state.tasks.allSatisfy { !$0.task.coversAllFeedback }, "nothing starts before you confirm")
        #expect(selection.selected == Set(selection.available.filter { !$0.isOutdated }.map(\.id)))
        let keep = try #require(selection.rows.first { !$0.isCheck && $0.task == nil })
        let before = Set(model.state.tasks.map(\.id))
        model.feedbackSelection?.selected = [keep.id]
        #expect(model.feedbackSelection?.actionTitle == "Fix 1 Comment")
        await model.startSelectedFeedback()
        #expect(model.feedbackSelection == nil)
        let created = try #require(model.state.tasks.first { !before.contains($0.id) })
        #expect(created.task.coveredItemCount == 1)
        #expect(!created.task.coversAllFeedback)
        #expect(model.selectedTaskID == created.id)
        // Its comment can't be chosen twice.
        await model.fixAllFeedback(own.key)
        #expect(model.feedbackSelection?.rows.first { $0.id == keep.id }?.task == created.id)
    }

    @Test func aFailedApprovalIsNotShownAsDone() throws {
        let key = ChangeRequestKey(repo: RepoKey(account: AccountKey(kind: .github, host: "github.com", remoteUserID: "1"), remoteRepoID: "r"), remoteID: "7", number: 7)
        let ref = ChangeRequestRef(kind: .github, host: "github.com", repoFullPath: "acme/api", number: 7)
        let id = TaskID.generate(avoiding: [])
        var task = MCTask(id: id, type: .fixReview, createdAt: testNow,
                          origin: TaskOrigin(changeRequest: key, changeRequestRef: ref, title: "T", webURL: URL(string: "https://github.com/acme/api/pull/7")!),
                          trigger: TaskTriggerSnapshot(capturedAt: testNow, sourceBranch: "f", targetBranch: "main", quoted: []))
        task.approvals = [ApprovalRecord(id: "a", taskID: id, action: .applyPatch, decision: .approved, decidedAt: testNow, previewFingerprint: "f")]
        func activity(_ kind: ActivityKind, _ data: [String: String] = [:]) -> TaskActivity {
            TaskActivity(id: UUID().uuidString, taskID: id, at: testNow, actor: .system, kind: kind, message: "", data: data)
        }
        var record = TaskRecord(task: task, activities: [activity(.resultSubmitted), activity(.approved), activity(.actionFailed)])
        #expect(record.performedActions.isEmpty)
        record.activities.append(activity(.actionSucceeded, ["performed_action": "apply_patch"]))
        #expect(record.performedActions == [.applyPatch])
        record.activities.append(activity(.resultSubmitted))
        #expect(record.performedActions.isEmpty, "a new result starts over")
    }

    /// Your own open pull request in the preview with two or more pieces of open feedback.
    private func fixAllCandidate(_ model: AppModel) throws -> ChangeRequestSnapshot {
        try #require(model.state.changeRequests.first { model.fixAllFeedbackOffer($0.key) != nil })
    }

    @Test func offeredOnlyOnYourOwnOpenPullRequestsWithFeedback() async throws {
        let model = await makeModel()
        let own = try fixAllCandidate(model)
        let summary = try #require(model.fixAllFeedbackSummary(own.key))
        #expect(summary.total >= 2)
        #expect(summary.buttonTitle == "Fix all feedback (\(summary.total))")
        for other in model.state.changeRequests where !own.summary.involvement.contains(.authored) && other.key != own.key {
            if !other.summary.involvement.contains(.authored) { #expect(model.fixAllFeedbackSummary(other.key) == nil) }
        }
        let gated = await makeModel()
        gated.fixAllFeedbackGate = { false }
        #expect(!gated.canUseFixAllFeedback)
        await gated.fixAllFeedback(own.key)
        #expect(gated.state.tasks.allSatisfy { !$0.task.coversAllFeedback })
        #expect(gated.banners.contains { $0.message.contains("Pro") })
    }

    @Test func oneTaskCoversEveryThreadAndCheckAndOpensItsHandoff() async throws {
        let model = await makeModel()
        let own = try fixAllCandidate(model)
        let expected = try #require(model.fixAllFeedbackSummary(own.key))
        await fixAll(model, own.key)
        let record = try #require(model.state.tasks.first { $0.task.coversAllFeedback })
        #expect(model.screen == .tasks)
        #expect(model.selectedTaskID == record.id)
        #expect(record.task.coveredThreads.count + ([record.task.origin.check] + record.task.attachments.map(\.check)).compactMap(\.self).count <= expected.total)
        #expect(record.task.state == .waitingForAgent)
        // Asking again opens the same task.
        #expect(model.fixAllFeedbackSummary(own.key)?.activeTask == record.id)
        await fixAll(model, own.key)
        #expect(model.state.tasks.filter(\.task.coversAllFeedback).count == 1)
    }

    /// A Fix all task on the preview's own pull request with the agent's result: one reply on its thread.
    private func readyFixAll(_ model: AppModel, outcome: ThreadReplyOutcome = .addressed) async throws -> TaskRecord {
        let own = try fixAllCandidate(model)
        await fixAll(model, own.key)
        let record = try #require(model.state.tasks.first { $0.task.coversAllFeedback })
        let thread = try #require(record.task.coveredThreads.first)
        // The write policy is part of the gate: posting needs writes on for the account.
        await model.send(.setWritesEnabled(own.key.account, true))
        let backend = try #require(model.backend as? PreviewBackend)
        await backend.simulateFixAllResult(record.id, replies: [ThreadReplyProposal(thread: thread, outcome: outcome, reply: "Fixed in the latest commit.")])
        await model.reload()
        return try #require(model.task(record.id))
    }

    @Test func oneSheetPostsCheckedRepliesThroughTheGate() async throws {
        let model = await makeModel()
        let record = try await readyFixAll(model)
        await model.openReplyBatch(record.id)
        let batch = try #require(model.replyBatch)
        #expect(batch.entries.count == record.task.coveredThreads.count)
        #expect(batch.entries[0].reply == "Fixed in the latest commit.")
        #expect(batch.includedCount == 1)

        await model.postReplyBatch()
        let finished = try #require(model.replyBatch)
        #expect(finished.phase == .finished)
        #expect(finished.stopReason == nil)
        guard case .posted = finished.entries[0].status else { Issue.record("the reply should post"); return }
        let stored = try #require(model.task(record.id))
        #expect(stored.task.approvals.filter { $0.decision == .approved }.map(\.action) == [.postReply])
        #expect(stored.task.state == .done)
    }

    @Test func repliesTheGateRefusesStartUncheckedWithTheReason() async throws {
        let model = await makeModel()
        let record = try await readyFixAll(model)
        await model.send(.setWritesEnabled(record.task.origin.account, false))
        await model.openReplyBatch(record.id)
        let entry = try #require(model.replyBatch?.entries.first)
        #expect(entry.blockedReason?.contains("writes are off") == true || entry.blockedReason?.contains("Remote writes") == true)
        #expect(!entry.isIncluded)
        #expect(model.replyBatch?.includedCount == 0)
    }

    @Test func uncheckedRepliesAreDeclinedNotPosted() async throws {
        let model = await makeModel()
        let record = try await readyFixAll(model, outcome: .needsHuman)
        await model.openReplyBatch(record.id)
        #expect(model.replyBatch?.entries.first?.isIncluded == false, "needs_human replies start unchecked")
        #expect(model.replyBatch?.includedCount == 0)
        await model.postReplyBatch()
        #expect(model.replyBatch?.entries.first?.status == .declined)
        let stored = try #require(model.task(record.id))
        #expect(stored.task.approvals.map(\.decision) == [.rejected])
        #expect(stored.task.state == .readyForReview)
    }

    @Test func replyBatchStartsFromTheTaskThreads() throws {
        let key = ChangeRequestKey(repo: RepoKey(account: AccountKey(kind: .github, host: "github.com", remoteUserID: "1"), remoteRepoID: "r"),
                                   remoteID: "7", number: 7)
        let a = ThreadKey(changeRequest: key, remoteID: "A", kind: .diffThread)
        let b = ThreadKey(changeRequest: key, remoteID: "B", kind: .diffThread)
        let ref = ChangeRequestRef(kind: .github, host: "github.com", repoFullPath: "acme/api", number: 7)
        var task = MCTask(id: TaskID.generate(avoiding: []), type: .fixReview, createdAt: testNow,
                          origin: TaskOrigin(changeRequest: key, changeRequestRef: ref, title: "T", webURL: URL(string: "https://github.com/acme/api/pull/7")!, thread: a),
                          trigger: TaskTriggerSnapshot(capturedAt: testNow, sourceBranch: "f", targetBranch: "main", quoted: []),
                          attachments: [TaskAttachment(attentionItemID: "x", thread: b, attachedAt: testNow)], coversAllFeedback: true)
        task.threadReplies = [ThreadReplyProposal(thread: b, outcome: .declined, reply: "No.", reason: "Out of scope")]
        let batch = ReplyBatch.make(TaskRecord(task: task), snapshot: nil)
        #expect(batch.entries.map(\.thread) == [a, b])
        #expect(batch.entries[0].reply == nil)
        #expect(!batch.entries[0].isIncluded)
        #expect(batch.entries[1].isIncluded)
        #expect(batch.entries[1].reason == "Out of scope")

        // Without MCP, the prompt asks for one numbered reply per comment, and the sheet reads them back.
        let note = AgentPrompts.replyNote(task)
        #expect(note.contains("items 1 and 2") && note.contains("Reply 1: ") && note.contains("Reply 2 (declined): "))
        #expect(PastedAgentAnswer.split(note).replies.map(\.number) == task.numberedThreads.map(\.number))

        // A reply posted before the sheet was closed is shown as posted and not offered again.
        let posted = TaskActivity(id: "p", taskID: task.id, at: testNow, actor: .system, kind: .actionSucceeded, message: "", data: ["performed_target": "post_reply:\(b.id)"])
        let reopened = ReplyBatch.make(TaskRecord(task: task, activities: [posted]), snapshot: nil)
        #expect(reopened.entries[1].status == .posted("Posted"))
        #expect(!reopened.entries[1].canPost && reopened.includedCount == 0)
    }
}
