import MergeCueCore
import MergeCueEngine
import SwiftUI

/// The "Connect account" sheet (Settings › Accounts, Reconnect): header + `ConnectAccountForm`.
struct ConnectAccountSheet: View {
    let model: AppModel
    let kind: ProviderKind
    /// Snapshots: open on the device-code step with this prompt (no polling).
    var devicePrompt: DeviceSignInPrompt? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ProviderGlyph(kind: kind, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Connect \(kind.displayName)").scaledFont(.title3.weight(.semibold))
                    Text(ProviderInstance.default(for: kind).host).scaledFont(.callout).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                ModeBadge(mode: model.mode)
            }
            ConnectAccountForm(model: model, kind: kind, showsCancel: true, devicePrompt: devicePrompt) {
                model.connectSheetKind = nil
                dismiss()
            }
        }
        .padding(22)
        .frame(width: 540)
    }
}

/// Per-provider connection form (sheet and setup assistant): least-privilege scopes, a link to create the token,
/// and a `SecureField` whose value is handed over as an opaque `SecretValue` and cleared immediately. Tokens are
/// never logged, echoed or shown again. Remote writes stay off for new accounts.
///
/// When the build has an OAuth client ID for the provider (D118), "Sign in with GitHub/GitLab" is the primary and
/// the CLI login and token paste move behind "Other ways to connect"; without one the form is unchanged.
struct ConnectAccountForm: View {
    /// Browser sign-in progress.
    enum DeviceStep: Equatable {
        case idle
        case requesting
        case waiting(DeviceSignInPrompt)
    }

    let model: AppModel
    let kind: ProviderKind
    var showsCancel: Bool
    /// Called after a successful connection (or Cancel).
    var onFinished: () -> Void
    @State private var method: AuthMethod
    @State private var token = ""
    @State private var email = ""
    @State private var instanceURL = "https://gitlab.com"
    @State private var wantsWrites = false
    @State private var isConnecting = false
    /// GitHub in the setup assistant: the CLI login first, the token form behind "Use a token instead" (B1).
    @State private var showsTokenForm: Bool
    /// The token field takes keyboard focus when the form appears (it is the one required input).
    @FocusState private var tokenFocused: Bool
    @State private var deviceStep: DeviceStep
    /// Polls for the owner's approval; cancelled by Cancel or when the form goes away.
    @State private var deviceWait: Task<Void, Never>?
    @State private var showsOtherWays = false
    /// Snapshots freeze the countdown.
    private let frozenNow: Date?

    init(model: AppModel, kind: ProviderKind, showsCancel: Bool, collapsesTokenForm: Bool = false,
         devicePrompt: DeviceSignInPrompt? = nil, onFinished: @escaping () -> Void) {
        self.model = model
        self.kind = kind
        self.showsCancel = showsCancel
        self.onFinished = onFinished
        _method = State(initialValue: ConnectGuide.methods(for: kind)[0])
        let offersBrowser = ConnectGuide.offersBrowserSignIn(kind: kind, configuration: model.configuration, mode: model.mode)
        _showsTokenForm = State(initialValue: offersBrowser || !(collapsesTokenForm && kind == .github))
        _deviceStep = State(initialValue: devicePrompt.map(DeviceStep.waiting) ?? .idle)
        frozenNow = devicePrompt == nil ? nil : model.now
    }

