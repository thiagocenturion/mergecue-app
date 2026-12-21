import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// The `marketing` preview variant (website clips): loads, stays labeled as preview data, and reads like a real,
/// current team: no em dash, no placeholder people, nothing older than a day.
@Suite("Marketing preview variant")
struct MarketingPreviewTests {
    /// The variant's state plus every frame of every story.
    static func allFrames() -> [AppState] {
        var frames = [previewState(.marketing)]
        let stories: [(MarketingStage, inout AppState, Date) -> Void] = [
            MergeCuePreview.marketingFixReview, MergeCuePreview.marketingFixCI,
            MergeCuePreview.marketingAnswerQuestion, MergeCuePreview.marketingFixAll,
        ]
        for story in stories {
            for stage in MarketingStage.allCases {
                var state = previewState(.marketing)
                story(stage, &state, testNow)
                frames.append(state)
            }
        }
        return frames
    }

    static func dates(in value: Any, into dates: inout [Date]) {
        if let date = value as? Date {
            dates.append(date)
            return
        }
        if value is String || value is URL { return }
        for child in Mirror(reflecting: value).children { Self.dates(in: child.value, into: &dates) }
    }

    @MainActor @Test func loadsWithThreeProvidersAndEveryStory() async {
        let state = previewState(.marketing)
        #expect(Set(state.accounts.map(\.kind)) == [.github, .gitlab, .bitbucketCloud])
        #expect(state.accounts.allSatisfy { $0.account.isDemo && $0.account.writesEnabled })
        #expect(state.changeRequests.count == 7)
        #expect(Set(state.attention.map(\.providerKind)) == [.github, .gitlab, .bitbucketCloud])
        #expect(state.tasks.map(\.task.state).sorted { $0.rawValue < $1.rawValue } == [.readyForReview, .working])
        #expect(!PreviewBackend.logExcerpts(variant: .marketing, now: testNow).isEmpty)
        let model = await makeModel(.marketing)
        #expect(model.mode == .preview)
        #expect(model.userFirstName == "Sofia")
    }

    @Test func everyStageBuildsItsTask() {
        for stage in MarketingStage.allCases {
            var state = previewState(.marketing)
            MergeCuePreview.marketingFixAll(stage, &state, now: testNow)
            let task = state.tasks.first { $0.task.coversAllFeedback }
            #expect(task?.task.state == [.handoff: .waitingForAgent, .working: .working, .ready: .readyForReview, .done: .done][stage])
            #expect(task?.task.coveredThreads.count == 4)
        }
        var state = previewState(.marketing)
        MergeCuePreview.marketingAnswerQuestion(.done, &state, now: testNow)
        #expect(state.attention.contains { $0.reason == .reviewerQuestion && $0.disposition == .resolved })
    }

    @Test func noEmDashAndNoPlaceholderPeople() {
        for state in Self.allFrames() {
            let text = String(reflecting: state)
            #expect(!text.contains("\u{2014}"))
            for placeholder in ["Mona", "mona-dev", "Alice", "acme"] {
                #expect(!text.contains(placeholder), "Marketing data mentions \(placeholder)")
            }
        }
        let logs = PreviewBackend.logExcerpts(variant: .marketing, now: testNow).values.map(\.text).joined()
        #expect(!logs.contains("\u{2014}"))
    }

    @Test func everyTimeIsWithinTheLastDay() {
        for var state in Self.allFrames() {
            state.rules = []  // Built-in rule templates carry a fixed template date, never shown as a relative time.
            var dates: [Date] = []
            Self.dates(in: state, into: &dates)
            #expect(!dates.isEmpty)
            let stale = dates.filter { testNow.timeIntervalSince($0) > 86_400 }
            #expect(stale.isEmpty, "Dates older than a day: \(stale)")
        }
    }
}
