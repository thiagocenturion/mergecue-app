import MergeCueCore
import SwiftUI

/// Settings sections (content column).
struct SettingsList: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                ScreenBackButton(model: model)
                Text("Settings")
                    .scaledFont(.system(size: 24, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .padding(.bottom, 14)
            // Settings › License only in builds that check licenses.
            ForEach(SettingsTab.allCases.filter { model.licensingEnabled || $0 != .license }) { tab in
                let isSelected = model.settingsTab == tab
                Button {
                    model.settingsTab = tab
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: tab.symbol)
                            .scaledFont(.system(size: 14))
                            .frame(width: 20)
                            .foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                        Text(tab.title)
                            .scaledFont(.system(size: 13.5, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        if badge(tab) > 0 { CountBadge(count: badge(tab), highlighted: isSelected) }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .frame(minHeight: 36)
                    .selectableGlass(isSelected: isSelected, idle: false)
                }
                .buttonStyle(PlainRowButtonStyle())
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var selection: Binding<SettingsTab?> {
        Binding(get: { model.settingsTab }, set: { if let tab = $0 { model.settingsTab = tab } })
    }

    private func badge(_ tab: SettingsTab) -> Int {
        model.settingsBadge(tab)
    }
}

/// The selected settings pane.
struct SettingsDetail: View {
    let model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    Image(systemName: model.settingsTab.symbol)
                        .scaledFont(.system(size: 20))
                        .foregroundStyle(Theme.accent)
                    Text(model.settingsTab.title)
                        .scaledFont(.system(size: 22, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    ModeBadge(mode: model.mode)
                }
                switch model.settingsTab {
                case .accounts: AccountsSettings(model: model)
                case .repositories: RepositoriesSettings(model: model)
                case .agents: AgentsSettings(model: model)
                case .notifications: NotificationsSettings(model: model)
                case .general: GeneralSettings(model: model)
                case .data: DataSettings(model: model)
                case .license: LicenseSettings(model: model)
                case .about: AboutPane(model: model)
                }
            }
            .padding(20)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Accounts

struct AccountsSettings: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("MergeCue reads each provider's API directly with a token stored in your Keychain. Accounts sync independently: a problem with one never blocks the others.")
                .scaledFont(.callout)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Text("Connect")
                    .scaledFont(.callout)
                    .foregroundStyle(Theme.textSecondary)
                ForEach([ProviderKind.github, .gitlab, .bitbucketCloud], id: \.self) { kind in
                    Button {
                        model.connectSheetKind = kind
                    } label: {
                        HStack(spacing: 6) {
                            ProviderGlyph(kind: kind, size: 14)
                            Text("\(kind.displayName)…")
                        }
                        .fixedSize()
                    }
                    .accessibilityLabel("Connect \(kind.displayName)")
                }
                Spacer(minLength: 8)
                Button {
                    Task { await model.send(.connectAccount(ConnectAccountRequest(kind: .github, method: .githubCLIImport))) }
                } label: {
                    Label("Import from GitHub CLI", systemImage: "terminal")
                        .fixedSize()
                }
                .help("Uses the token of your existing `gh auth login` session after you confirm")
            }
            if model.state.accounts.isEmpty {
                Text("No accounts connected yet.")
                    .scaledFont(.callout)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 20)
            }
            ForEach(model.state.accounts) { account in
                AccountCard(model: model, account: account)
            }
        }
    }
}

struct AccountCard: View {
    let model: AppModel
    let account: AccountState
    @State private var confirmDisconnect = false

