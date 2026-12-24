// mergecue-snapshots — visual QA for MergeCueUI with synthetic preview data.
//
//   swift run mergecue-snapshots                 Render every screen (light + dark) to docs/evidence/snapshots/
//   swift run mergecue-snapshots --out <dir>     … to another directory
//   swift run mergecue-snapshots --only popover  Render scenes whose name contains "popover"
//   swift run mergecue-snapshots --app [variant] Run the app interactively with preview data
//                                                (variants: standard, authExpired, allCaughtUp, noAccounts, marketing)
//   swift run mergecue-snapshots --no-engine-demo  Skip the engine-demo-* set
//   swift run -c release mergecue-snapshots --bench  Time list derivations and scrolling (variant large, Bench.swift)
//   swift run -c release mergecue-snapshots --bench-card  Time building one Inbox card (CardBench.swift)
//   swift run -c release mergecue-snapshots --bench-detail  Time switching the selected PR/MR or inbox item (DetailBench.swift)
//   swift run -c release mergecue-snapshots --probe  Reviews board with 100+ review PRs: open, scroll, select, mark (PerfProbe.swift)
//
// Preview scenes are labeled "Preview data". The engine-demo-* scenes run the real engine and adapters over the
// bundled demo fixtures (MergeCueRuntime.makeDemo in a temporary MERGECUE_HOME, no IPC server) and are labeled
// "Demo data". Nothing is fetched from providers.
//
// Window scenes render the real `MainWindowView` at the window size and composite the title bar controls of a titled
// window configured exactly like the app's (full-size content, transparent title bar), so the traffic lights are in
// the picture and any overlap with the sidebar is visible. Scene names starting with 1-4 correspond to the owner's
// mockups in Design/mockups/; a11y-* scenes show the minimum window size and the "Larger" text size.

import AppKit
import Darwin
import MergeCueCore
import MergeCueRuntime
import MergeCueUI
import SwiftUI

let arguments = CommandLine.arguments

func argument(after flag: String) -> String? {
    guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
    let value = arguments[index + 1]
    return value.hasPrefix("--") ? nil : value
}

if arguments.contains("--app") {
    let variant = argument(after: "--app").flatMap(PreviewVariant.init(rawValue:)) ?? .standard
    let app = NSApplication.shared
    let delegate = MergeCueAppDelegate(backendFactory: { MergeCuePreview.makeBackend(variant: variant) })
    delegate.showsWindowOnLaunch = !arguments.contains("--menu-bar-only")
    app.delegate = delegate
    app.run()
    exit(0)
}

if arguments.contains("--bench-card") {
    _ = NSApplication.shared
    runCardBench()
    exit(0)
}

if arguments.contains("--bench-detail") {
    _ = NSApplication.shared
    runDetailBench()
    exit(0)
}

if arguments.contains("--bench-board-card") {
    _ = NSApplication.shared
    runBoardCardBench()
    exit(0)
}

if arguments.contains("--probe") {
    _ = NSApplication.shared
    runPerfProbe()
    exit(0)
}

if arguments.contains("--bench-live") {
    runLiveBench()
    exit(0)
}

if arguments.contains("--bench") {
    _ = NSApplication.shared
    runListBench()
    exit(0)
}

// MARK: - Scenes

enum SceneKind {
    /// A single view sized to fit (popover, sheets).
    case view((AppModel) -> AnyView)
    /// The main window.
    case window
    /// The menu bar icon on light and dark menu bar strips.
    case menuBar
}

struct Scene {
    var name: String
    var variant: PreviewVariant = .standard
    var size: NSSize?
    var configure: (AppModel) -> Void = { _ in }
    var kind: SceneKind
    /// Edits the preview state before the model is built (scenes render synchronously).
    var prepare: ((inout AppState) -> Void)?
}

let now = MergeCuePreview.referenceDate()
let outputDirectory = URL(filePath: argument(after: "--out") ?? "docs/evidence/snapshots", directoryHint: .isDirectory)
let filter = argument(after: "--only")
let windowSize = MainWindowMetrics.defaultSize
let popover = SceneKind.view { AnyView(PopoverView(model: $0)) }
let window = SceneKind.window

