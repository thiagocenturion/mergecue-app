import AppKit
import MergeCueUI

/// D116: Settings › Notifications › Morning digest, and Settings › General › Keyboard (triage keys, a shortcut
/// another app owns). Tall windows so the whole pane is in the picture.
func digestScenes() -> [Scene] {
    [
        Scene(name: "window-settings-notifications-digest", size: NSSize(width: windowSize.width, height: 1_150), configure: { model in
            model.screen = .settings
            model.settingsTab = .notifications
        }, kind: window),
        Scene(name: "window-settings-notifications-digest-off", size: NSSize(width: windowSize.width, height: 1_150), configure: { model in
            model.morningDigest.isOn = false
            model.screen = .settings
            model.settingsTab = .notifications
        }, kind: window),
        Scene(name: "window-settings-general-keyboard", size: NSSize(width: windowSize.width, height: 2_000), configure: { model in
            model.globalHotKeyUnavailable = .controlOptionCommandM
            model.screen = .settings
            model.settingsTab = .general
        }, kind: window),
    ]
}

/// UX audit N7, N8, N14: a pull request nobody commented on yet, and the Tasks list without task ids.
func uxPolishScenes() -> [Scene] {
    [
        Scene(name: "window-pr-no-threads", size: windowSize, configure: { model in
            model.screen = .changeRequests
            model.selectedChangeRequestID = (model.state.changeRequests.first { $0.threads.isEmpty && $0.summary.state == .open }
                ?? model.state.changeRequests.first { $0.threads.isEmpty })?.id
        }, kind: window),
    ]
}
