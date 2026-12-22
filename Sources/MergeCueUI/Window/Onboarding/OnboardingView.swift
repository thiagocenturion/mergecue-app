import AgentHandoff
import MergeCueCore
import SwiftUI

/// Steps of the setup assistant (B1): three screens to a populated Inbox. Repositories, agent registration and
/// notifications are asked for when first needed (`AppModel+FirstRun`).
enum OnboardingStep: Int, CaseIterable, Identifiable {
    case welcome, accounts, agent

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .welcome: "Welcome"
        case .accounts: "Connect accounts"
        case .agent: "AI at work"
        }
    }

    var symbol: String {
        switch self {
        case .welcome: "hand.wave"
        case .accounts: "person.crop.circle.badge.plus"
        case .agent: "sparkles"
        }
    }
}

/// Footer logic of the setup assistant. Pure, so tests read it.
nonisolated enum OnboardingFlow {
    /// The footer's primary button; nil on Welcome, whose own Connect button is the primary.
    static func primaryTitle(_ step: OnboardingStep, hasAccounts: Bool) -> String? {
        switch step {
        case .welcome: nil
        case .accounts: hasAccounts ? "Continue" : "Skip for Now"
        case .agent: "Open Inbox"
        }
    }

    static func showsBack(_ step: OnboardingStep) -> Bool { step != .welcome }
}

/// The setup assistant (first live launch without accounts; later from Settings › General): Welcome (connect GitHub
/// or explore the demo), connect accounts, choose how AI fits in, then the live Inbox.
struct OnboardingView: View {
    @Bindable var model: AppModel
    @State private var step: OnboardingStep
    /// The provider whose connect form is open on the accounts step.
    @State private var expanded: ProviderKind?
    @Environment(\.textScale) private var textScale

    init(model: AppModel, initialStep: OnboardingStep = .welcome, expanded: ProviderKind? = nil) {
        self.model = model
        _step = State(initialValue: initialStep)
        _expanded = State(initialValue: expanded)
    }

