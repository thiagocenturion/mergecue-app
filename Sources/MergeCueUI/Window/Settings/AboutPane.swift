import AppKit
import SwiftUI

// Settings › About: version, the bundled acknowledgements and the legal links (docs/legal/app-notices.md §3).

struct AboutPane: View {
    let model: AppModel

    private var configuration: AppConfiguration { model.configuration }

    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: AboutPane.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 112, height: 112)
                .accessibilityLabel("MergeCue app icon")
            Text("MergeCue")
                .scaledFont(.largeTitle.weight(.semibold))
            Text("PRs move forward. You stay in flow.")
                .scaledFont(.title3)
                .foregroundStyle(Theme.textSecondary)
            Text(configuration.versionText)
                .scaledFont(.callout.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .textSelection(.enabled)
            if model.updatesConfigured {
                UpdateCheckRow(model: model)
                    .padding(.top, 2)
            }
            if model.mode != .live {
                ModeBadge(mode: model.mode)
                Text(model.mode.explanation)
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Text("GitHub, GitLab and Bitbucket Cloud in one place. See what needs you, and hand review comments and CI failures to the agent you already use.")
                .scaledFont(.callout)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: 440)
                .padding(.top, 6)
            if let copyright = configuration.copyright {
                Text(copyright)
                    .scaledFont(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 10)
            }
            legalLinks
                .padding(.top, configuration.copyright == nil ? 10 : 0)
            Text(AboutCopy.trademarks)
                .scaledFont(.caption)
                .foregroundStyle(Theme.textTertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    /// Acknowledgements (always: the notices ship in the app), then the web pages when the site is configured.
    private var legalLinks: some View {
        HStack(spacing: 16) {
            Button("Acknowledgements") { model.showAcknowledgements() }
            if let legal = configuration.legal {
                Button("License Agreement") { model.openAppLink(legal.eula) }
                Button("Privacy Policy") { model.openAppLink(legal.privacy) }
                Button("Terms of Service") { model.openAppLink(legal.terms) }
            }
        }
        .buttonStyle(.link)
        .scaledFont(.caption)
    }

    /// The running app's icon (`NSApp.applicationIconImage`); falls back to the approved icon shipped with the UI module.
    static var icon: NSImage {
        if Bundle.main.bundleURL.pathExtension == "app", let icon = NSApp?.applicationIconImage { return icon }
        return AppIconImage.image ?? NSApp?.applicationIconImage ?? NSImage()
    }
}

/// Fixed legal copy (docs/legal/app-notices.md). Pure, so tests read it.
enum AboutCopy {
    static let trademarks = "GitHub, GitLab and Bitbucket are trademarks of their respective owners. MergeCue is not affiliated with them."
    static let acknowledgementsHeader = "MergeCue is built on these open-source projects. Thank you to their authors. Each is used under its own license, shown in full below."
}

/// The bundled third-party notices, selectable and monospaced, with Done (the only primary).
struct AcknowledgementsSheet: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Acknowledgements")
                .scaledFont(.system(size: 18, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text(AboutCopy.acknowledgementsHeader)
                .scaledFont(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ScrollView {
                Text(ThirdPartyNotices.text ?? "The notices file is missing from this build.")
                    .scaledFont(.caption.monospaced())
                    .foregroundStyle(Theme.textPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .frame(minHeight: 320, maxHeight: 460)
            .cardBackground(Theme.surfaceSunken, radius: 10)
            .accessibilityLabel("Third-party notices")
            HStack(spacing: 10) {
                Spacer()
                if let legal = model.configuration.legal {
                    Button("View on the Web") { model.openAppLink(legal.acknowledgements) }
                        .buttonStyle(SecondaryButtonStyle(size: .small))
                }
                Button("Done") {
                    model.showsAcknowledgements = false
                    dismiss()
                }
                .buttonStyle(GradientButtonStyle(size: .small))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 680)
        .background(Theme.panel)
    }
}

/// About › Check for Updates: the button, the result line, and Download (the only primary) with Release Notes.
struct UpdateCheckRow: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 8) {
            if case .checked(let result) = model.updateStatus {
                Text(UpdateCopy.result(result))
                    .scaledFont(.caption)
                    .foregroundStyle(result == .failed ? Theme.waitingText : Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: 10) {
                if case .checked(.available(let offer)) = model.updateStatus {
                    Button("Download") { model.downloadUpdate(offer) }
                        .buttonStyle(GradientButtonStyle(size: .small))
                        .help("Opens the download page in your browser. MergeCue never installs anything by itself.")
                    if offer.releaseNotesURL != nil {
                        Button("Release Notes") { model.openReleaseNotes(offer) }
                            .buttonStyle(SecondaryButtonStyle(size: .small))
                    }
                } else {
                    Button("Check for Updates") { Task { await model.checkForUpdates() } }
                        .buttonStyle(SecondaryButtonStyle(size: .small))
                        .disabled(model.updateStatus == .checking)
                    if model.updateStatus == .checking { ProgressView().controlSize(.small) }
                }
            }
        }
    }
}

/// The calm bottom-right banner an automatic check shows (no alert). Closing it remembers the build.
struct UpdateBanner: View {
    let model: AppModel

    var body: some View {
        if let offer = model.updateBanner {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.circle")
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Text(UpdateCopy.banner(offer))
                    .scaledFont(.callout)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button("Download") { model.downloadUpdate(offer) }
                    .buttonStyle(SecondaryButtonStyle(size: .small))
                    .fixedSize()
                    .help("Opens the download page in your browser")
                Button {
                    model.dismissUpdateBanner()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.textSecondary)
                .accessibilityLabel("Don't show this version again")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .glassShape(SmoothRect(), interactive: false, fallback: Theme.surfaceRaised)
            .accessibilityElement(children: .contain)
        }
    }
}
