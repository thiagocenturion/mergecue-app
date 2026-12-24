import MergeCueCore
import SwiftUI

/// Under a thread of your own pull request (D76): hand it to your coding agent to address it, or to cover it with
/// tests. Both open the AI side panel for this thread. A resolved thread only offers tests.
struct ThreadAIActions: View {
    let model: AppModel
    let changeRequest: ChangeRequestKey
    let thread: ReviewThread

    var body: some View {
        let active = model.reviewHandoff?.thread?.thread == thread.key ? model.reviewHandoff?.thread?.goal : nil
        HStack(spacing: 8) {
            ForEach(goals, id: \.self) { goal in
                Button {
                    model.startThreadAI(changeRequest, thread: thread.key, goal: goal)
                } label: {
                    Label(goal.title, systemImage: goal.symbol)
                }
                .buttonStyle(SecondaryButtonStyle(size: .small))
                .overlay {
                    if active == goal {
                        Capsule(style: .circular).strokeBorder(Theme.accent, lineWidth: 1.5).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .help(goal == .address ? "Hand this thread to your coding agent to make the change it asks for"
                                       : "Hand this thread to your coding agent to write tests for it")
                .accessibilityAddTraits(active == goal ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
    }

    private var goals: [ThreadAIGoal] {
        thread.isResolved == true ? [.tests] : ThreadAIGoal.allCases
    }
}
