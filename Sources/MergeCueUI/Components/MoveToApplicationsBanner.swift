import SwiftUI

/// "Move MergeCue to Applications" (bundle audit F2, D123): shown while the app runs from the disk image or a
/// translocated copy, at the top of the main window, the popover and the setup assistant. One primary button
/// ("Show in Finder"), a close button for this launch. Calm: an accent tint, not a warning.
struct MoveToApplicationsBanner: View {
    let model: AppModel

    var body: some View {
        if model.showsMoveToApplications {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "arrow.down.app")
                    .scaledFont(.system(size: 20, weight: .regular))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(InstallLocationCopy.title)
                        .scaledFont(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(InstallLocationCopy.body(model.installLocation))
                        .scaledFont(.callout)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(InstallLocationCopy.showInFinder) { model.showMoveToApplicationsInFinder() }
                        .buttonStyle(GradientButtonStyle(size: .small))
                        .help(InstallLocationCopy.showInFinderHelp)
                        .padding(.top, 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    withAnimation(Motion.smooth) { model.dismissMoveToApplications() }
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
            .glassCard(tint: Theme.accent)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(InstallLocationCopy.title)
        }
    }
}
