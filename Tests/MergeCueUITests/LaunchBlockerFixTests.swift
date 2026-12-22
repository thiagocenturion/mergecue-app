import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// B5 (one "needs you" number), B6 (no whole-list focus ring) and B9 (test logs read honestly).
@Suite("Launch blockers B5, B6, B9")
@MainActor
struct LaunchBlockerFixTests {
    // MARK: B5

    @Test func sidebarHeadlineTileAndMenuBarShareOneCount() async {
        let model = await makeModel()
        let count = model.needsYou
        #expect(count.total == model.sections.count(.needsYou))
        #expect(model.needsYouCount == count.total)
        #expect(model.menuBarAccessibilityLabel.contains("\(count.total) need"))
        // The headline uses the same number.
        #expect(Presentation.attentionSubtitle(count: model.needsYouCount).contains("\(count.total)") || count.total == 0)
    }

    @Test func tileSaysWhenTasksArePartOfTheNumber() {
        #expect(NeedsYouCount(conversations: 5, tasks: 0).tileNote == nil)
        #expect(NeedsYouCount(conversations: 5, tasks: 1).tileNote == "Includes 1 task")
        #expect(NeedsYouCount(conversations: 5, tasks: 2).tileNote == "Includes 2 tasks")
        #expect(NeedsYouCount(conversations: 5, tasks: 2).total == 7)
    }

    @Test func countSplitsConversationsAndTasks() async {
        let model = await makeModel()
        let rows = model.sections.needsYou
        let tasks = rows.filter { if case .task = $0.source { true } else { false } }.count
        #expect(model.needsYou.tasks == tasks)
        #expect(model.needsYou.conversations == rows.count - tasks)
    }

    // MARK: B6

    @Test func onlyKeyboardFocusWithoutSelectionSelectsTheFirstRow() {
        #expect(KeyboardFocusPolicy.selectsFirstRow(gainedFocus: true, hasSelection: false, fromKeyboard: true))
        #expect(!KeyboardFocusPolicy.selectsFirstRow(gainedFocus: true, hasSelection: false, fromKeyboard: false))
        #expect(!KeyboardFocusPolicy.selectsFirstRow(gainedFocus: true, hasSelection: true, fromKeyboard: true))
        #expect(!KeyboardFocusPolicy.selectsFirstRow(gainedFocus: false, hasSelection: false, fromKeyboard: true))
    }

    // MARK: B9

    @Test func zeroFailureCountsAreNotFailures() {
        #expect(!LogLineClassifier.isFailure("Executed 48 tests, with 0 failures (0 unexpected) in 1.204 (1.236) seconds"))
        #expect(!LogLineClassifier.isFailure("Test Suite 'All tests' passed at 2026-12-21. Executed 12 tests, with 0 failures"))
        #expect(!LogLineClassifier.isFailure("failures: 0, errors: 0"))
        #expect(!LogLineClassifier.isFailure("0 errors, 0 warnings"))
        #expect(!LogLineClassifier.isFailure("✔ Test run with 48 tests in 3 suites passed after 0.4 seconds."))
        #expect(!LogLineClassifier.isFailure("Build complete!"))
        #expect(!LogLineClassifier.isFailure("100% tests passed, 0 tests failed out of 12"))
        #expect(!LogLineClassifier.isFailure("# fail 0"))
        #expect(!LogLineClassifier.isFailure("ℹ fail 0"))
        #expect(!LogLineClassifier.isFailure("0 test failures"))
        #expect(!LogLineClassifier.isFailure("No errors found"))
        #expect(!LogLineClassifier.isFailure("✓ src/errors.test.ts (4 tests) 12ms"))
    }

    @Test func nonZeroCountsAndFailureMarkersAre() {
        #expect(LogLineClassifier.isFailure("Executed 48 tests, with 2 failures (0 unexpected)"))
        #expect(LogLineClassifier.isFailure("failed: 1"))
        #expect(LogLineClassifier.isFailure("# fail 2"))
        #expect(LogLineClassifier.isFailure("92% tests passed, 1 tests failed out of 12"))
        #expect(LogLineClassifier.isFailure("npm error code 0"))
        #expect(LogLineClassifier.isFailure("Test Case '-[RetryTests testBackoff]' failed (0.002 seconds)."))
        #expect(LogLineClassifier.isFailure("error: cannot find 'x' in scope"))
        #expect(LogLineClassifier.isFailure("✘ Test backoff() recorded an issue"))
        #expect(LogLineClassifier.isFailure("Fatal error: Index out of range"))
        #expect(LogLineClassifier.isFailure("Executed 3 tests, with 0 failures and 1 error"))
    }

    @Test func logsAreLabeledByWhoProducedThem() {
        #expect(LogSource.ci.title == "CI output (untrusted)")
        #expect(LogSource.agentTests.title.contains("reported by the agent"))
        #expect(!LogSource.agentTests.title.contains("CI"))
        #expect(!LogSource.localTests.title.contains("CI"))
    }
}
