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
