import Foundation
import Testing
@testable import MergeCueCore

/// Bundle audit F6: never run the /usr/bin/git shim when it would only open Apple's install dialog.
@Suite("Git availability")
struct GitAvailabilityTests {
    @Test func theShimNeedsADeveloperDirectoryWithGit() {
        let tools = "/Library/Developer/CommandLineTools"
        let xcode = "/Applications/Xcode.app/Contents/Developer/"
        let present: Set<String> = [tools + "/usr/bin/git", "/Applications/Xcode.app/Contents/Developer/usr/bin/git"]
        let exists: (String) -> Bool = { present.contains($0) }
        #expect(GitAvailability.evaluate(gitExecutable: "/usr/bin/git", developerDirectory: tools, isExecutable: exists) == .available)
        #expect(GitAvailability.evaluate(gitExecutable: "/usr/bin/git", developerDirectory: xcode, isExecutable: exists) == .available)
        #expect(GitAvailability.evaluate(gitExecutable: "/usr/bin/git", developerDirectory: tools + "\n", isExecutable: exists) == .available)
        // No developer directory (xcode-select -p fails), or one that was deleted.
        #expect(GitAvailability.evaluate(gitExecutable: "/usr/bin/git", developerDirectory: nil, isExecutable: exists) == .missingCommandLineTools)
        #expect(GitAvailability.evaluate(gitExecutable: "/usr/bin/git", developerDirectory: "/Applications/Old.app/Contents/Developer",
                                         isExecutable: exists) == .missingCommandLineTools)
        #expect(GitAvailability.evaluate(gitExecutable: "/usr/bin/git", developerDirectory: "relative", isExecutable: { _ in true }) == .missingCommandLineTools)
    }

    @Test func anExplicitGitOnlyNeedsToBeExecutable() {
        #expect(GitAvailability.evaluate(gitExecutable: "/opt/homebrew/bin/git", developerDirectory: nil, isExecutable: { _ in true }) == .available)
        #expect(GitAvailability.evaluate(gitExecutable: "/nonexistent/git", developerDirectory: "/x", isExecutable: { _ in false }) == .missingCommandLineTools)
    }

    @Test func theLiveCheckReadsDeveloperDir() {
        // A developer directory without git: missing, without running xcode-select or the shim.
        let empty = FileManager.default.temporaryDirectory.appending(path: "mc-no-devdir-\(UUID().uuidString)").path
        #expect(GitAvailability.current(environment: ["DEVELOPER_DIR": empty]) == .missingCommandLineTools)
    }

    @Test func messageIsPlainCopy() {
        #expect(!GitAvailability.missingMessage.contains("\u{2014}"))
        #expect(WorkspaceError.gitUnavailable.errorDescription == GitAvailability.missingMessage)
    }
}