    var body: some View {
        HStack(spacing: 0) {
            rail
                .frame(width: 200 * min(textScale, 1.2))
                .background(Theme.sidebarBackground)
            Rectangle().fill(Theme.divider).frame(width: 1)
            // The step scrolls; the footer (Back / Close / Continue) stays pinned at the bottom.
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        MoveToApplicationsBanner(model: model)
                        content
                    }
                    .padding(28)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                ThemeDivider()
                footer
                    .padding(.horizontal, 24)
                    .padding(.vertical, 14)
            }
            .background(Theme.contentBackground)
        }
        .frame(minWidth: 680, idealWidth: 900 * min(textScale, 1.2), maxWidth: 1_200,
               minHeight: 480, idealHeight: 640 * min(textScale, 1.2), maxHeight: 900)
        .overlay(alignment: .top) { BannerStack(model: model) }
        .onChange(of: step) { _, step in
            AccessibilityAnnouncer.announce("Step \(step.rawValue + 1) of \(OnboardingStep.allCases.count): \(step.title)")
        }
    }

    // MARK: Rail

    private var rail: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                AppMark(size: 34)
                Text("MergeCue").scaledFont(.system(size: 17, weight: .semibold))
            }
            .padding(.bottom, 18)
            .accessibilityElement(children: .combine)
            ForEach(OnboardingStep.allCases) { item in
                HStack(spacing: 10) {
                    Image(systemName: item.rawValue < step.rawValue ? "checkmark.circle.fill" : item.symbol)
                        .foregroundStyle(item.rawValue < step.rawValue ? Theme.mint : (item == step ? Theme.accent : Theme.textTertiary))
                        .frame(width: 18)
                    Text(item.title)
                        .scaledFont(.system(size: 13, weight: item == step ? .semibold : .regular))
                        .foregroundStyle(item == step ? Theme.textPrimary : Theme.textSecondary)
                }
                .padding(.vertical, 4)
                .frame(minHeight: 30)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step \(item.rawValue + 1) of \(OnboardingStep.allCases.count), \(item.title), \(stateText(item))")
                .accessibilityAddTraits(item == step ? [.isSelected] : [])
            }
            Text("Repositories, agent setup and notifications come up when you first need them.")
                .scaledFont(.caption)
                .foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
            Spacer(minLength: 16)
            ModeBadge(mode: model.mode)
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Setup steps")
    }

    private func stateText(_ item: OnboardingStep) -> String {
        if item.rawValue < step.rawValue { return "completed" }
        return item == step ? "current step" : "not started"
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            if OnboardingFlow.showsBack(step) {
                Button("Back") { move(-1) }
            }
            Spacer()
            Button("Close") { model.finishOnboarding() }
                .buttonStyle(.link)
                .keyboardShortcut(.cancelAction)
                .help("You can run the setup assistant again from Settings › General (Esc)")
                .accessibilityHint("Closes the setup assistant. You can run it again from Settings, General")
            if let title = OnboardingFlow.primaryTitle(step, hasAccounts: !model.state.accounts.isEmpty) {
                Button(title) {
                    if step == .agent { model.finishOnboarding(openInbox: true) } else { move(1) }
                }
                .buttonStyle(GradientButtonStyle(size: .small))
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func move(_ delta: Int) {
        if let next = OnboardingStep(rawValue: step.rawValue + delta) { step = next }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch step {
        case .welcome:
            WelcomeStep(model: model) { kind in
                expanded = kind
                step = .accounts
            }
        case .accounts: AccountsStep(model: model, expanded: $expanded)
        case .agent: AgentStep(model: model)
        }
    }
}

/// Title + subtitle + content of a step.
struct StepScaffold<Content: View>: View {
    var title: String
    var subtitle: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .scaledFont(.system(size: 24, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .scaledFont(.system(size: 13.5))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            content
        }
    }
}

// MARK: - Steps

struct WelcomeStep: View {
    let model: AppModel
    /// Opens the accounts step with this provider's form.
    var connect: (ProviderKind) -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: AboutPane.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 112, height: 112)
                .accessibilityLabel("MergeCue app icon")
            Text("MergeCue")
                .scaledFont(.system(size: 34, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
            Text("PRs move forward. You stay in flow.")
                .scaledFont(.title3)
                .foregroundStyle(Theme.textSecondary)
            VStack(alignment: .leading, spacing: 10) {
                point("tray.full", "One inbox for GitHub, GitLab and Bitbucket Cloud: what needs you, what your agent is doing, what's ready.")
                point(model.aiEnabled ? "sparkles" : "checkmark.bubble", OnboardingCopy.welcomeSecondPoint(model.state.agentIntegration))
                point("lock.shield", "Tokens stay in your Keychain. Nothing is posted, pushed or applied without your approval of an exact preview. No telemetry.")
            }
            .frame(maxWidth: 520, alignment: .leading)
            .padding(.top, 8)
            HStack(spacing: 10) {
                Button {
                    connect(.github)
                } label: {
                    Label("Connect GitHub", systemImage: "arrow.right.circle")
                }
                .buttonStyle(GradientButtonStyle())
                .keyboardShortcut(.defaultAction)
                if canExploreDemo {
                    Button("Explore with Demo Data") { model.switchModeHandler?(.demo) }
                        .buttonStyle(SecondaryButtonStyle())
                        .help("Relaunches MergeCue with sample pull requests. Switch back from Settings › General.")
                }
            }
            .padding(.top, 14)
            HStack(spacing: 4) {
                Text("Using GitLab or Bitbucket Cloud?").foregroundStyle(Theme.textSecondary)
                Button("GitLab") { connect(.gitlab) }.buttonStyle(.link)
                Text("·").foregroundStyle(Theme.textTertiary).accessibilityHidden(true)
                Button("Bitbucket Cloud") { connect(.bitbucketCloud) }.buttonStyle(.link)
            }
            .scaledFont(.callout)
            if model.mode == .demo {
                Label(BackendMode.demo.explanation, systemImage: "info.circle")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.attentionText)
            }
            // Not a checkbox and not a gate (docs/legal/app-notices.md §5); hidden when the site isn't configured.
            if let legal = model.configuration.legal {
                LegalText(model: model, markdown: LegalCopy.welcomeAgreement(legal))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)
                    .padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private var canExploreDemo: Bool {
        model.mode == .live && model.switchModeHandler != nil
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Theme.accent).frame(width: 22)
            Text(text).scaledFont(.system(size: 13.5)).foregroundStyle(Theme.textPrimary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct AccountsStep: View {
    let model: AppModel
    @Binding var expanded: ProviderKind?

    var body: some View {
        StepScaffold(title: "Connect your accounts",
                     subtitle: "MergeCue reads each provider's API with a token kept only in your Keychain. Read access is enough to start. Replies and resolving threads stay off until you turn them on per account, and each one still needs your approval.") {
            VStack(alignment: .leading, spacing: 10) {
                // GitHub first: Welcome's primary button opens it.
                ForEach([ProviderKind.github, .gitlab, .bitbucketCloud], id: \.self) { kind in
                    providerCard(kind)
                }
                if !model.state.accounts.isEmpty {
                    Label("Your Inbox fills in as the first sync finishes.", systemImage: "arrow.triangle.2.circlepath")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.top, 4)
                }
            }
        }
    }

    private func providerCard(_ kind: ProviderKind) -> some View {
        let connected = model.state.accounts.filter { $0.kind == kind }
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    ProviderGlyph(kind: kind, size: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(kind == .gitlab ? "GitLab.com" : kind.displayName).scaledFont(.headline)
                        if connected.isEmpty {
                            Text("Not connected").scaledFont(.caption).foregroundStyle(Theme.textSecondary)
                        }
                        ForEach(connected) { account in
                            Text("@\(account.account.username) · \(UIFormat.syncText(account.status, now: model.now))")
                                .scaledFont(.caption)
                                .foregroundStyle(Theme.textColor(UIFormat.tone(of: account.status.state)))
                        }
                    }
                    Spacer()
                    Button(expanded == kind ? "Hide" : (connected.isEmpty ? "Connect…" : "Add or Reconnect…")) {
                        expanded = expanded == kind ? nil : kind
                    }
                }
                if expanded == kind {
                    ConnectAccountForm(model: model, kind: kind, showsCancel: true, collapsesTokenForm: true) { expanded = nil }
                }
            }
        }
    }
}

