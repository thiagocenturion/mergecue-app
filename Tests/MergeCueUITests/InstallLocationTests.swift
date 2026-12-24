import AgentHandoff
import Foundation
import Testing
@testable import MergeCueUI

/// Running from the disk image or a translocated copy (bundle audit F2, D123).
@Suite("Install location")
@MainActor
struct InstallLocationTests {
    @Test func locationFollowsTheBundlePath() {
        #expect(InstallLocation.of(bundleURL: URL(filePath: "/Applications/MergeCue.app")) == .installed)
        #expect(InstallLocation.of(bundleURL: URL(filePath: "/Users/me/Applications/MergeCue.app")) == .installed)
        #expect(InstallLocation.of(bundleURL: URL(filePath: "/Volumes/MergeCue 1.0.0/MergeCue.app")) == .diskImage)
        #expect(InstallLocation.of(bundleURL: URL(filePath:
            "/private/var/folders/ab/xyz/T/AppTranslocation/0C8F2B9E-1D2A-4B7C-9E0F-123456789ABC/d/MergeCue.app")) == .translocated)
        // SwiftPM builds and tests have no app bundle: nothing to move.
        #expect(InstallLocation.of(bundleURL: URL(filePath: "/Volumes/Work/mergecue/.build/debug")) == .installed)
    }

    @Test func manualCommandNeverPointsAtADiskImage() {
        let fromDMG = ManualMCPCommand.make(for: .claudeCode, runningHelper: "/Volumes/MergeCue 1.0.0/MergeCue.app/Contents/MacOS/mergecue-mcp")
        #expect(fromDMG.command == "claude mcp add --scope user mergecue -- '/Applications/MergeCue.app/Contents/MacOS/mergecue-mcp'")
        #expect(fromDMG.note == InstallLocationCopy.commandNote)

        let translocated = ManualMCPCommand.make(for: .codex, runningHelper:
            "/private/var/folders/ab/T/AppTranslocation/0C8F/d/MergeCue.app/Contents/MacOS/mergecue-mcp")
        #expect(translocated.command == "codex mcp add mergecue -- '/Applications/MergeCue.app/Contents/MacOS/mergecue-mcp'")
        #expect(translocated.note != nil)

        let installed = ManualMCPCommand.make(for: .codex, runningHelper: "/Users/o'neil/Apps/MergeCue.app/Contents/MacOS/mergecue-mcp")
        #expect(installed.command == "codex mcp add mergecue -- '/Users/o'\\''neil/Apps/MergeCue.app/Contents/MacOS/mergecue-mcp'")
        #expect(installed.note == nil)

        let unknown = ManualMCPCommand.make(for: .claudeCode, runningHelper: nil)
        #expect(unknown.command.hasSuffix("'/Applications/MergeCue.app/Contents/MacOS/mergecue-mcp'"))
        #expect(unknown.note == nil)
    }

    @Test func bannerShowsOnlyOutsideApplicationsAndClosesForThisLaunch() {
        var environment = AppEnvironment.fixed(now: testNow)
        let installed = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        #expect(!installed.showsMoveToApplications)

        environment.installLocation = .diskImage
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        #expect(model.showsMoveToApplications)
        model.dismissMoveToApplications()
        #expect(!model.showsMoveToApplications)
    }

    @Test func showInFinderOpensApplicationsAndSelectsTheDiskImageCopy() {
        let opened = LockedBox<[URL]>([])
        let revealed = LockedBox<[URL]>([])
        var environment = AppEnvironment(now: { testNow }, copyToPasteboard: { _ in }, openURL: { url in opened.append(url) },
                                         autoDismissBanners: false, tickInterval: nil)
        environment.revealInFinder = { url in revealed.append(url) }
        environment.installLocation = .diskImage
        environment.appBundleURL = URL(filePath: "/Volumes/MergeCue 1.0.0/MergeCue.app")
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        model.showMoveToApplicationsInFinder()
        #expect(opened.value.map(\.path) == ["/Applications"])
        #expect(revealed.value.map(\.path) == ["/Volumes/MergeCue 1.0.0/MergeCue.app"])

        // A translocated copy's folder is a random read-only mount: only Applications opens.
        environment.installLocation = .translocated
        environment.appBundleURL = URL(filePath: "/private/var/folders/ab/T/AppTranslocation/0C8F/d/MergeCue.app")
        let translocated = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        translocated.showMoveToApplicationsInFinder()
        #expect(revealed.value.count == 1)
        #expect(opened.value.count == 2)
    }

    /// F6: no Command Line Tools. A notice instead of Apple's dialog; it goes away once git is there.
    @Test func gitNoticeFollowsAvailabilityAndInstallsOnlyOnClick() {
        let missing = LockedBox<[Bool]>([true])
        let installs = LockedBox<[Int]>([])
        var environment = AppEnvironment.fixed(now: testNow)
        environment.gitAvailability = { missing.value.last == true ? .missingCommandLineTools : .available }
        environment.installCommandLineTools = { installs.append(1) }
        let model = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        #expect(!model.showsGitNotice, "not checked before start")
        model.refreshGitAvailability()
        #expect(model.showsGitNotice)
        #expect(installs.value.isEmpty, "nothing is installed without a click")
        model.installCommandLineTools()
        #expect(installs.value.count == 1)
        missing.append(false)
        model.tick()
        #expect(!model.showsGitNotice && !model.gitMissing)

        let dismissed = AppModel(backend: MergeCuePreview.makeBackend(variant: .standard, now: testNow), environment: environment)
        missing.append(true)
        dismissed.refreshGitAvailability()
        dismissed.dismissGitNotice()
        #expect(!dismissed.showsGitNotice && dismissed.gitMissing)
        #expect(!GitNoticeCopy.body.contains("\u{2014}"))
    }

    @Test func copyIsCalmAndSaysWhatToDo() {
        #expect(InstallLocationCopy.body(.installed).isEmpty)
        for location in [InstallLocation.diskImage, .translocated] {
            let body = InstallLocationCopy.body(location)
            #expect(body.contains("Applications"))
            #expect(body.contains("then open it from there"))
            #expect(!body.contains("\u{2014}"))
        }
        #expect(!InstallLocationCopy.loginItemNote.contains("\u{2014}"))
        #expect(!InstallLocationCopy.commandNote.contains("\u{2014}"))
    }
}

/// A tiny thread-safe recorder for closures the environment calls.
private final class LockedBox<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value { lock.withLock { stored } }
    func append<Element>(_ element: Element) where Value == [Element] { lock.withLock { stored.append(element) } }
}
