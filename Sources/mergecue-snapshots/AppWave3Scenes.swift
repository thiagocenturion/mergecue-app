import AppKit
import MergeCueCore
import MergeCueUI
import SwiftUI

/// App wave 3: plain-language registration status (B3), send back with notes, approval labels, About and updates.
func appWave3Scenes() -> [Scene] {
    // A development build registered Claude Code: the path only shows behind "Details".
    let elsewhere: (inout AppState) -> Void = { state in
        guard let index = state.agents.firstIndex(where: { $0.kind == .claudeCode }) else { return }
        state.agents[index].mcpRegistration = .registeredElsewhere(
            command: "~/Library/Developer/Xcode/DerivedData/MergeCue-fhqzgrd/Build/Products/Debug/MergeCue.app/Contents/MacOS/mergecue-mcp")
    }
    return [
        Scene(name: "window-settings-agents-registered-elsewhere", size: windowSize, configure: { model in
            model.screen = .settings
            model.settingsTab = .agents
        }, kind: window, prepare: elsewhere),
        Scene(name: "window-task-handoff-registered-elsewhere", size: windowSize, configure: { model in
            showTask(.waitingForAgent)(model)
            model.selectedAgentKind = .claudeCode
            model.selectedAgentKind = .claudeCode
        }, kind: window, prepare: elsewhere),
    ]
}

/// D108: Send Back with Notes (task review footer, the sheet, and the handoff showing the notes).
func sendBackScenes() -> [Scene] {
    let note = "Keep the old retry function for one release and mark it deprecated. Add a test for the empty cart."
    var sentBackID: TaskID?
    return [
        Scene(name: "window-task-review-send-back", size: windowSize, configure: showTask(.readyForReview), kind: window),
        Scene(name: "sheet-send-back", size: NSSize(width: 560, height: 420), kind: .view { model in
            AnyView(MergeCuePreview.sendBackSheet(model: model, note: note).background(Color(nsColor: .windowBackgroundColor)))
        }),
        Scene(name: "window-task-sent-back", size: windowSize, configure: { model in
            model.screen = .tasks
            model.selectedTaskID = sentBackID
            model.selectedAgentKind = .codex
        }, kind: window, prepare: { state in sentBackID = MergeCuePreview.sendBack(&state, note: note) }),
    ]
}

/// Approval buttons read as the action ("Post 4 Comments", "Resolve Thread").
func approvalCopyScenes() -> [Scene] {
    [
        Scene(name: "sheet-approve-comments", kind: .view { model in
            let ready = model.state.tasks.first { $0.task.state == .readyForReview }
            let preview = ActionPreview(
                id: "pv_snapshot_findings", taskID: ready?.id ?? TaskID.generate(), action: .postReviewComment,
                title: "Post 4 comments on acme/payments-api #61", target: "4 lines on github:github.com/acme/payments-api#61",
                body: "Sources/Payments/RetryPolicy.swift:22 (blocking)\nThe cap is applied after the jitter, so a retry can still wait longer than maxDelay.\n\n"
                    + "Sources/Payments/RetryPolicy.swift:31 (suggestion)\nInject the clock too, so the test doesn't sleep.",
                fingerprint: "9c2e4b7a1d3f5e60a8c1e3b5d7f9a1c3",
                warnings: ["Preview data: approving records your decision, but nothing is written or posted."],
                createdAt: now, isSimulated: true, findingIDs: ["f1", "f2", "f3", "f4"])
            return AnyView(MergeCuePreview.approvalSheet(model: model, preview: preview))
        }),
        Scene(name: "sheet-approve-resolve", kind: .view { model in
            var preview = samplePreview(model, .postReply)
            preview.action = .resolveThread
            preview.title = "Resolve thread on acme/payments-api #61"
            preview.body = "Marks the thread on Sources/Payments/RetryPolicy.swift:22 as resolved."
            preview.canApprove = true
            preview.blockedReason = nil
            return AnyView(MergeCuePreview.approvalSheet(model: model, preview: preview))
        }),
    ]
}

/// Legal notices in the app (docs/legal/app-notices.md): About with links, the Acknowledgements sheet, Data and Welcome.
func legalScenes() -> [Scene] {
    [
        Scene(name: "window-settings-about-legal", size: windowSize, configure: { model in
            model.configuration = .preview
            model.screen = .settings
            model.settingsTab = .about
        }, kind: window),
        Scene(name: "sheet-acknowledgements", size: NSSize(width: 680, height: 640), kind: .view { model in
            model.configuration = .preview
            return AnyView(MergeCuePreview.acknowledgementsSheet(model: model).background(Color(nsColor: .windowBackgroundColor)))
        }),
        Scene(name: "window-settings-data-privacy", size: windowSize, configure: { model in
            model.configuration = .preview
            model.screen = .settings
            model.settingsTab = .data
        }, kind: window),
        Scene(name: "onboarding-welcome-legal", size: NSSize(width: 900, height: 700), kind: .view { model in
            model.configuration = .preview
            return AnyView(MergeCuePreview.onboarding(model: model, step: 0))
        }),
    ]
}

/// B11: Check for Updates in About, the automatic check's banner and the Settings › General toggle.
func updateScenes() -> [Scene] {
    let offer = UpdateOffer(version: "1.0.1", build: 101,
                            downloadURL: URL(string: "https://github.com/thiagocenturion/mergecue-app/releases/download/v1.0.1/MergeCue-1.0.1.dmg")!,
                            releaseNotesURL: URL(string: "https://github.com/thiagocenturion/mergecue-app/releases/tag/v1.0.1"))
    return [
        Scene(name: "window-settings-about-update-available", size: windowSize, configure: { model in
            model.configuration = .preview
            model.updateStatus = .checked(.available(offer))
            model.screen = .settings
            model.settingsTab = .about
        }, kind: window),
        Scene(name: "window-settings-about-up-to-date", size: windowSize, configure: { model in
            model.configuration = .preview
            model.updateStatus = .checked(.upToDate(version: "1.0.0"))
            model.screen = .settings
            model.settingsTab = .about
        }, kind: window),
        Scene(name: "window-inbox-update-banner", size: windowSize, configure: { model in
            model.configuration = .preview
            model.updateBanner = offer
            model.screen = .inbox
        }, kind: window),
        Scene(name: "window-settings-general-updates", size: windowSize, configure: { model in
            model.configuration = .preview
            model.screen = .settings
            model.settingsTab = .general
        }, kind: window),
    ]
}