/// The 3-way agent choice (D103): MCP and prompts, Prompts only, or No AI. Agent registration is optional here;
/// the handoff panel offers it the first time a task goes to an agent.
struct AgentStep: View {
    let model: AppModel
    @State private var showsSetup = false

    var body: some View {
        let integration = model.state.agentIntegration
        let verified = model.state.agents.filter { $0.mcpRegistration.isVerified }.map(\.name)
        let line = OnboardingCopy.agentStatusLine(integration, verifiedAgents: verified)
        StepScaffold(title: "How should AI fit in?", subtitle: OnboardingCopy.agentStepSubtitle(integration)) {
            VStack(alignment: .leading, spacing: 16) {
                AgentIntegrationPicker(model: model)
                Label(line.text, systemImage: line.ok ? "checkmark.circle.fill" : "info.circle")
                    .scaledFont(.callout)
                    .foregroundStyle(line.ok ? Theme.textPrimary : Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if model.mcpEnabled {
                    DisclosureGroup(isExpanded: $showsSetup) {
                        AgentSetupList(model: model)
                            .padding(.top, 8)
                    } label: {
                        Text("Connect Claude Code or Codex now (optional)")
                            .scaledFont(.callout.weight(.medium))
                    }
                }
            }
        }
    }
}

/// Onboarding copy that depends on the agent integration (access modes). Pure, so tests read it.
nonisolated enum OnboardingCopy {
    static func agentStepSubtitle(_ integration: AgentIntegration) -> String {
        switch integration {
        case .mcp:
            "Pick what your company allows. With MCP, Claude Code or Codex report their progress back to MergeCue while they work. You can change this any time in Settings › Agents."
        case .promptsOnly, .off:
            "Pick what your company allows. You can change this any time in Settings › Agents."
        }
    }

    static func welcomeSecondPoint(_ integration: AgentIntegration) -> String {
        integration.allowsAI
            ? "Hand a review comment or CI failure to the coding agent you already use. MergeCue runs no model itself."
            : "Approve, review and follow every pull request from one place, with or without AI."
    }

    /// The status line under the agent choice and whether it reads as done.
    static func agentStatusLine(_ integration: AgentIntegration, verifiedAgents: [String]) -> (text: String, ok: Bool) {
        switch integration {
        case .mcp:
            verifiedAgents.isEmpty
                ? ("No agent connected yet. MergeCue offers to connect one the first time you hand off a task.", false)
                : ("\(verifiedAgents.joined(separator: " and ")) connected", true)
        case .promptsOnly: ("No setup needed: prompts work with any coding agent.", true)
        case .off: ("AI features stay hidden. Turn them on any time in Settings › Agents.", true)
        }
    }
}
