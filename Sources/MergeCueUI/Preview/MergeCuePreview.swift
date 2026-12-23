import Foundation
import MergeCueCore
import MergeCueRuntime
import SwiftUI

/// Entry points for the synthetic preview (app shell without the engine, SwiftUI previews, snapshots, tests).
public enum MergeCuePreview {
    /// A live-clock preview backend. The UI shows a persistent "Preview data" badge.
    public nonisolated static func makeBackend(variant: PreviewVariant = .standard) -> any AppBackend {
        PreviewBackend(variant: variant)
    }

    /// A preview backend frozen at `now` (reproducible snapshots and tests).
    public nonisolated static func makeBackend(variant: PreviewVariant, now: Date) -> any AppBackend {
        PreviewBackend(variant: variant, now: { now })
    }

    /// The initial state of a variant at `now`.
    public nonisolated static func makeState(variant: PreviewVariant, now: Date) -> AppState {
        PreviewBackend.initialState(variant: variant, now: now)
    }

    /// A ready-to-render model with a frozen clock and no side effects (snapshots). The greeting uses
    /// `userFullName` (the Mac user's name by default, like the app).
    public static func makeModel(variant: PreviewVariant = .standard, now: Date = referenceDate(),
                                 userFullName: String? = NSFullUserName()) -> AppModel {
        let model = AppModel(backend: makeBackend(variant: variant, now: now), initialState: makeState(variant: variant, now: now),
                             environment: .fixed(now: now, userFullName: userFullName))
        for (id, excerpt) in PreviewBackend.logExcerpts(variant: variant, now: now) {
            model.seedLogExcerpt(excerpt, checkID: id)
        }
        return model
    }

    /// The connect-account sheet on its own (snapshots).
    public static func connectAccountSheet(model: AppModel, kind: ProviderKind) -> some View {
        ConnectAccountSheet(model: model, kind: kind)
    }

    /// The connect sheet with browser sign-in configured (sample client IDs, D118); `deviceCode` opens it on the
    /// device-code step with a sample code.
    public static func browserSignInSheet(model: AppModel, kind: ProviderKind, deviceCode: Bool) -> some View {
        model.configuration.oauthClientIDs = OAuthClientIDs(github: "Ov23liPreviewOnly00", gitlab: "preview0000000000gitlab")
        return ConnectAccountSheet(model: model, kind: kind, devicePrompt: deviceCode ? .sample(kind: kind, now: model.now) : nil)
    }

    /// The setup assistant at step `step` (0 welcome, 1 accounts, 2 AI choice) on its own (snapshots); `githubForm`
    /// opens GitHub's connect form on the accounts step.
    public static func onboarding(model: AppModel, step: Int, githubForm: Bool = false) -> some View {
        OnboardingView(model: model, initialStep: OnboardingStep(rawValue: step) ?? .welcome,
                       expanded: githubForm ? .github : nil)
    }

    /// The filter panel of a board screen, or of the Inbox without a key, on its own (snapshots, D152).
    @ViewBuilder
    public static func filterPanel(model: AppModel, key: BoardKey?) -> some View {
        switch key {
        case .reviews?:
            FilterPanel(sections: model.filterSections(.reviews), canClear: !model.appliedFilters(.reviews).isEmpty, onClear: {}) { EmptyView() }
        case .pullRequests?:
            FilterPanel(sections: model.filterSections(.pullRequests), canClear: !model.appliedFilters(.pullRequests).isEmpty, onClear: {}) {
                ArchivedFilterToggle(model: model)
            }
        case nil:
            FilterPanel(sections: model.inboxFilterSections(), canClear: !model.inboxAppliedFilters().isEmpty, onClear: {}) {
                HideClearedToggle(model: model)
            }
        }
    }

    /// The approval sheet for `preview` on its own (snapshots).
    public static func approvalSheet(model: AppModel, preview: ActionPreview) -> some View {
        ApprovalSheet(model: model, preview: preview)
    }

    /// The prompt editor sheet (D88) on its own (snapshots). `typing` is typed at the end of the prompt once it
    /// appears, as the owner would, so the variable suggestions open.
    public static func promptEditorSheet(model: AppModel, scenario: PromptScenario, name: String, body: String, typing: String? = nil) -> some View {
        PromptEditorSheet(model: model, prompt: SavedPrompt(scenario: scenario, name: name, body: body, updatedAt: model.now),
                          isNew: false, simulatedTyping: typing)
    }

    /// Today at 13:45 local time: the frozen "now" of snapshots (so "Rate limited until 14:05" reads naturally).
    public nonisolated static func referenceDate(calendar: Calendar = .current) -> Date {
        let base = calendar.date(from: DateComponents(year: 2026, month: 9, day: 28)) ?? Date(timeIntervalSince1970: 1_790_000_000)
        return calendar.date(bySettingHour: 13, minute: 45, second: 0, of: base) ?? base
    }
}
