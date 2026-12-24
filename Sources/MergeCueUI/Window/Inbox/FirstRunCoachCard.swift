import MergeCueCore
import SwiftUI

/// The Inbox's "what next" card after the setup assistant (B1): one sentence on the first useful action for the
/// chosen agent integration. Dismissible; shown for this launch only.
struct FirstRunCoachCard: View {
    let model: AppModel

    var body: some View {
        let integration = model.state.agentIntegration
        CardView {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: integration.allowsAI ? "sparkles" : "checkmark.bubble")
                    .scaledFont(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 22)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(FirstRunCoachCopy.title(integration))
                        .scaledFont(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(FirstRunCoachCopy.body(integration))
                        .scaledFont(.system(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button("Got It") {
                    withAnimation(Motion.smooth) { model.dismissFirstRunCoach() }
                }
                .buttonStyle(SecondaryButtonStyle(size: .small))
                .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
    }
}
