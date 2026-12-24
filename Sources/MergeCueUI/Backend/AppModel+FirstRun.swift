import Foundation
import MergeCueCore

/// First run after the setup assistant (B1): repositories, agent setup and notifications are asked for when they are
/// first needed, not up front. Mapping a checkout is offered by the handoff panel; agent registration by the handoff
/// panel and Settings › Agents; notifications here.
extension AppModel {
    /// Whether macOS should be asked for notification permission now: a live app with an account, the setup
    /// assistant closed, and something in the Inbox that needs the owner (the moment a notification is worth it).
    var needsNotificationAsk: Bool {
        !notificationAskSettled && !notificationAskInFlight && mode == .live && !showsOnboarding && screenGuide == nil
            && !state.accounts.isEmpty && needsYouCount > 0 && environment.notificationPermission != nil
    }

    /// Asks macOS once for notification permission when `needsNotificationAsk`; never at launch with an empty Inbox,
    /// never while the setup assistant is open. Settled for this launch once macOS answered or had already decided.
    func askForNotificationsIfNeeded() async {
        guard needsNotificationAsk else { return }
        notificationAskInFlight = true
        defer { notificationAskInFlight = false }
        await refreshNotificationPermission()
        switch notificationPermission {
        case .unknown:
            return
        case .notDetermined:
            _ = await send(.requestNotificationPermission)
            await refreshNotificationPermission()
            notificationAskSettled = true
        case .unavailable, .denied, .authorized, .provisional:
            notificationAskSettled = true
        }
    }

    /// Hides the Inbox's "what next" card.
    public func dismissFirstRunCoach() {
        showsFirstRunCoach = false
    }
}

/// The Inbox's "what next" card after setup, per agent integration. Pure, so tests read it.
nonisolated enum FirstRunCoachCopy {
    static func title(_ integration: AgentIntegration) -> String {
        integration.allowsAI ? "Next: hand a comment to your agent" : "Next: clear what needs you"
    }

    static func body(_ integration: AgentIntegration) -> String {
        switch integration {
        case .mcp:
            "Open a review comment or a failed check and choose Fix\u{00A0}now. MergeCue writes the prompt and follows your agent's progress. It asks for the local checkout the first time."
        case .promptsOnly:
            "Open a review comment or a failed check and choose Fix\u{00A0}now. MergeCue writes a prompt you paste into any coding agent."
        case .off:
            "Open an item below to approve it, reply, or open it on the provider."
        }
    }
}
