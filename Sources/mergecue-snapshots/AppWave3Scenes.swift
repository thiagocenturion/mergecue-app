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
