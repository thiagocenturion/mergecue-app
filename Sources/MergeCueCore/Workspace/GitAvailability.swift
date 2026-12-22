import Foundation
import Synchronization

/// Whether git can run without macOS stepping in (bundle audit F6).
///
/// `/usr/bin/git` is a shim: on a Mac without the Command Line Tools (or Xcode) running it opens Apple's "install the
/// command line developer tools" dialog instead of git. MergeCue checks first, without touching the shim: the active
/// developer directory comes from `DEVELOPER_DIR` or `xcode-select -p` (which only prints, never prompts), and git is
/// there when `<developer dir>/usr/bin/git` exists.
public enum GitAvailability: String, Sendable, Hashable {
    case available
    /// No Command Line Tools and no Xcode: `/usr/bin/git` would only open the install dialog.
    case missingCommandLineTools

    /// The shim every macOS has.
    public static let systemGitShim = "/usr/bin/git"

    /// The words MergeCue shows (in-app notice and `WorkspaceError.gitUnavailable`).
    public static let missingMessage = "MergeCue needs git, which comes with Apple's Command Line Tools. Install them, then try again."

    /// Pure decision: an explicit git other than the shim is available when it is executable; the shim needs a
    /// developer directory that contains `usr/bin/git`.
    public static func evaluate(
        gitExecutable: String, developerDirectory: String?, isExecutable: (String) -> Bool
    ) -> GitAvailability {
        guard gitExecutable == systemGitShim else {
            return isExecutable(gitExecutable) ? .available : .missingCommandLineTools
        }
        guard let directory = developerDirectory?.trimmingCharacters(in: .whitespacesAndNewlines), directory.hasPrefix("/") else {
            return .missingCommandLineTools
        }
        let trimmed = directory.hasSuffix("/") ? String(directory.dropLast()) : directory
        return isExecutable(trimmed + "/usr/bin/git") ? .available : .missingCommandLineTools
    }

    /// The live answer for `gitExecutable`. An available result is remembered for the process; a missing one is
    /// asked again next time (the person may have installed the tools meanwhile).
    public static func current(
        gitExecutable: String = systemGitShim,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> GitAvailability {
        let cacheKey = gitExecutable + "|" + (environment["DEVELOPER_DIR"] ?? "")
        if knownAvailable.withLock({ $0.contains(cacheKey) }) { return .available }
        let developerDirectory = gitExecutable == systemGitShim
            ? (environment["DEVELOPER_DIR"].flatMap { $0.isEmpty ? nil : $0 } ?? activeDeveloperDirectory())
            : nil
        let result = evaluate(gitExecutable: gitExecutable, developerDirectory: developerDirectory) {
            FileManager.default.isExecutableFile(atPath: $0)
        }
        if result == .available { knownAvailable.withLock { _ = $0.insert(cacheKey) } }
        return result
    }

    private static let knownAvailable = Mutex<Set<String>>([])

    /// `xcode-select -p`: the active developer directory, or nil when none is set (it never shows a dialog).
    static func activeDeveloperDirectory() -> String? {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/xcode-select")
        process.arguments = ["-p"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        let path = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return path.isEmpty ? nil : path
    }
}
