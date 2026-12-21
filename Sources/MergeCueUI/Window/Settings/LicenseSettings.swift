import MergeCueCore
import MergeCueLicensing
import SwiftUI

/// Settings › License (D104): state and days left, Buy Pro, "I've paid", and the license code to move Pro to
/// another Mac. Calm: nothing here blocks the inbox.
struct LicenseSettings: View {
    let model: AppModel
    @State private var codeToAdopt = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Card("Your plan", systemImage: "checkmark.seal") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(LicenseCopy.status(model.licenseState))
                            .scaledFont(.headline)
                            .foregroundStyle(Theme.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        if model.isCheckingLicense { ProgressView().controlSize(.small) }
                    }
                    if model.licenseCheckFailed {
                        Label("MergeCue couldn't reach the license server. The last answer still applies.", systemImage: "wifi.exclamationmark")
                            .scaledFont(.caption)
                            .foregroundStyle(Theme.attentionText)
                    }
                    Text(LicenseCopy.proAdds(model.state.agentIntegration))
                        .scaledFont(.callout)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Free always keeps one account, the inbox, boards, notifications and copy-paste prompts.")
                        .scaledFont(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.licensingEnabled, !model.licenseState.isPaidPro {
                        // One primary button per bar: Buy Pro; "I've paid" checks again.
                        HStack(spacing: 10) {
                            Button("Buy Pro…") { Task { await model.buyPro() } }
                                .buttonStyle(GradientButtonStyle(size: .small))
                                .help("Opens the checkout in your browser with this Mac's license code")
                            Button("I've Paid") { Task { await model.refreshLicense() } }
                                .buttonStyle(SecondaryButtonStyle(size: .small))
                                .disabled(model.isCheckingLicense)
                                .help("Checks your purchase again")
                            Spacer()
                        }
                    } else if model.licensingEnabled {
                        HStack {
                            Button("Check Again") { Task { await model.refreshLicense() } }
                                .buttonStyle(SecondaryButtonStyle(size: .small))
                                .disabled(model.isCheckingLicense)
                            Spacer()
                        }
                    }
                }
            }
            if model.licensingEnabled {
                licenseCodeCard
            }
        }
    }

    private var licenseCodeCard: some View {
        Card("License code", systemImage: "key.horizontal") {
            VStack(alignment: .leading, spacing: 10) {
                Text("An anonymous code, not linked to your accounts or e-mail. Paste it on another Mac to move Pro there.")
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Text(model.licenseCode ?? "Not available")
                        .scaledFont(.callout.monospaced())
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 8)
                    Button("Copy") { model.copyLicenseCode() }
                        .buttonStyle(SecondaryButtonStyle(size: .small))
                        .disabled(model.licenseCode == nil)
                }
                Divider()
                HStack(spacing: 10) {
                    TextField("Paste a license code from another Mac", text: $codeToAdopt)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(adopt)
                    Button("Use Code", action: adopt)
                        .buttonStyle(SecondaryButtonStyle(size: .small))
                        .disabled(codeToAdopt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isCheckingLicense)
                }
            }
        }
    }

    private func adopt() {
        let code = codeToAdopt
        Task {
            if await model.adoptLicenseCode(code) { codeToAdopt = "" }
        }
    }
}

/// The small trial banner (days left, trial ended, couldn't verify). Never blocks: one link to the License pane and
/// a close button for this launch.
struct LicenseBanner: View {
    let model: AppModel

    var body: some View {
        if model.licensingEnabled, !model.licenseBannerDismissed,
           let text = LicenseCopy.banner(model.licenseState, checkFailed: model.licenseCheckFailed)
        {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal")
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Text(text)
                    .scaledFont(.callout)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button("See Pro") { model.showSettings(.license) }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                    .fixedSize()
                Button {
                    model.licenseBannerDismissed = true
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.textSecondary)
                .accessibilityLabel("Hide until next launch")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .glassShape(SmoothRect(), interactive: false, fallback: Theme.surfaceRaised)
            .accessibilityElement(children: .contain)
        }
    }
}
