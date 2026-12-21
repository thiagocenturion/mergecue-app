import Foundation
import MergeCueCore
import MergeCueEngine
import MergeCueLicensing

/// Licensing in the app (D96, D104). Off unless the build configures it (`LicenseService.live()` reads Info.plist),
/// so nothing changes for builds without a key. Pro features are gated calmly: reading the inbox, boards, details
/// and the copy-prompt handoff never stop, and every prompt says what Pro adds. Pro stays worth buying in every
/// agent integration (unlimited accounts and providers, rules and Fix all hold with Prompts only and No AI too).
extension AppModel {
    /// Whether this build checks licenses at all.
    public var licensingEnabled: Bool { environment.licenseService?.isEnabled == true }

    /// What the current license allows.
    public var featureGate: FeatureGate { FeatureGate(state: licenseState) }

    /// Gate check other code calls before a Pro feature.
    public func allows(_ feature: ProFeature) -> Bool { featureGate.allows(feature) }

    /// Whether one more account may be connected (reconnecting an existing one always works).
    public var canConnectAnotherAccount: Bool {
        featureGate.canConnectAnotherAccount(currentAccountCount: state.accounts.count)
    }

    /// Runs the gate for `feature`: true when allowed; otherwise a calm banner says what Pro adds, with "See Pro".
    @discardableResult
    public func requirePro(_ feature: ProFeature) -> Bool {
        guard !allows(feature) else { return true }
        showBanner(.neutral, LicenseCopy.upgradePrompt(for: feature, integration: state.agentIntegration), action: .showLicense)
        return false
    }

    // MARK: Lifecycle

    /// Launch: the local state at once, then a check with the license server; afterwards an hourly look that asks
    /// the server only when a check is due (every 24 h, `LicenseService.refreshIfDue`).
    func startLicensing() async {
        guard let service = environment.licenseService, service.isEnabled else { return }
        fixAllFeedbackGate = { [weak self] in self?.featureGate.canUseFixAll ?? true }
        licenseCode = await service.licenseCode()
        await applyLicense(await service.currentState(), service: service)
        await refreshLicense()
        guard licenseTimerTask == nil else { return }
        licenseTimerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3600))
                guard !Task.isCancelled else { return }
                await self?.refreshLicenseIfDue()
            }
        }
    }

    /// Asks the license server now (launch, "I've paid").
    public func refreshLicense() async {
        guard let service = environment.licenseService, service.isEnabled else { return }
        isCheckingLicense = true
        let state = await service.refresh()
        isCheckingLicense = false
        await applyLicense(state, service: service)
    }

    /// Asks only when a check is due (timer, wake).
    public func refreshLicenseIfDue() async {
        guard let service = environment.licenseService, service.isEnabled else { return }
        await applyLicense(await service.refreshIfDue(), service: service)
    }

    /// Opens the checkout in the browser with this Mac's license code.
    public func buyPro() async {
        // The checkout comes from the build's own configuration (https only), not from provider data: no link prompt.
        guard let url = await environment.licenseService?.purchaseURL(), url.scheme?.lowercased() == "https" else { return }
        environment.openURL(url)
    }

    /// Copies the license code (to move Pro to another Mac).
    public func copyLicenseCode() {
        guard let licenseCode else { return }
        copyToPasteboard(licenseCode, confirmation: "License code copied. Paste it in Settings › License on your other Mac.")
    }

    /// Adopts a license code from another Mac. Returns false (with a banner) when the code is not valid.
    @discardableResult
    public func adoptLicenseCode(_ code: String) async -> Bool {
        guard let service = environment.licenseService else { return false }
        isCheckingLicense = true
        let state = await service.adoptLicenseCode(code)
        isCheckingLicense = false
        guard let state else {
            showBanner(.attention, "That isn't a MergeCue license code. It starts with mc_ and comes from Settings › License on your other Mac.")
            return false
        }
        licenseCode = await service.licenseCode()
        await applyLicense(state, service: service)
        showBanner(state.isPaidPro ? .success : .neutral,
                   state.isPaidPro ? "Pro is active on this Mac." : "License code saved. No Pro purchase was found for it yet.")
        return true
    }

    private func applyLicense(_ state: LicenseState, service: LicenseService) async {
        licenseCheckFailed = await service.lastCheckError != nil
        guard state != licenseState || !licenseLimitsSent else { return }
        licenseState = state
        licenseLimitsSent = true
        let gate = FeatureGate(state: state)
        _ = await send(.setFeatureLimits(EngineFeatureLimits(
            rules: gate.canUseRules, mcpTaskLoop: gate.canUseMCPTaskLoop,
            maxAccounts: state.hasProAccess ? nil : FeatureGate.freeAccountLimit
        )))
    }
}

