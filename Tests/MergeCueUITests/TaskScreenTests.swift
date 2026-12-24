import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// The way back between screens and the split view beside a task (D135), and the editable reply (D136).
@MainActor
struct TaskScreenTests {
    private func ready(_ model: AppModel) throws -> TaskRecord {
        try #require(model.state.tasks.first { $0.state == .readyForReview && $0.task.proposedReply != nil && $0.task.origin.thread != nil })
    }

    @Test func backReturnsToTheScreenAndSelectionThatLedHere() async throws {
        let model = await makeModel()
        model.showScreen(.inbox)
        #expect(!model.canGoBack)
        let item = try #require(model.selectedAttentionID ?? model.state.attention.first?.id)
        model.selectedAttentionID = item
        let task = try ready(model)
        model.showTask(task.id)
        #expect(model.screen == .tasks && model.backTitle == "Back to Inbox")
        model.showSettings(.agents)
        #expect(model.backTitle == "Back to the task")
        model.goBack()
        #expect(model.screen == .tasks && model.selectedTaskID == task.id)
        model.goBack()
        #expect(model.screen == .inbox && model.selectedAttentionID == item && !model.canGoBack)
    }

    @Test func backFromATaskOpenedInTheListReturnsToTheList() async throws {
        let model = await makeModel()
        model.showScreen(.tasks)
        model.selectedTaskID = nil
        model.showTask(try ready(model).id)
        #expect(model.canGoBack)
        model.goBack()
        #expect(model.screen == .tasks && model.selectedTaskID == nil)
        // Without a remembered place the chevron still leads to the list.
        model.selectedTaskID = try ready(model).id
        model.goBack()
        #expect(model.selectedTaskID == nil)
    }

    @Test func choosingAScreenStartsOverAndShowingTheSameOneKeepsTheWayBack() async throws {
        let model = await makeModel()
        model.showScreen(.inbox)
        model.showSettings(.accounts)
        model.showScreen(.settings)
        #expect(model.canGoBack)
        model.showScreen(.reviews)
        #expect(!model.canGoBack)
    }

    @Test func aTaskThatIsGoneIsSkipped() async throws {
        let model = await makeModel()
        model.showScreen(.inbox)
        let task = try ready(model)
        model.showTask(task.id)
        model.showSettings(.agents)
        model.screenHistory[model.screenHistory.count - 1].taskID = try #require(TaskID(rawValue: "mc_g0ne00"))
        #expect(model.backTitle == "Back to Inbox")
        model.goBack()
        #expect(model.screen == .inbox)
    }

    @Test func theTopIconsOpenASplitViewAndKeepTheTask() async throws {
        let model = await makeModel()
        let task = try ready(model)
        model.showTask(task.id)
        model.toggleTaskPanel(.changeRequest, for: task)
        #expect(model.screen == .tasks && model.selectedTaskID == task.id && model.openTaskPanel == .changeRequest)
        #expect(model.detailFocusRequest?.changeRequestID == task.task.origin.changeRequest.id)
        model.toggleTaskPanel(.activity, for: task)
        #expect(model.openTaskPanel == .activity)
        // ⌘W closes the split view first; the other task doesn't inherit it.
        #expect(model.closeCurrentDetail() && model.openTaskPanel == nil)
        model.toggleTaskPanel(.activity, for: task)
        let other = try #require(model.state.tasks.first { $0.id != task.id })
        model.showTask(other.id)
        #expect(model.openTaskPanel == nil)
    }

    @Test func theSplitViewAlwaysLeavesTheTaskItsRoom() {
        // The 12 pt line counts, and both sides grow with the text (D149).
        let layout = SplitLayout(total: 1_100, columns: SplitColumn.task(panel: true, total: 1_100, textScale: 1))
        #expect(layout.range(line: 1, controlsLeading: false) == 360...608)
        #expect(layout.widths == [626, 462])
        for size in TextSizePreference.allCases {
            // The smallest window, beside the icon sidebar.
            let columns = SplitColumn.task(panel: true, total: 988, textScale: Theme.textScale(for: size.dynamicTypeSize))
            #expect(SplitLayout(total: 988, columns: columns).shows(0), "\(size)")
        }
    }

    @Test func whatTheOwnerTypedIsWhatThePreviewShows() async throws {
        let model = await makeModel()
        let task = try ready(model)
        let original = try #require(task.task.proposedReply)
        #expect(model.canEditReply(task, thread: nil) && model.agentReply(task, thread: nil) == nil)
        model.editReply(task, thread: nil, text: "My own words.")
        #expect(model.replyText(task, thread: nil) == "My own words.")
        // No waiting for the pending save: asking for the preview saves first.
        await model.send(.requestActionPreview(task.id, .postReply))
        #expect(model.pendingPreview?.body == "My own words.")
        let saved = try #require(model.task(task.id))
        #expect(saved.task.proposedReply == "My own words.")
        #expect(model.agentReply(saved, thread: nil) == original)
        await model.finishReply(task.id, thread: nil)
        #expect(model.replyDrafts.isEmpty)
    }

    @Test func anEmptiedReplyIsNeverPostedWithItsOldWords() async throws {
        let model = await makeModel()
        let task = try ready(model)
        model.editReply(task, thread: nil, text: "  ")
        #expect(model.replyIsBlank(task))
        await model.send(.requestActionPreview(task.id, .postReply))
        #expect(model.pendingPreview == nil)
        // Leaving the field brings the reply back.
        await model.finishReply(task.id, thread: nil)
        #expect(model.replyText(task, thread: nil) == task.task.proposedReply)
    }
}