let scenes: [Scene] = [
    // The four mockup screens.
    Scene(name: "1-main-inbox", size: windowSize, configure: { model in
        model.screen = .inbox
        model.selectedAttentionID = model.state.attention.first {
            $0.providerKind == .github && $0.number == 42 && $0.reason == .changesRequested
        }?.id
    }, kind: window),
    Scene(name: "2-menubar-popover", kind: popover),
    Scene(name: "3-agent-handoff", size: windowSize, configure: showTask(.waitingForAgent), kind: window),
    Scene(name: "window-task-handoff-collapsed", size: windowSize, configure: { model in
        showTask(.waitingForAgent)(model)
        model.handoffCollapsed = true
    }, kind: window),
    Scene(name: "4-result-review", size: windowSize, configure: showTask(.readyForReview), kind: window),
    Scene(name: "menubar-icon", kind: .menuBar),

    // Other states.
    Scene(name: "popover-keyboard-selection", configure: { model in
        model.movePopoverSelection(by: 1)
        model.movePopoverSelection(by: 1)
    }, kind: popover),
    Scene(name: "popover-after-fix-with-ai", configure: { model in
        if let waiting = model.state.tasks.first(where: { $0.task.state == .waitingForAgent }) {
            model.handoffOffer = HandoffOffer(taskID: waiting.id)
        }
    }, kind: popover),
    Scene(name: "popover-empty", variant: .allCaughtUp, kind: popover),
    Scene(name: "popover-error", variant: .authExpired, kind: popover),
    Scene(name: "popover-onboarding", variant: .noAccounts, kind: popover),
    // A new approval on one of your PRs (D47), in the Inbox and the popover.
    Scene(name: "window-inbox-approval", size: windowSize, configure: { model in
        model.screen = .inbox
        forgetOneApproval(model)
    }, kind: window),
    Scene(name: "popover-approval", configure: forgetOneApproval, kind: popover),
    // PR groups (D46): one collapsed in the Inbox and one in the popover.
    Scene(name: "window-inbox-group-collapsed", size: windowSize, configure: { model in
        model.screen = .inbox
        if let item = model.state.attention.first(where: { $0.providerKind == .github && $0.number == 42 && $0.reason == .changesRequested }) {
            model.toggleInboxGroup(item.changeRequest)
        }
        model.selectedAttentionID = model.state.attention.first { $0.providerKind == .bitbucketCloud && $0.reason == .reviewerQuestion }?.id
    }, kind: window),
    Scene(name: "popover-group-collapsed", configure: { model in
        if let group = model.popoverGroups(.needsYou).first { model.togglePopoverGroup(group) }
    }, kind: popover),
    Scene(name: "window-inbox-ci", size: windowSize, configure: { model in
        model.screen = .inbox
        model.selectedAttentionID = model.state.attention.first { $0.providerKind == .gitlab && $0.reason == .ciFailed }?.id
    }, kind: window),
    Scene(name: "window-inbox-question", size: windowSize, configure: { model in
        model.screen = .inbox
        model.selectedAttentionID = model.state.attention.first { $0.providerKind == .bitbucketCloud && $0.reason == .reviewerQuestion }?.id
    }, kind: window),
    Scene(name: "window-inbox-empty", variant: .allCaughtUp, size: windowSize, configure: { model in
        model.screen = .inbox
    }, kind: window),
    Scene(name: "window-pr-detail", size: windowSize, configure: { model in
        model.screen = .changeRequests
        model.selectedChangeRequestID = model.state.changeRequests.first {
            $0.summary.providerKind == .github && $0.summary.key.number == 42
        }?.id
    }, kind: window),
    Scene(name: "window-prs-account-errors", variant: .authExpired, size: windowSize, configure: { model in
        model.screen = .changeRequests
        model.selectedChangeRequestID = model.state.changeRequests.first {
            $0.summary.providerKind == .bitbucketCloud && $0.summary.key.number == 42
        }?.id
    }, kind: window),
    Scene(name: "window-tasks", size: windowSize, configure: { $0.screen = .tasks }, kind: window),
    Scene(name: "window-tasks-finished", size: windowSize, configure: { model in
        model.screen = .tasks
        model.showsFinishedTasks = true
    }, kind: window),
    Scene(name: "window-tasks-merged", size: windowSize, configure: { $0.screen = .tasks }, kind: window, prepare: attachReviewToCITask),
    Scene(name: "window-task-merged", size: NSSize(width: windowSize.width, height: 1500), configure: showCITask, kind: window,
          prepare: attachReviewToCITask),
    Scene(name: "window-task-working", size: windowSize, configure: showTask(.working), kind: window),
    Scene(name: "window-task-blocked", size: windowSize, configure: showTask(.blocked), kind: window),
    Scene(name: "window-task-stale", size: windowSize, configure: showTask(.stale), kind: window),
    Scene(name: "window-task-failed", size: windowSize, configure: showTask(.failed), kind: window),
    Scene(name: "window-review-tests", size: windowSize, configure: { model in
        showTask(.readyForReview)(model)
        model.reviewTab = .tests
    }, kind: window),
    Scene(name: "window-rules", size: windowSize, configure: { model in
        model.screen = .rules
        model.selectedRuleID = model.state.rules.first { $0.origin == .agentProposal }?.id
    }, kind: window),
    Scene(name: "window-settings-accounts", variant: .authExpired, size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .accounts
    }, kind: window),
    Scene(name: "window-settings-agents", size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .agents
    }, kind: window),
    // Access modes (D103): Prompts only and No AI, and the License pane (licensing off in snapshots, D104).
    Scene(name: "window-settings-agents-prompts-only", size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .agents
    }, kind: window, prepare: { $0.agentIntegration = .promptsOnly }),
    Scene(name: "window-settings-agents-no-ai", size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .agents
    }, kind: window, prepare: { $0.agentIntegration = .off }),
    Scene(name: "window-inbox-no-ai", size: windowSize, configure: { model in
        model.screen = .inbox
        model.selectedAttentionID = model.state.attention.first { $0.reason == .reviewRequested }?.id
    }, kind: window, prepare: { $0.agentIntegration = .off }),
    Scene(name: "popover-no-ai", configure: { _ in }, kind: popover, prepare: { $0.agentIntegration = .off }),
    Scene(name: "window-settings-license", size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .license
    }, kind: window),
    Scene(name: "window-settings-about", size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .about
    }, kind: window),
    // Accessibility: the smallest window (icon-only sidebar), Settings › Text size "Larger", Settings › General.
    Scene(name: "a11y-window-minimum-size", size: MainWindowMetrics.minimumSize, configure: { model in
        model.screen = .inbox
        model.selectedAttentionID = model.state.attention.first {
            $0.providerKind == .github && $0.number == 42 && $0.reason == .changesRequested
        }?.id
    }, kind: window),
    // D146: the split line saved far to the left, then the smallest window; both columns keep their room.
    Scene(name: "window-inbox-review-minimum-size", size: MainWindowMetrics.minimumSize, configure: { model in
        model.screen = .inbox
        model.setSplitWidth("inbox", 360)
        model.selectedAttentionID = model.state.attention.first { $0.reason == .reviewRequested }?.id
    }, kind: window),
    Scene(name: "a11y-inbox-larger-text", size: windowSize, configure: { model in
        model.textSize = .larger
        model.screen = .inbox
        model.selectedAttentionID = model.state.attention.first {
            $0.providerKind == .github && $0.number == 42 && $0.reason == .changesRequested
        }?.id
    }, kind: window),
    Scene(name: "a11y-popover-larger-text", configure: { model in
        model.textSize = .larger
        model.movePopoverSelection(by: 1)
    }, kind: popover),
    Scene(name: "a11y-settings-general", size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .general
    }, kind: window),
    Scene(name: "a11y-settings-notifications", size: windowSize, configure: { model in
        model.screen = .settings
        model.settingsTab = .notifications
    }, kind: window),
    // D132: each screen's guide (stills; the app plays the videos).
    Scene(name: "guide-inbox", kind: .view { ScreenGuideView.snapshot(model: $0, screen: .inbox) }),
    Scene(name: "guide-reviews", kind: .view { ScreenGuideView.snapshot(model: $0, screen: .reviews) }),
    Scene(name: "guide-prs", kind: .view { ScreenGuideView.snapshot(model: $0, screen: .changeRequests) }),
    Scene(name: "guide-tasks", kind: .view { ScreenGuideView.snapshot(model: $0, screen: .tasks, index: 1) }),
    Scene(name: "guide-rules", kind: .view { ScreenGuideView.snapshot(model: $0, screen: .rules, index: 1) }),
    Scene(name: "guide-settings", kind: .view { ScreenGuideView.snapshot(model: $0, screen: .settings) }),
    Scene(name: "sheet-approve-reply-blocked", kind: .view { model in
        AnyView(MergeCuePreview.approvalSheet(model: model, preview: samplePreview(model, .postReply)))
    }),
    Scene(name: "sheet-approve-patch", kind: .view { model in
        AnyView(MergeCuePreview.approvalSheet(model: model, preview: samplePreview(model, .applyPatch)))
    }),
    Scene(name: "sheet-connect-gitlab", kind: .view { model in
        AnyView(MergeCuePreview.connectAccountSheet(model: model, kind: .gitlab).background(Color(nsColor: .windowBackgroundColor)))
    }),
]

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

