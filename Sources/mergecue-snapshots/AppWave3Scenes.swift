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
            model.agentPromptMode = .mcp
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
            model.agentPromptMode = .standalone
        }, kind: window, prepare: { state in sentBackID = MergeCuePreview.sendBack(&state, note: note) }),
    ]
}