    private var offersBrowser: Bool {
        ConnectGuide.offersBrowserSignIn(kind: kind, configuration: model.configuration, mode: model.mode)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if case .waiting(let prompt) = deviceStep {
                DeviceCodeStep(
                    prompt: prompt, now: frozenNow, showsCancel: true,
                    copy: { model.copyToPasteboard(prompt.userCode, confirmation: "Code copied. Paste it on the page that opens.") },
                    open: { model.openDeviceVerificationPage(prompt) },
                    cancel: cancelBrowserSignIn
                )
            } else {
                if offersBrowser {
                    licenseNotice
                    BrowserSignInStart(kind: kind, wantsWrites: $wantsWrites, isPrimary: !showsOtherWays,
                                       isRequesting: deviceStep == .requesting, start: startBrowserSignIn)
                    HStack(spacing: 10) {
                        Button {
                            withAnimation(.snappy) { showsOtherWays.toggle() }
                        } label: {
                            Label(DeviceSignInCopy.otherWays, systemImage: showsOtherWays ? "chevron.down" : "chevron.right")
                        }
                        .buttonStyle(.link)
                        .accessibilityHint(kind == .github ? "Shows the GitHub CLI login and the token form" : "Shows the token form")
                        Spacer()
                        if showsCancel && !showsOtherWays {
                            Button("Cancel", role: .cancel) { finish() }
                                .keyboardShortcut(.cancelAction)
                        }
                    }
                    if showsOtherWays {
                        tokenWays
                    }
                } else {
                    tokenWays
                }
            }
        }
        .onDisappear {
            deviceWait?.cancel()
            deviceWait = nil
        }
    }

    /// The GitHub CLI login and the token form (with the license notice when browser sign-in is off).
    private var tokenWays: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !offersBrowser {
                licenseNotice
            }
            if kind == .github {
                githubCLI
            }
            if showsTokenForm {
                tokenForm
            } else {
                HStack(spacing: 10) {
                    Button("Use a token instead") { showsTokenForm = true }
                        .buttonStyle(.link)
                        .accessibilityHint("Shows the personal access token form")
                    if isConnecting { ProgressView().controlSize(.small) }
                }
            }
        }
        .onChange(of: method) { _, _ in token = "" }
        .onDisappear { token = "" }
        .defaultFocus($tokenFocused, true)
        .task {
            // After the sheet's own first-responder pass.
            try? await Task.sleep(for: .milliseconds(150))
            if showsTokenForm, !offersBrowser { tokenFocused = true }
        }
    }

    /// Free has one account (D96). Reconnecting the existing one still works, so the form stays.
    @ViewBuilder
    private var licenseNotice: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !model.canConnectAnotherAccount {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Label(LicenseCopy.upgradePrompt(for: .additionalAccounts, integration: model.state.agentIntegration)
                          + " Reconnecting the account you have still works.", systemImage: "checkmark.seal")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("See Pro") {
                        finish()
                        model.showSettings(.license)
                    }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                    .fixedSize()
                }
                .padding(10)
                .cardBackground(Theme.surfaceSunken)
            }
        }
    }

    /// Everything below the GitHub CLI button: scopes, token links and field, notes, Connect.
    @ViewBuilder
    private var tokenForm: some View {
        if kind == .github {
            HStack(spacing: 8) {
                Rectangle().fill(Theme.divider).frame(height: 1)
                Text("or paste a token").scaledFont(.caption).foregroundStyle(Theme.textSecondary).fixedSize()
                Rectangle().fill(Theme.divider).frame(height: 1)
            }
        } else if ConnectGuide.methods(for: kind).count > 1 {
            Picker("Method", selection: $method) {
                ForEach(ConnectGuide.methods(for: kind), id: \.self) { Text(ConnectGuide.title(for: $0)).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        Text(ConnectGuide.explanation(for: kind, method: tokenMethod))
            .scaledFont(.callout)
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        scopes
        if kind == .gitlab {
            TextField("Instance URL", text: $instanceURL)
                .textFieldStyle(.roundedBorder)
                .help("GitLab.com is tested. The instance URL is part of the account's identity.")
            if let problem = ConnectGuide.instanceProblem(instanceURL) {
                Text(problem)
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.waitingText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !offersBrowser {
                Toggle("I want MergeCue to post replies and resolve threads (needs the api scope)", isOn: $wantsWrites)
                    .scaledFont(.callout)
            }
        }
        HStack(spacing: 16) {
            if let url = ConnectGuide.tokenPage(for: kind, method: tokenMethod, wantsWrites: wantsWrites, instance: gitlabInstance) {
                Button {
                    Task { await model.send(.openURL(url)) }
                } label: {
                    OutsideLinkLabel(title: kind == .github ? "Create token (repo, read:org)" : "Create token")
                }
                .buttonStyle(.link)
                .help(url.absoluteString)
            }
            if kind == .github {
                // A company that allows read-only access only: classic `repo` always grants writes.
                Button {
                    Task { await model.send(.openURL(ConnectGuide.githubReadOnlyTokenPage)) }
                } label: {
                    OutsideLinkLabel(title: "Create read-only token (fine-grained)")
                }
                .buttonStyle(.link)
                .help("Pull requests, Checks, Commit statuses, Contents and Metadata set to Read-only. Approvals and replies then open GitHub.")
            }
        }
        if tokenMethod == .bitbucketAPIToken {
            TextField("Atlassian account email", text: $email)
                .textFieldStyle(.roundedBorder)
                .textContentType(.username)
        }
        SecureField(tokenMethod == .bitbucketAccessToken ? "Access token" : "Token", text: $token)
            .textFieldStyle(.roundedBorder)
            .focused($tokenFocused)
            .accessibilityHint("Stored only in your Keychain")
            .onSubmit { if canConnect { connect(method: tokenMethod) } }
        Label("Stored only in your Keychain. Never logged, synced or shown again. Remote writes stay off until you turn them on per account.",
              systemImage: "lock.shield")
            .scaledFont(.caption)
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        if model.mode == .preview {
            Label("Preview data: the connection is simulated and the token is discarded.", systemImage: "info.circle")
                .scaledFont(.caption)
                .foregroundStyle(Theme.attentionText)
        } else if model.mode == .demo {
            Label("Demo mode: real providers are not contacted. Switch off Demo mode in Settings › General to connect your accounts.",
                  systemImage: "info.circle")
                .scaledFont(.caption)
                .foregroundStyle(Theme.attentionText)
                .fixedSize(horizontal: false, vertical: true)
        }
        HStack {
            if isConnecting { ProgressView().controlSize(.small) }
            Spacer()
            if showsCancel {
                Button("Cancel", role: .cancel) { finish() }
                    .keyboardShortcut(.cancelAction)
            }
            Button("Connect") { connect(method: tokenMethod) }
                .buttonStyle(GradientButtonStyle(size: .small))
                .keyboardShortcut(.defaultAction)
                .disabled(!canConnect || isConnecting)
        }
    }

    private var githubCLI: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                connect(method: .githubCLIImport)
            } label: {
                Label("Use my GitHub CLI login", systemImage: "terminal")
            }
            .buttonStyle(SecondaryButtonStyle(size: .compact))
            .disabled(isConnecting)
            .help("Runs `gh auth token` once and stores a copy of that token in your Keychain")
            Text("Reuses the account you're signed in to with `gh auth login` (its scopes, usually repo and read:org). Nothing is imported until you click.")
                .scaledFont(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var scopes: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Scopes").scaledFont(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            ForEach(ConnectGuide.scopes(for: kind, method: tokenMethod, wantsWrites: wantsWrites), id: \.self) { scope in
                Label {
                    Text(scope).scaledFont(.callout)
                } icon: {
                    Image(systemName: "checkmark.circle").foregroundStyle(Theme.mint)
                }
            }
            Text(ConnectGuide.writeNote(for: kind))
                .scaledFont(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground(Theme.surfaceSunken)
    }

    /// The method of the token field (GitHub's CLI import is a separate button).
    private var tokenMethod: AuthMethod {
        kind == .github ? .personalAccessToken : method
    }

    private var gitlabInstance: ProviderInstance? {
        guard kind == .gitlab else { return nil }
        return ConnectGuide.gitlabInstance(from: instanceURL)
    }

    private var canConnect: Bool {
        if kind == .gitlab, gitlabInstance == nil { return false }
        switch tokenMethod {
        case .githubCLIImport, .oauthDeviceFlow: return true
        case .bitbucketAPIToken: return !token.isEmpty && email.contains("@")
        case .personalAccessToken, .bitbucketAccessToken: return !token.isEmpty
        }
    }

    private func connect(method: AuthMethod) {
        let secret = method == .githubCLIImport || token.isEmpty ? nil : SecretValue(token)
        token = ""
        isConnecting = true
        let request = ConnectAccountRequest(kind: kind, method: method, instance: gitlabInstance, token: secret,
                                            email: method == .bitbucketAPIToken ? email : nil)
        Task {
            let result = await model.send(.connectAccount(request))
            isConnecting = false
            if result != nil { finish() }
        }
    }

    private func finish() {
        token = ""
        deviceWait?.cancel()
        deviceWait = nil
        onFinished()
    }

    // MARK: Browser sign-in (D118)

    private func startBrowserSignIn() {
        guard deviceStep == .idle else { return }
        deviceStep = .requesting
        let request = DeviceSignInRequest(kind: kind, wantsWrites: kind == .gitlab && wantsWrites)
        // One task for both steps, so Cancel or closing the form stops it wherever it is.
        deviceWait = Task {
            guard let prompt = await model.send(.beginDeviceSignIn(request))?.deviceSignIn, !Task.isCancelled else {
                if !Task.isCancelled { deviceStep = .idle }
                return
            }
            deviceStep = .waiting(prompt)
            let result = await model.send(.finishDeviceSignIn(id: prompt.id, label: nil))
            guard !Task.isCancelled else { return }
            deviceWait = nil
            if result != nil {
                finish()
            } else {
                deviceStep = .idle
            }
        }
    }

    private func cancelBrowserSignIn() {
        deviceWait?.cancel()
        deviceWait = nil
        deviceStep = .idle
    }
}

/// Provider-specific connection guidance (DECISIONS D8: PATs, GitHub CLI import, Atlassian API tokens; no app passwords).
nonisolated enum ConnectGuide {
    /// Whether the form leads with "Sign in with GitHub/GitLab" (D118): a client ID for the provider's hosted service
    /// in this build, and not demo mode (which never contacts providers). The preview simulates it.
    static func offersBrowserSignIn(kind: ProviderKind, configuration: AppConfiguration, mode: BackendMode) -> Bool {
        mode != .demo && kind != .bitbucketCloud && configuration.offersBrowserSignIn(for: kind.defaultInstance)
    }

    static func methods(for kind: ProviderKind) -> [AuthMethod] {
        switch kind {
        case .github: [.personalAccessToken, .githubCLIImport]
        case .gitlab: [.personalAccessToken]
        case .bitbucketCloud: [.bitbucketAPIToken, .bitbucketAccessToken]
        }
    }

    static func title(for method: AuthMethod) -> String {
        switch method {
        case .personalAccessToken: "Personal access token"
        case .githubCLIImport: "GitHub CLI"
        case .bitbucketAPIToken: "API token + email"
        case .bitbucketAccessToken: "Shared bot token"
        case .oauthDeviceFlow: "Sign in with browser"
        }
    }

    static func explanation(for kind: ProviderKind, method: AuthMethod) -> String {
        switch (kind, method) {
        case (.github, .githubCLIImport):
            "Reuse the account you're signed in to with the GitHub CLI. Nothing is imported until you click."
        case (.github, _):
            "A classic token with repo and read:org, or a fine-grained token limited to the repositories you review."
        case (.gitlab, _):
            "Create a personal access token on GitLab. read_api is enough to read merge requests, discussions and pipelines."
        case (.bitbucketCloud, .bitbucketAccessToken):
            "For a shared bot account: a workspace or repository access token signs in as a bot, not as you, so MergeCue finds none of your pull requests. Use an API token for your own inbox."
        case (.bitbucketCloud, _):
            "Create an Atlassian API token with Bitbucket scopes and enter your Atlassian account email. App passwords are deprecated and not supported."
        }
    }

    static func scopes(for kind: ProviderKind, method: AuthMethod, wantsWrites: Bool = false) -> [String] {
        switch kind {
        case .github:
            method == .githubCLIImport
                ? ["Uses the scopes of your gh session (usually repo, read:org)"]
                : ["Classic: repo, read:org", "Fine-grained: read access to Pull requests, Checks, Commit statuses, Contents, Metadata"]
        case .gitlab:
            wantsWrites ? ["api (read + replies and thread resolution)"] : ["read_api"]
        case .bitbucketCloud:
            ["read:user:bitbucket", "read:workspace:bitbucket", "read:repository:bitbucket", "read:pullrequest:bitbucket", "read:pipeline:bitbucket"]
        }
    }

    static func writeNote(for kind: ProviderKind) -> String {
        switch kind {
        case .github: "Replies and thread resolution use the same token (fine-grained: Pull requests set to Read and write) and stay off until you turn on remote writes for the account."
        case .gitlab: "Replies and thread resolution need the api scope. Request it only if you'll turn on remote writes."
        case .bitbucketCloud: "Replies need write:pullrequest:bitbucket. Add it only if you'll turn on remote writes."
        }
    }

    /// GitHub's fine-grained token page with read-only permissions filled in (GitHub ignores unknown parameters).
    static let githubReadOnlyTokenPage: URL = {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "github.com"
        components.path = "/settings/personal-access-tokens/new"
        components.queryItems = [
            URLQueryItem(name: "name", value: "MergeCue (read-only)"),
            URLQueryItem(name: "description", value: "Read-only access for MergeCue"),
            URLQueryItem(name: "pull_requests", value: "read"),
            URLQueryItem(name: "checks", value: "read"),
            URLQueryItem(name: "statuses", value: "read"),
            URLQueryItem(name: "contents", value: "read"),
            URLQueryItem(name: "metadata", value: "read"),
        ]
        return components.url ?? URL(fileURLWithPath: "/")
    }()

    static func tokenPage(for kind: ProviderKind, method: AuthMethod, wantsWrites: Bool = false, instance: ProviderInstance? = nil) -> URL? {
        switch (kind, method) {
        case (.github, _):
            return URL(string: "https://github.com/settings/tokens/new?scopes=repo,read:org&description=MergeCue")
        case (.gitlab, _):
            let base = (instance ?? .gitlabCom).webURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return URL(string: "\(base)/-/user_settings/personal_access_tokens?name=MergeCue&scopes=\(wantsWrites ? "api" : "read_api")")
        case (.bitbucketCloud, .bitbucketAccessToken):
            return URL(string: "https://support.atlassian.com/bitbucket-cloud/docs/access-tokens/")
        case (.bitbucketCloud, _):
            return URL(string: "https://id.atlassian.com/manage-profile/security/api-tokens")
        }
    }

    /// Why the instance field can't be used, or nil (F7: plain http is refused with a message, not a silent
    /// disabled button; an empty field says nothing yet).
    static func instanceProblem(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || gitlabInstance(from: trimmed) != nil { return nil }
        if trimmed.lowercased().hasPrefix("http://") { return MergeCueEngine.httpsOnlyMessage }
        return "Enter the address of your GitLab, like https://gitlab.example.com (no path)."
    }

    /// `https://gitlab.example.com` → a GitLab instance (API at `/api/v4`); nil unless it is a plain https URL.
    static func gitlabInstance(from text: String) -> ProviderInstance? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard let url = URL(string: trimmed), url.scheme?.lowercased() == "https", let host = url.host(), !host.isEmpty,
              url.path().isEmpty, url.query() == nil, url.user() == nil else { return nil }
        if host.lowercased() == "gitlab.com" { return .gitlabCom }
        return ProviderInstance(kind: .gitlab, webURL: url, apiURL: url.appending(path: "api/v4"))
    }
}
