import Foundation
import MergeCueCore

/// Screen guides (D132): the first time the owner opens a screen, a short list of what it is for with a video of each
/// use case. Once per screen, never on the way to a specific item (a notification, a card's link, a search) and never
/// over something already open.
extension AppModel {
    /// Which use cases fit the owner's setup: MCP only counts once it works for the agent in use.
    var guideMode: GuideMode {
        guard aiEnabled else { return .noAI }
        return mcpReady(for: effectiveAgentKind) ? .mcp : .prompts
    }

    /// The current screen's guide; nil when it has none.
    var currentScreenGuide: ScreenGuide? { ScreenGuide.make(for: screen, mode: guideMode) }

    /// Shows the current screen's guide if it was never shown. Called when the owner goes to a screen as such: the
    /// sidebar, the View menu, or opening the window. Waits while the move-to-Applications notice is up: that comes first.
    func offerScreenGuide() {
        guard offersScreenGuides, !showsMoveToApplications, !seenScreenGuides.contains(screen), !hasSheet, !isInsideItem, let guide = currentScreenGuide else { return }
        presentScreenGuide(guide)
    }

    /// The "?" button and the Help menu: the current screen's guide, whether it was seen or not.
    public func showScreenGuide() {
        guard !hasSheet, let guide = currentScreenGuide else { return }
        openMainWindow()
        presentScreenGuide(guide)
    }

    /// "Got It", the close button or Esc.
    func closeScreenGuide() {
        screenGuide = nil
        Task { await askForNotificationsIfNeeded() }
    }

    private func presentScreenGuide(_ guide: ScreenGuide) {
        seenScreenGuides.insert(guide.screen)
        screenGuide = guide
    }

    /// Something else is already in front of the window.
    private var hasSheet: Bool {
        showsOnboarding || showsAcknowledgements || pendingPreview != nil || feedbackSelection != nil || replyBatch != nil
            || triageCheatSheet != nil || ruleEditor != nil || connectSheetKind != nil || pendingLinkConfirmation != nil
    }

    /// The owner is in the middle of one item: a task, or a review with AI.
    private var isInsideItem: Bool { reviewHandoff != nil || (screen == .tasks && selectedTaskID != nil) }

    /// Stored as the screens' names, one per line.
    static func loadSeenScreenGuides(_ preferences: PreferenceStore) -> Set<MainScreen> {
        let names = preferences.load(UIPreferenceKeys.seenScreenGuides)?.split(separator: "\n") ?? []
        return Set(names.compactMap { MainScreen(rawValue: String($0)) })
    }

    func saveSeenScreenGuides() {
        let names = seenScreenGuides.map(\.rawValue).sorted().joined(separator: "\n")
        environment.preferences.save(UIPreferenceKeys.seenScreenGuides, names.isEmpty ? nil : names)
    }
}
