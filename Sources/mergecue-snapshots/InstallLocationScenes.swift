import AppKit
import MergeCueUI
import SwiftUI

/// Bundle audit F2 (D123): MergeCue opened from the disk image. The move-to-Applications banner in the window, the
/// popover and the setup assistant; Settings › General's login switch and Settings › Agents' manual command.
func installLocationScenes() -> [Scene] {
    let dmgRuntime: (inout AppState) -> Void = { state in
        state.agents.removeAll { $0.detected.kind == .codex }
        state.runtime = RuntimeInfo(
            dataRoot: "/Users/preview/Library/Application Support/MergeCue", databasePath: "", worktreesPath: "", logsPath: "",
            backupsPath: "", socketPath: "", ipcRunning: true,
            helperPath: "/Volumes/MergeCue 1.0.0/MergeCue.app/Contents/MacOS/mergecue-mcp", loginItem: .notInstalled
        )
    }
    return [
        Scene(name: "window-move-to-applications", size: windowSize, configure: { model in
            model.installLocation = .diskImage
            model.screen = .inbox
        }, kind: window),
        Scene(name: "popover-move-to-applications", configure: { model in
            model.installLocation = .diskImage
        }, kind: popover),
        Scene(name: "onboarding-move-to-applications", size: NSSize(width: 900, height: 700), kind: .view { model in
            model.installLocation = .translocated
            return AnyView(MergeCuePreview.onboarding(model: model, step: 0))
        }),
        // F6: no Command Line Tools.
        Scene(name: "window-git-missing", size: windowSize, configure: { model in
            model.gitMissing = true
            model.screen = .inbox
        }, kind: window),
        Scene(name: "popover-git-missing", configure: { model in
            model.gitMissing = true
        }, kind: popover),
        Scene(name: "window-settings-general-not-installed", size: windowSize, configure: { model in
            model.installLocation = .diskImage
            model.moveToApplicationsDismissed = true
            model.screen = .settings
            model.settingsTab = .general
        }, kind: window, prepare: dmgRuntime),
        Scene(name: "window-settings-agents-not-installed", size: NSSize(width: windowSize.width, height: 1_300), configure: { model in
            model.installLocation = .diskImage
            model.moveToApplicationsDismissed = true
            model.screen = .settings
            model.settingsTab = .agents
        }, kind: window, prepare: dmgRuntime),
    ]
}