do {
    try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
} catch {
    FileHandle.standardError.write(Data("mergecue-snapshots: cannot create \(outputDirectory.path): \(error)\n".utf8))
    exit(1)
}

var written: [String] = []

// Rendered first: the engine runtime starts while no snapshot windows exist yet (leftover offscreen hosting views
// keep the main run loop busy with layout and starve the start-up task).
// `--only engine…` renders only engine scenes; other filters only preview scenes.
if !arguments.contains("--no-engine-demo"), filter.map({ $0.hasPrefix("engine") }) ?? true {
    written += renderEngineDemo()
}

// Scenes made before the board (D74) document the list: they keep it. The board has its own scenes.
let boardScenes = Set(d74Scenes().map(\.name))
for scene in scenes + d48Scenes() + d53Scenes() + d60Scenes() + d74Scenes() + d88Scenes() + skillScenes() + appWave3Scenes() + sendBackScenes() + approvalCopyScenes() + legalScenes() + updateScenes() + fixAllScenes() + findingsScenes() + marketingScenes() + digestScenes() + uxPolishScenes() + signInScenes() + installLocationScenes() + appWave8Scenes() + filterScenes() where filter.map({ !$0.hasPrefix("engine") && scene.name.contains($0) }) ?? true {
    for (suffix, appearance) in [("dark", NSAppearance.Name.darkAqua), ("light", NSAppearance.Name.aqua)] {
        let model: AppModel
        if let prepare = scene.prepare {
            var state = MergeCuePreview.makeState(variant: scene.variant, now: now)
            prepare(&state)
            model = AppModel(backend: MergeCuePreview.makeBackend(variant: scene.variant, now: now), initialState: state,
                             environment: .fixed(now: now, userFullName: NSFullUserName()))
            for (id, excerpt) in PreviewBackend.logExcerpts(variant: scene.variant, now: now) { model.seedLogExcerpt(excerpt, checkID: id) }
        } else {
            model = MergeCuePreview.makeModel(variant: scene.variant, now: now)
        }
        if !boardScenes.contains(scene.name) {
            for key in BoardKey.allCases { model.setViewMode(.list, for: key) }
        }
        scene.configure(model)
        let url = outputDirectory.appending(path: "\(scene.name)-\(suffix).png")
        let ok = switch scene.kind {
        case .view(let make): renderView(make(model), size: scene.size, appearance: appearance, to: url)
        case .window: renderWindow(model: model, size: scene.size ?? windowSize, appearance: appearance, to: url)
        case .menuBar: renderMenuBar(appearance: appearance, to: url)
        }
        if ok {
            written.append(url.lastPathComponent)
        }
    }
}
print("mergecue-snapshots: wrote \(written.count) PNGs to \(outputDirectory.path(percentEncoded: false))")
for name in written { print("  \(name)") }
