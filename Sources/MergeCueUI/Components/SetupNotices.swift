import SwiftUI

/// A calm setup notice (accent tint, not a warning): symbol, title, plain steps, one primary button and a close
/// button for this launch. Shown at the top of the main window's banner corner, the popover and the setup assistant.
struct SetupNoticeCard: View {
    let symbol: String
    let title: String
    let message: String
    let buttonTitle: String
    let buttonHelp: String
    let action: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .scaledFont(.system(size: 20, weight: .regular))
                .foregroundStyle(Theme.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .scaledFont(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(message)
                    .scaledFont(.callout)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(buttonTitle, action: action)
                    .buttonStyle(GradientButtonStyle(size: .small))
                    .help(buttonHelp)
                    .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                withAnimation(Motion.smooth) { dismiss() }
            } label: {
                Image(systemName: "xmark")
                    .scaledFont(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(minWidth: 18, minHeight: 18)
            }
            .buttonStyle(PlainRowButtonStyle())
            .accessibilityLabel("Close until MergeCue opens again")
        }
        .padding(.horizontal, Theme.cardPadding)
        .padding(.vertical, 12)
        .cardSurface(tint: Theme.accent)
        .floatingBacking()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

/// The setup notices in priority order: "Move MergeCue to Applications" (F2, D123), then "Install the Command Line
/// Tools" (F6). At most one shows at a time, so the corner never stacks two calls to action.
struct SetupNoticeBanner: View {
    let model: AppModel

    var body: some View {
        if model.showsMoveToApplications {
            SetupNoticeCard(
                symbol: "arrow.down.app", title: InstallLocationCopy.title,
                message: InstallLocationCopy.body(model.installLocation),
                buttonTitle: InstallLocationCopy.showInFinder, buttonHelp: InstallLocationCopy.showInFinderHelp,
                action: { model.showMoveToApplicationsInFinder() }, dismiss: { model.dismissMoveToApplications() }
            )
        } else if model.showsGitNotice {
            SetupNoticeCard(
                symbol: "wrench.and.screwdriver", title: GitNoticeCopy.title, message: GitNoticeCopy.body,
                buttonTitle: GitNoticeCopy.install, buttonHelp: GitNoticeCopy.installHelp,
                action: { model.installCommandLineTools() }, dismiss: { model.dismissGitNotice() }
            )
        }
    }
}
