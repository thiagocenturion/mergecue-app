import MergeCueCore
import MergeCueLicensing

/// How the owner works with agents, for the use cases a guide shows: over MCP, by copying prompts, or without AI.
nonisolated enum GuideMode: Sendable, Hashable, CaseIterable {
    case mcp, prompts, noAI
}

/// One use case of a screen's guide: a title, one or two short sentences and a looping video of it.
nonisolated struct ScreenGuideCase: Sendable, Hashable, Identifiable {
    /// The video's name: `guide-<clip>-light.mp4` / `-dark.mp4` and their stills in Resources/Guides.
    var clip: String
    var title: String
    var text: String
    /// Marked "Pro" when the owner's plan doesn't include it.
    var feature: ProFeature?

    var id: String { clip }
}

/// What a main window screen is for, shown the first time the owner opens it and again from the "?" button (D132).
/// The videos are recorded from the website's scenes (`docs/launch/gtm/capture-loops.mjs --guides`), so both always
/// show the same thing. Two to four use cases per screen; only what works with the owner's setup.
nonisolated struct ScreenGuide: Sendable, Hashable, Identifiable {
    var screen: MainScreen
    var headline: String
    var cases: [ScreenGuideCase]

    var id: String { screen.rawValue }

    /// nil when the screen has nothing to show for `mode` (Tasks and Rules without AI).
    static func make(for screen: MainScreen, mode: GuideMode) -> ScreenGuide? {
        let cases = cases(for: screen, mode: mode)
        return cases.isEmpty ? nil : ScreenGuide(screen: screen, headline: headline(screen), cases: cases)
    }

    private static func headline(_ screen: MainScreen) -> String {
        switch screen {
        case .inbox: "Everything that needs you, in one place"
        case .reviews: "Review your teammates' work"
        case .changeRequests: "Get your own work merged"
        case .tasks: "Check your agent's work before it goes anywhere"
        case .rules: "Teach it once"
        case .settings: "Make MergeCue work your way"
        }
    }

    private static func cases(for screen: MainScreen, mode: GuideMode) -> [ScreenGuideCase] {
        switch (screen, mode) {
        case (.inbox, .mcp): [needsYou, handoff, notifications]
        case (.inbox, .prompts): [needsYou, handoffPrompt, notifications]
        case (.inbox, .noAI): [needsYou, notifications]
        case (.reviews, .mcp): [reviewAI, providers, threads]
        case (.reviews, .prompts): [reviewAIPrompt, providers, threads]
        case (.reviews, .noAI): [providers, threads]
        case (.changeRequests, .mcp): [fixAll(mcp: true), redCI(mcp: true), threads]
        case (.changeRequests, .prompts): [fixAll(mcp: false), redCI(mcp: false), threads]
        case (.changeRequests, .noAI): [threads, providers]
        case (.tasks, .mcp): [patch, sendBack, checkout, approve]
        case (.tasks, .prompts): [handoffPrompt, approve]
        case (.rules, .mcp): [rule, ruleProposal]
        case (.rules, .prompts): [rule]
        case (.tasks, .noAI), (.rules, .noAI): []
        case (.settings, .mcp), (.settings, .prompts): [skills, digest, quietHours]
        case (.settings, .noAI): [digest, quietHours]
        }
    }

    // MARK: Use cases

    private static let needsYou = ScreenGuideCase(
        clip: "needs-you", title: "See only what needs you",
        text: "Requested changes, questions and red pipelines land in one short list, grouped by pull request. The menu bar shows the same list."
    )
    private static let handoff = ScreenGuideCase(
        clip: "handoff", title: "Hand a comment to your agent",
        text: "Choose Fix now on a comment. Your agent claims the task, and you follow each step here until the patch is ready."
    )
    private static let handoffPrompt = ScreenGuideCase(
        clip: "handoff-prompt", title: "Copy the prompt, paste the answer",
        text: "MergeCue writes the full prompt for any coding agent. Paste the agent's answer back here to review it."
    )
    private static let notifications = ScreenGuideCase(
        clip: "notifications", title: "Get notified once",
        text: "One notification per pull request, not one per event. Click it and MergeCue opens on that item."
    )
    private static let reviewAI = ScreenGuideCase(
        clip: "review-ai", title: "Let your agent read it first",
        text: "Review with AI brings findings back as draft comments on the exact lines. Edit or discard them, then post the ones you approve."
    )
    private static let reviewAIPrompt = ScreenGuideCase(
        clip: "review-ai-prompt", title: "Let your agent read it first",
        text: "Review with AI writes the full prompt. Paste the findings back and they become draft comments you edit, discard or post."
    )
    private static let providers = ScreenGuideCase(
        clip: "providers", title: "Keep three providers in one list",
        text: "GitHub, GitLab and Bitbucket sit side by side. The same number on two services stays two items."
    )
    private static let threads = ScreenGuideCase(
        clip: "thread", title: "Read threads without the browser",
        text: "Every thread comes with its file, its line and the code around it."
    )
    private static let patch = ScreenGuideCase(
        clip: "patch", title: "Read the whole patch",
        text: "The changed files, the tests your agent ran and its summary are on one screen."
    )
    private static let sendBack = ScreenGuideCase(
        clip: "send-back", title: "Send it back with notes",
        text: "Not quite right? Say what to change. Your agent gets your notes with the task and comes back with a better patch."
    )
    private static let checkout = ScreenGuideCase(
        clip: "checkout", title: "Apply it to your branch",
        text: "The files change in your working tree. The commit, the message and the push are yours."
    )
    private static let approve = ScreenGuideCase(
        clip: "approve", title: "Approve the exact words",
        text: "You read each reply exactly as it will be posted, then send it. Nothing is posted without your approval."
    )
    private static let rule = ScreenGuideCase(
        clip: "rule", title: "Turn a habit into a rule",
        text: "Pick what happens and where, and MergeCue creates the task for you every time.", feature: .rules
    )
    private static let ruleProposal = ScreenGuideCase(
        clip: "rule-proposal", title: "Let your agent suggest one",
        text: "Your agent can propose a rule. It does nothing until you activate it.", feature: .rules
    )
    private static let skills = ScreenGuideCase(
        clip: "prompts", title: "Use your own skills in prompts",
        text: "Type / in the prompt editor to add a skill from Claude Code or Codex. MergeCue reads them only after you allow it."
    )
    private static let digest = ScreenGuideCase(
        clip: "digest", title: "Start with a morning digest",
        text: "One quiet notification with what needs you. When nothing does, it stays silent."
    )
    private static let quietHours = ScreenGuideCase(
        clip: "quiet", title: "Set quiet hours",
        text: "Alerts stop while your Inbox keeps filling up."
    )

    private static func fixAll(mcp: Bool) -> ScreenGuideCase {
        ScreenGuideCase(
            clip: "fix-all", title: "Fix several comments at once",
            text: "Fix all lists the open comments and failing checks. Uncheck what you don't want, and the rest becomes one task. "
                + (mcp ? "You get a reply for each comment." : "Copy one prompt and paste the answer back. The live progress in the video needs MCP."),
            feature: .fixAllFeedback
        )
    }

    private static func redCI(mcp: Bool) -> ScreenGuideCase {
        ScreenGuideCase(
            clip: "red-ci", title: "Find out why CI is red",
            text: "MergeCue keeps the lines of the log that matter. "
                + (mcp ? "Investigate with AI brings back the cause and a patch."
                       : "Investigate with AI writes the prompt, and you paste the answer back. The live progress in the video needs MCP.")
        )
    }
}
