import MergeCueCore
import SwiftUI

/// "Sign in with GitHub/GitLab" before the code exists (D118): the primary button, what it asks for, and (GitLab)
/// the write-scope choice. Shown only when the build has a client ID for the provider.
struct BrowserSignInStart: View {
    let kind: ProviderKind
    @Binding var wantsWrites: Bool
    /// Gradient when it is the form's primary; secondary once the owner opened "Other ways to connect".
    var isPrimary: Bool
    var isRequesting: Bool
    var start: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if kind == .gitlab {
                Toggle("I want MergeCue to post replies and resolve threads (asks for the api scope)", isOn: $wantsWrites)
                    .scaledFont(.callout)
            }
            HStack(spacing: 10) {
                signInButton
                if isRequesting { ProgressView().controlSize(.small) }
            }
            Text(DeviceSignInCopy.signInCaption(kind, wantsWrites: wantsWrites))
                .scaledFont(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if kind == .gitlab {
                Text(DeviceSignInCopy.gitlabHostedOnly)
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var signInButton: some View {
        let label = Label(DeviceSignInCopy.signInTitle(kind), systemImage: "person.badge.key")
        if isPrimary {
            Button(action: start) { label }
                .buttonStyle(GradientButtonStyle(size: .regular))
                .disabled(isRequesting)
                .accessibilityHint("Shows a code to enter on \(DeviceSignInCopy.providerName(kind)) in your browser")
        } else {
            Button(action: start) { label }
                .buttonStyle(SecondaryButtonStyle(size: .compact))
                .disabled(isRequesting)
        }
    }
}

/// The device-code step: the code big enough to read across the room, Copy, "Open GitHub" (the only thing that
/// opens the browser), the wait, the expiry countdown and Cancel.
struct DeviceCodeStep: View {
    let prompt: DeviceSignInPrompt
    /// Frozen clock for snapshots; nil = live countdown.
    var now: Date?
    var showsCancel: Bool
    var copy: () -> Void
    var open: () -> Void
    var cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(DeviceSignInCopy.codeHeadline(prompt.kind)).scaledFont(.headline)
            HStack(alignment: .center, spacing: 12) {
                Text(prompt.userCode)
                    .scaledFont(.system(size: 30, weight: .semibold, design: .monospaced))
                    .tracking(3)
                    .textSelection(.enabled)
                    .accessibilityLabel("Code \(prompt.userCode.map(String.init).joined(separator: " "))")
                Spacer(minLength: 8)
                Button(action: copy) {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                .buttonStyle(SecondaryButtonStyle(size: .compact))
                .help("Copies the code to paste on the page")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardBackground(Theme.surfaceSunken)
            Text("Click \(DeviceSignInCopy.openTitle(prompt.kind)), enter the code and approve MergeCue. This finishes by itself.")
                .scaledFont(.callout)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(DeviceSignInCopy.waiting).scaledFont(.callout)
                Spacer(minLength: 8)
                countdown
            }
            Label("Asks for \(prompt.scopes.joined(separator: ", ")). \(DeviceSignInCopy.keychainNote)", systemImage: "lock.shield")
                .scaledFont(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if prompt.isSimulated {
                Label("Preview data: the code is a sample and nothing is sent to \(DeviceSignInCopy.providerName(prompt.kind)).", systemImage: "info.circle")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.attentionText)
            }
            HStack(spacing: 10) {
                Spacer()
                if showsCancel {
                    Button("Cancel", role: .cancel, action: cancel)
                        .keyboardShortcut(.cancelAction)
                }
                Button(action: open) {
                    Label(DeviceSignInCopy.openTitle(prompt.kind), systemImage: "arrow.up.forward.app")
                }
                .buttonStyle(GradientButtonStyle(size: .small))
                .keyboardShortcut(.defaultAction)
                .help(prompt.verificationURL.absoluteString)
            }
        }
    }

    @ViewBuilder
    private var countdown: some View {
        if let now {
            countdownText(now)
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                countdownText(context.date)
            }
        }
    }

    private func countdownText(_ date: Date) -> some View {
        let remaining = prompt.expiresAt.timeIntervalSince(date)
        return Text(DeviceSignInCopy.expiry(remaining))
            .scaledFont(.caption)
            .monospacedDigit()
            .foregroundStyle(remaining < 60 ? Theme.attentionText : Theme.textSecondary)
    }
}

extension AppModel {
    /// Opens a device sign-in's verification page: only https on the provider's hosted service (the runtime already
    /// refused anything else), so it opens without the unknown-host confirmation.
    func openDeviceVerificationPage(_ prompt: DeviceSignInPrompt) {
        let expectedHost = prompt.kind.defaultInstance.webURL.host(percentEncoded: false)?.lowercased()
        guard let url = WebLinkPolicy.webURL(prompt.verificationURL), url.scheme?.lowercased() == "https",
              url.host(percentEncoded: false)?.lowercased() == expectedHost else {
            openLink(prompt.verificationURL)
            return
        }
        environment.openURL(url)
    }
}