/// License copy (pure, tested). No em dashes.
public nonisolated enum LicenseCopy {
    /// What Pro adds under `integration`, in one line. Every integration keeps something to buy: unlimited accounts
    /// and providers and rules always, Fix all with AI, the live task loop with MCP.
    public static func proAdds(_ integration: AgentIntegration) -> String {
        switch integration {
        case .mcp:
            "Pro adds unlimited accounts across GitHub, GitLab and Bitbucket, rules, Fix all feedback and the live MCP task loop."
        case .promptsOnly:
            "Pro adds unlimited accounts across GitHub, GitLab and Bitbucket, rules and Fix all feedback."
        case .off:
            "Pro adds unlimited accounts across GitHub, GitLab and Bitbucket, and rules that notify you about what matters."
        }
    }

    public static func upgradePrompt(for feature: ProFeature, integration: AgentIntegration = .mcp) -> String {
        let what = switch feature {
        case .additionalAccounts: "Connecting another account"
        case .mcpTaskLoop: "Handing tasks over MCP"
        case .rules: "Rules"
        case .fixAllFeedback: "Fix all feedback"
        }
        return "\(what) is part of MergeCue Pro. Your inbox keeps working. \(proAdds(integration))"
    }

    /// The trial banner line, nil when no banner is due (licensing off, Pro, or more than 3 trial days left and the
    /// last check worked).
    public static func banner(_ state: LicenseState, checkFailed: Bool) -> String? {
        switch state {
        case .licensingOff, .pro:
            return nil
        case .proOfflineGrace(_, let graceEndsAt):
            return "MergeCue couldn't verify your Pro license. It stays active until \(graceEndsAt.formatted(date: .abbreviated, time: .omitted))."
        case .trial(let daysLeft, _):
            if daysLeft <= 3 { return "Pro trial: \(daysLeft) day\(daysLeft == 1 ? "" : "s") left." }
            return checkFailed ? "Pro trial: \(daysLeft) days left. MergeCue couldn't reach the license server." : nil
        case .trialExpired:
            return "Your Pro trial ended. Your inbox keeps working on Free."
        case .free:
            return "You're on Free. Your inbox keeps working."
        }
    }

    /// State line for Settings › License.
    public static func status(_ state: LicenseState) -> String {
        switch state {
        case .licensingOff: "Everything is included in this build."
        case .trial(let daysLeft, let endsAt):
            "Pro trial, \(daysLeft) day\(daysLeft == 1 ? "" : "s") left (ends \(endsAt.formatted(date: .abbreviated, time: .omitted)))."
        case .trialExpired: "Free. Your Pro trial ended."
        case .pro(let expiresAt):
            expiresAt.map { "Pro, renews or ends \($0.formatted(date: .abbreviated, time: .omitted))." } ?? "Pro, lifetime."
        case .proOfflineGrace(_, let graceEndsAt):
            "Pro (not verified recently). Stays active until \(graceEndsAt.formatted(date: .abbreviated, time: .omitted))."
        case .free: "Free."
        }
    }
}

extension AppCommand {
    /// The Pro feature this command starts, if any. Turning a rule off, deleting it, reconnecting an account
    /// (the engine refuses only new ones) and every read stay free.
    var proFeature: ProFeature? {
        switch self {
        case .saveRule(let rule): rule.isActive ? .rules : nil
        case .activateRule(_, let active): active ? .rules : nil
        case .fixAllFeedback: .fixAllFeedback
        default: nil
        }
    }
}
