import Foundation

/// Features reserved for Pro. Free keeps the inbox, the menu bar, notifications and the copy-prompt handoff: the
/// gate never degrades sync or hides data (plan: "gate on accounts and the agent loop, never on data correctness").
public enum ProFeature: String, Sendable, Codable, Hashable, CaseIterable {
    /// A second (or further) connected account.
    case additionalAccounts
    /// MCP task loop (claim, live status, submit).
    case mcpTaskLoop
    /// Rules and auto-handoff.
    case rules
    /// "Fix all feedback" in one handoff.
    case fixAllFeedback
}

/// Answers "may the user do X?" from a `LicenseState`. Pure value; build one whenever the state changes.
public struct FeatureGate: Sendable, Hashable {
    /// Connected accounts allowed on Free.
    public static let freeAccountLimit = 1

    public var state: LicenseState

    public init(state: LicenseState) {
        self.state = state
    }

    /// A gate that allows everything (licensing off).
    public static let unrestricted = FeatureGate(state: .licensingOff)

    /// Whether `feature` is available.
    public func allows(_ feature: ProFeature) -> Bool {
        state.hasProAccess
    }

    /// Whether one more account may be connected when `currentAccountCount` are connected already.
    public func canConnectAnotherAccount(currentAccountCount: Int) -> Bool {
        state.hasProAccess || currentAccountCount < Self.freeAccountLimit
    }

    public var canUseMCPTaskLoop: Bool { allows(.mcpTaskLoop) }
    public var canUseRules: Bool { allows(.rules) }
    public var canUseFixAll: Bool { allows(.fixAllFeedback) }
}