    var body: some View {
        let status = account.status
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    ProviderGlyph(kind: account.kind, size: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(account.account.displayName ?? account.account.username) · @\(account.account.username)")
                            .scaledFont(.headline)
                        Text("\(account.kind.displayName) · \(account.account.instance.host) · \(account.account.authMethod.displayName)")
                            .scaledFont(.caption)
                            .foregroundStyle(Theme.textSecondary)
                        Text(AccountWriteAccess.of(account).summary(provider: account.kind))
                            .scaledFont(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Label(UIFormat.syncText(status, now: model.now), systemImage: status.state.isProblem ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .scaledFont(.callout)
                            .foregroundStyle(Theme.textColor(UIFormat.tone(of: status.state)))
                        if let message = status.message, status.state.isProblem {
                            Text(SecretRedactor.redact(message))
                                .scaledFont(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        if let failures = UIFormat.changeRequestFailureText(status, kind: account.kind) {
                            Button {
                                Task { await model.send(.refresh(account: account.id)) }
                            } label: {
                                Label("\(failures) (tap to retry)", systemImage: "exclamationmark.circle")
                                    .scaledFont(.caption)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.textColor(.attention))
                            .help(UIFormat.changeRequestRetryText(status) ?? "")
                        }
                        if let usage = UIFormat.requestUsageText(status) {
                            Text(usage)
                                .scaledFont(.caption)
                                .foregroundStyle(status.isOverRequestBudget ? Theme.textColor(.attention) : Theme.textSecondary)
                        }
                    }
                }
                if !account.account.grantedScopes.isEmpty {
                    HStack(spacing: 4) {
                        Text("Scopes").scaledFont(.caption).foregroundStyle(Theme.textSecondary)
                        ForEach(account.account.grantedScopes, id: \.self) { scope in
                            Text(scope)
                                .scaledFont(.caption.monospaced())
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(SmoothRect().fill(Theme.textSecondary.opacity(0.12)))
                        }
                    }
                }
                if account.account.signedInAsBot == true {
                    AccountBotWarning(kind: account.kind)
                }
                AccountTokenAbilitiesRow(account: account)
                Divider()
                let writeAccess = AccountWriteAccess.of(account)
                Toggle(isOn: Binding(
                    get: { account.account.writesEnabled && !writeAccess.disablesSwitch },
                    set: { enabled in Task { await model.send(.setWritesEnabled(account.id, enabled)) } }
                )) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Allow remote writes")
                            Text(writeAccess.disablesSwitch
                                 ? writeAccess.summary(provider: account.kind)
                                 : "Replies and resolving threads, each only after you approve a preview. Off by default.")
                                .scaledFont(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if writeAccess.disablesSwitch {
                                Button("Reconnect with write access…") { model.connectSheetKind = account.kind }
                                    .buttonStyle(.link)
                                    .scaledFont(.caption)
                            }
                        }
                        Spacer(minLength: 12)
                    }
                }
                .toggleStyle(.switch)
                .disabled(writeAccess.disablesSwitch)
                .help(writeAccess.summary(provider: account.kind))
                Divider()
                AccountRefreshIntervalRow(model: model, account: account)
                Divider()
                WatchedRepositoriesSection(model: model, account: account)
                Divider()
                CapabilitySummary(manifest: account.capabilities)
                HStack {
                    Button("Refresh") { Task { await model.send(.refresh(account: account.id)) } }
                    if let sso = status.message.flatMap(SSOAuthorizationHint.find(in:)), status.state.isPermissionProblem,
                       let url = sso.authorizeURL
                    {
                        // Reconnecting doesn't help: the token must be authorized for the organization's SSO.
                        Button(sso.actionTitle) { model.openLink(url) }
                            .buttonStyle(GradientButtonStyle(size: .small))
                            .help(url.absoluteString)
                        Button("Reconnect…") { model.connectSheetKind = account.kind }
                    } else if status.state == .authExpired || status.state.isPermissionProblem {
                        Button("Reconnect…") { model.connectSheetKind = account.kind }
                            .buttonStyle(GradientButtonStyle(size: .small))
                    }
                    Spacer()
                    Button("Disconnect…", role: .destructive) { confirmDisconnect = true }
                }
            }
        }
        .confirmationDialog("Disconnect \(account.kind.displayName) · \(account.account.username)?", isPresented: $confirmDisconnect) {
            Button("Disconnect", role: .destructive) { Task { await model.send(.disconnectAccount(account.id)) } }
        } message: {
            Text("MergeCue deletes the token from your Keychain and removes this account's local data. Revoke the token on \(account.kind.displayName) too if you no longer need it.")
        }
    }
}

nonisolated extension AccountSyncState {
    var isPermissionProblem: Bool {
        if case .permissionDenied = self { return true }
        return false
    }
}

/// Which capabilities the provider adapter supports for this account.
struct CapabilitySummary: View {
    let manifest: CapabilityManifest
    @State private var expanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                ForEach(Capability.allCases, id: \.self) { capability in
                    let support = manifest.support(for: capability)
                    GridRow {
                        Image(systemName: support.isUsable ? "checkmark.circle.fill" : "minus.circle")
                            .foregroundStyle(support.isUsable ? Theme.mint : Theme.textSecondary)
                        Text(capability.displayName).scaledFont(.callout)
                        Text(support.userFacingDescription).scaledFont(.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .padding(.top, 6)
        } label: {
            let unusable = Capability.allCases.filter { !manifest.support(for: $0).isUsable }.count
            Text(unusable == 0 ? "All capabilities available" : "Capabilities · \(unusable) need write access or are unsupported")
                .scaledFont(.callout)
        }
    }
}

/// "Read pull requests ✓ · Read checks and CI logs ✓ · Reply and resolve threads – · Approve –" (access modes).
struct AccountTokenAbilitiesRow: View {
    let account: AccountState

    var body: some View {
        let abilities = AccountTokenAbility.abilities(of: account)
        VStack(alignment: .leading, spacing: 4) {
            Text("This token can").scaledFont(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            HStack(spacing: 12) {
                ForEach(abilities) { ability in
                    Label {
                        Text(ability.title).scaledFont(.caption)
                    } icon: {
                        Image(systemName: ability.isAvailable ? "checkmark.circle.fill" : "minus.circle")
                            .foregroundStyle(ability.isAvailable ? Theme.mint : Theme.textSecondary)
                    }
                    .foregroundStyle(ability.isAvailable ? Theme.textPrimary : Theme.textSecondary)
                    .help(ability.detail.isEmpty ? ability.title : ability.detail)
                    .accessibilityLabel("\(ability.title): \(ability.isAvailable ? "yes" : "no")\(ability.detail.isEmpty ? "" : ". \(ability.detail)")")
                }
            }
        }
    }
}

/// The token signs in as a bot (a GitHub bot or machine account, a GitLab group or project access token, a Bitbucket
/// workspace or repository token): the inbox will stay empty (access modes §4.3).
struct AccountBotWarning: View {
    let kind: ProviderKind

    var body: some View {
        Label(Self.text(kind), systemImage: "exclamationmark.triangle.fill")
            .scaledFont(.caption)
            .foregroundStyle(Theme.attentionText)
            .fixedSize(horizontal: false, vertical: true)
    }

    nonisolated static func text(_ kind: ProviderKind) -> String {
        "This is \(botNoun(kind)), not you. MergeCue finds \(kind.changeRequestNoun)s by who wrote or reviews them, so it will show none. Use a personal token."
    }

    /// What the bot is called on each provider, in its own terms.
    nonisolated static func botNoun(_ kind: ProviderKind) -> String {
        switch kind {
        case .github: "a bot or machine account"
        case .gitlab: "a group or project access token"
        case .bitbucketCloud: "a workspace or repository token"
        }
    }
}
