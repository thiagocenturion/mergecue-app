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
                        if let legal = model.configuration.legal {
                            LegalText(model: model, markdown: LegalCopy.checkoutConsent(legal))
                        }
                    } else if model.licensingEnabled {
                        HStack(spacing: 10) {
                            Button("Check Again") { Task { await model.refreshLicense() } }
                                .buttonStyle(SecondaryButtonStyle(size: .small))
                                .disabled(model.isCheckingLicense)
                            if LicenseCopy.offersManageSubscription(model.licenseState) {
                                Button("Manage Subscription…") { Task { await model.manageSubscription() } }
                                    .buttonStyle(SecondaryButtonStyle(size: .small))
                                    .help("Cancel, update your payment method or ask for a refund on Paddle's site.")
                            }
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
                Text(LegalCopy.licenseCode)
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let legal = model.configuration.legal {
                    Button("Privacy Policy") { model.openAppLink(legal.privacy) }
                        .buttonStyle(.link)
                        .scaledFont(.caption)
                }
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

/// Legal copy in the app (docs/legal/app-notices.md, final wording). Pure, so tests read it.
enum LegalCopy {
    /// Paddle's buyer portal: find the order, cancel, update the card, ask for a refund. Fixed, not configurable.
    static let paddleBuyerPortal = URL(staticString: "https://paddle.net")

    static let licenseCode = "An anonymous code, not linked to your accounts or e-mail. Paste it on another Mac to move Pro there. "
        + "It is the only thing MergeCue sends to check your license."

    /// Under Buy Pro: the merchant of record and the terms the buyer agrees to, as Markdown links.
    static func checkoutConsent(_ legal: LegalLinks) -> String {
        "Sold by Paddle.com, our reseller and merchant of record. By buying, you agree to the [Terms of Service](\(legal.terms.absoluteString)) "
            + "and the [License Agreement](\(legal.eula.absoluteString)). Full refund within 30 days, see the "
            + "[Refund Policy](\(legal.refund.absoluteString))."
    }

    /// The Welcome step's footer: not a checkbox, not a gate.
    static func welcomeAgreement(_ legal: LegalLinks) -> String {
        "By using MergeCue you agree to the [Terms of Service](\(legal.terms.absoluteString)) and the "
            + "[License Agreement](\(legal.eula.absoluteString)). [Privacy Policy](\(legal.privacy.absoluteString))"
    }
}

/// A caption with Markdown links that open through `openAppLink` (our own https pages only).
struct LegalText: View {
    let model: AppModel
    var markdown: String

    var body: some View {
        Text((try? AttributedString(markdown: markdown)) ?? AttributedString(markdown))
            .scaledFont(.caption)
            .foregroundStyle(Theme.textSecondary)
            .tint(Theme.accent)
            .fixedSize(horizontal: false, vertical: true)
            .environment(\.openURL, OpenURLAction { url in
                model.openAppLink(url)
                return .handled
            })
    }
}
