import Foundation

/// Running from the disk image or a translocated copy (bundle audit F2, D123). MergeCue doesn't move itself: it shows
/// one calm banner that says what to do and opens Finder where the drag happens.
extension AppModel {
    /// Whether the move-to-Applications banner shows (window, popover and setup assistant).
    public var showsMoveToApplications: Bool {
        !installLocation.isInstalled && !moveToApplicationsDismissed
    }

    /// "Show in Finder": opens the Applications folder and, from a disk image, a window with MergeCue selected in it,
    /// so the person can drag it across. Nothing is copied or moved by MergeCue.
    public func showMoveToApplicationsInFinder() {
        environment.openURL(URL(filePath: "/Applications", directoryHint: .isDirectory))
        if installLocation == .diskImage, let bundle = environment.appBundleURL {
            environment.revealInFinder(bundle)
        }
    }

    /// Closes the banner until the next launch.
    public func dismissMoveToApplications() {
        moveToApplicationsDismissed = true
    }
}

/// No Command Line Tools (bundle audit F6): a notice instead of Apple's install dialog popping up whenever git would
/// run. The inbox, pull requests, prompts and the demo keep working.
extension AppModel {
    /// Whether the "Install the Command Line Tools" notice shows.
    public var showsGitNotice: Bool { gitMissing && !gitNoticeDismissed }

    /// Re-reads git availability (start, and every tick while it is missing, so the notice goes once installed).
    func refreshGitAvailability() {
        let missing = environment.gitAvailability() == .missingCommandLineTools
        if missing != gitMissing { gitMissing = missing }
    }

    /// "Install…": Apple's own installer for the Command Line Tools, started by the person's click.
    public func installCommandLineTools() {
        environment.installCommandLineTools()
    }

    /// Closes the notice until the next launch.
    public func dismissGitNotice() {
        gitNoticeDismissed = true
    }
}

/// The words of the git notice. Pure, so tests read them.
public nonisolated enum GitNoticeCopy {
    public static let title = "Install the Command Line Tools"
    public static let body = "MergeCue needs git, which comes with Apple's Command Line Tools, to work in your checkouts and hand tasks to your agent. Your inbox and pull requests work without it."
    public static let install = "Install…"
    public static let installHelp = "Opens Apple's installer for the Command Line Tools (the same as xcode-select --install in Terminal)"
}
