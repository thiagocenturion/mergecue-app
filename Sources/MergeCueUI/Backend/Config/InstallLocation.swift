import AgentHandoff
import Foundation
import MergeCueCore
import MergeCueRuntime

/// Where the running MergeCue.app lives (bundle audit F2, D123). Opening it straight from the mounted disk image is
/// the most common first-run mistake; macOS also runs a quarantined app from a random read-only copy
/// (App Translocation). Agents, Launch at login and the manual MCP command must never point at either.
public nonisolated enum InstallLocation: String, Sendable, Hashable {
    /// In Applications (or any other lasting folder).
    case installed
    /// On a mounted volume under `/Volumes/`, almost always the downloaded disk image.
    case diskImage
    /// A translocated copy (`…/AppTranslocation/…`): the app was opened from Downloads with its quarantine flag.
    case translocated

    /// The location of the app bundle at `bundleURL`. Anything that isn't a `.app` (SwiftPM builds, tests) counts as
    /// installed: there is nothing to move.
    public static func of(bundleURL: URL) -> InstallLocation {
        guard bundleURL.pathExtension == "app", MCPHelperLocator.isTransientLocation(bundleURL) else { return .installed }
        return MergeCuePaths.fileSystemPath(bundleURL.standardizedFileURL).contains("/AppTranslocation/") ? .translocated : .diskImage
    }

    public var isInstalled: Bool { self == .installed }

    /// Where the helper lives once MergeCue is in Applications: what the manual `mcp add` command uses meanwhile.
    public static let installedHelperPath = "/Applications/MergeCue.app/Contents/MacOS/\(MCPHelperLocator.executableName)"
}

/// The words of the move-to-Applications banner and the places it explains itself. Pure, so tests read it.
public nonisolated enum InstallLocationCopy {
    public static let title = "Move MergeCue to Applications"

    public static func body(_ location: InstallLocation) -> String {
        switch location {
        case .installed:
            ""
        case .diskImage:
            "MergeCue is running from the disk image. Quit it, drag MergeCue to Applications, then open it from there. Your agents and Launch at login need that copy."
        case .translocated:
            "macOS is running MergeCue from a temporary copy. Quit it, move MergeCue from your Downloads folder to Applications, then open it from there. Your agents and Launch at login need that copy."
        }
    }

    /// The banner's one button: opens the Applications folder (and, from a disk image, shows MergeCue in it).
    public static let showInFinder = "Show in Finder"
    public static let showInFinderHelp = "Opens your Applications folder, and the disk image with MergeCue selected, so you can drag it across"

    /// Settings › General › Startup while not installed.
    public static let loginItemNote = "Available once MergeCue is in Applications. It's running from a disk image or a temporary copy now."

    /// Under the manual `mcp add` command while not installed.
    public static let commandNote = "This command points at /Applications/MergeCue.app. Move MergeCue there first: agents can't keep using a copy that runs from a disk image or a temporary folder."
}

/// The copy-and-paste `claude mcp add` / `codex mcp add` command of Settings › Agents (manual route).
public nonisolated enum ManualMCPCommand {
    /// The command for `kind` with the running helper, or the Applications helper when the running one is on a disk
    /// image or translocated (F2, D122: an agent config must never keep a path that disappears). `note` explains the
    /// substitution; nil when the running helper is used.
    public static func make(for kind: AgentKind, runningHelper: String?) -> (command: String, note: String?) {
        var helper = runningHelper ?? InstallLocation.installedHelperPath
        var note: String?
        if MCPHelperLocator.isTransientLocation(URL(filePath: helper)) {
            helper = InstallLocation.installedHelperPath
            note = InstallLocationCopy.commandNote
        }
        let quoted = "'" + helper.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let command = switch kind {
        case .claudeCode: "claude mcp add --scope user mergecue -- \(quoted)"
        case .codex: "codex mcp add mergecue -- \(quoted)"
        }
        return (command, note)
    }
}
