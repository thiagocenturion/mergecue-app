import Foundation

/// MergeCue's own links from the build configuration (legal pages, help, support): docs/legal/app-notices.md.
extension AppModel {
    /// Opens one of MergeCue's own URLs from Info.plist (https, or `mailto:` for support). They come from the build,
    /// not from provider data, so they open without the unfamiliar-host confirmation (same as Buy Pro).
    public func openAppLink(_ url: URL) {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "mailto" else { return }
        environment.openURL(url)
    }

    /// Settings › About › Acknowledgements, and Help › Acknowledgements.
    public func showAcknowledgements() {
        showsAcknowledgements = true
    }
}
