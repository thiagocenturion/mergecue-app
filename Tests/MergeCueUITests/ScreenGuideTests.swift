import AppKit
import AVFoundation
import Foundation
import MergeCueCore
import Testing
@testable import MergeCueUI

/// Screen guides (D132): the first visit shows a screen's use cases once, and never gets in the way.
@MainActor
@Suite struct ScreenGuideTests {
    private func guided(_ variant: PreviewVariant = .standard, preferences: PreferenceStore = .inMemory()) async -> AppModel {
        let recorder = EnvironmentRecorder()
        recorder.preferences = preferences
        let model = await makeModel(variant, recorder: recorder)
        model.offersScreenGuides = true
        return model
    }

    @Test("Opening a screen the first time shows its guide; the second time it doesn't")
    func oncePerScreen() async {
        let model = await guided()
        model.showScreen(.reviews)
        #expect(model.screenGuide?.screen == .reviews)
        model.closeScreenGuide()
        model.showScreen(.changeRequests)
        #expect(model.screenGuide?.screen == .changeRequests)
        model.closeScreenGuide()
        model.showScreen(.reviews)
        #expect(model.screenGuide == nil)
    }

    @Test("What was shown is remembered after a restart, even when the guide was still open")
    func remembered() async {
        let preferences = PreferenceStore.inMemory()
        let first = await guided(preferences: preferences)
        first.showScreen(.reviews)
        let second = await guided(preferences: preferences)
        #expect(second.seenScreenGuides == [.reviews])
        second.showScreen(.reviews)
        #expect(second.screenGuide == nil)
        second.showScreen(.settings)
        #expect(second.screenGuide?.screen == .settings)
    }

    @Test("Opened from the disk image, the move-to-Applications notice isn't covered")
    func afterMovingToApplications() async {
        let model = await guided()
        model.installLocation = .diskImage
        model.showScreen(.inbox)
        #expect(model.screenGuide == nil && model.seenScreenGuides.isEmpty)
        model.installLocation = .installed
        model.showScreen(.inbox)
        #expect(model.screenGuide?.screen == .inbox)
    }

    @Test("Going to one item never shows a guide, and the screen's guide still comes on a plain visit")
    func neverOnTheWayToAnItem() async throws {
        let model = await guided()
        let item = try #require(model.state.attention.first { $0.disposition == .open })
        model.showAttention(item.id)
        #expect(model.screenGuide == nil)
        model.showChangeRequest(item.changeRequest)
        #expect(model.screenGuide == nil)
        model.openNotification(changeRequestID: nil, attentionIDs: [])
        #expect(model.screen == .inbox && model.screenGuide == nil)
        model.searchInbox()
        #expect(model.screenGuide == nil)
        let task = try #require(model.state.tasks.first)
        model.showTask(task.id)
        #expect(model.screenGuide == nil)
        model.showScreen(.tasks)
        #expect(model.screenGuide == nil, "a task is open")
        #expect(model.seenScreenGuides.isEmpty)
        model.selectedTaskID = nil
        model.showScreen(.tasks)
        #expect(model.screenGuide?.screen == .tasks)
    }

    @Test("A clicked notification closes an open guide")
    func notificationWins() async {
        let model = await guided()
        model.showScreen(.inbox)
        #expect(model.screenGuide != nil)
        model.openNotification(changeRequestID: nil, attentionIDs: [])
        #expect(model.screenGuide == nil)
    }

    @Test("Never over the setup assistant; the Inbox guide follows it")
    func afterOnboarding() async {
        let model = await guided()
        model.showOnboarding()
        model.offerScreenGuide()
        #expect(model.screenGuide == nil)
        model.finishOnboarding(openInbox: true)
        #expect(model.screenGuide?.screen == .inbox)
        #expect(!model.needsNotificationAsk, "macOS asks about notifications after the guide is closed")
    }

    @Test("The ? button opens a guide again")
    func reopen() async {
        let model = await guided()
        model.showScreen(.inbox)
        model.closeScreenGuide()
        model.showScreenGuide()
        #expect(model.screenGuide?.screen == .inbox)
    }

    @Test("Off unless the app turns it on, so nothing else ever gets a guide by surprise")
    func offByDefault() async {
        let model = await makeModel()
        model.showScreen(.reviews)
        #expect(model.screenGuide == nil)
    }

    @Test("Without AI there is no guide for Tasks or Rules, and none mentions an agent")
    func withoutAI() {
        #expect(ScreenGuide.make(for: .tasks, mode: .noAI) == nil)
        #expect(ScreenGuide.make(for: .rules, mode: .noAI) == nil)
        for screen in MainScreen.allCases {
            for item in ScreenGuide.make(for: screen, mode: .noAI)?.cases ?? [] {
                #expect(!item.text.contains("agent") && !item.text.contains("AI"), "\(item.clip)")
            }
        }
    }

    @Test("Short, unique use cases with a bundled video and still in light and dark", arguments: GuideMode.allCases)
    func content(mode: GuideMode) throws {
        for screen in MainScreen.allCases {
            guard let guide = ScreenGuide.make(for: screen, mode: mode) else { continue }
            #expect((1...4).contains(guide.cases.count))
            #expect(Set(guide.cases.map(\.id)).count == guide.cases.count)
            for item in guide.cases {
                #expect(item.text.count <= 200, "\(item.clip): \(item.text.count)")
                #expect(!(guide.headline + item.title + item.text).contains("\u{2014}"), "no em dash")
                for dark in [false, true] {
                    #expect(GuideMedia.still(item.clip, dark: dark) != nil, "\(item.clip)")
                    #expect(GuideMedia.video(item.clip, dark: dark) != nil, "\(item.clip)")
                }
            }
        }
    }

    @Test("The stills are in color (an encoding mistake once made every clip gray)", arguments: ["needs-you", "handoff", "patch", "rule"])
    func inColor(clip: String) throws {
        let still = try #require(GuideMedia.still(clip, dark: false)?.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        var strongest: CGFloat = 0
        for x in stride(from: 0, to: still.pixelsWide, by: 6) {
            for y in stride(from: 0, to: still.pixelsHigh, by: 6) {
                guard let color = still.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                strongest = max(strongest, color.saturationComponent)
            }
        }
        #expect(strongest > 0.4)
    }

    @Test("The videos play in the app: a square HEVC picture and no sound")
    func playable() async throws {
        let url = try #require(GuideMedia.video("approve", dark: false))
        let asset = AVURLAsset(url: url)
        #expect(try await asset.load(.isPlayable))
        #expect(try await asset.loadTracks(withMediaType: .audio).isEmpty)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        #expect(try await track.load(.naturalSize) == CGSize(width: 1_080, height: 1_080))
    }
}
